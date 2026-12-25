--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boxers = require(Shared:WaitForChild("Boxers"))
local Config = require(Shared:WaitForChild("Config"))

local Combat = {}

export type Move = Boxers.Move
export type Boxer = Boxers.Boxer

export type Input = {
	attack: string?,
	block: boolean,
	stepDir: Vector3,
}

export type Stun = {
	frames: number,
	blocking: boolean,
}

export type Fighter = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	userId: number,
	displayName: string,
	boxer: Boxer,
	isAI: boolean,
	stamina: number,
	hitsLanded: number,
	hitsTaken: number,
	state: string,
	frame: number,
	moveId: string,
	move: Move?,
	didHit: boolean,
	stunFrames: number,
	invuln: number,
	gassedSelf: boolean,
	serial: number,
	stepDir: Vector3,
	dashLeft: number,
	knockdowns: number,
	pendingStun: Stun?,
	nextThink: number,
	-- AI only: the last enemy move it reacted to, and whether it chose to block it.
	readSerial: number,
	readBlock: boolean,
	-- Set by a clean hit, and cleared when the punch ends or is cancelled.
	canCancel: boolean,
}

export type HitEvent = {
	attackerId: number,
	defenderId: number,
	moveId: string,
	damage: number,
	advantage: number,
	counter: boolean,
	blocked: boolean,
}

local BUSY: { [string]: boolean } = {
	windup = true,
	active = true,
	recover = true,
}

function Combat.busy(fighter: Fighter): boolean
	return BUSY[fighter.state] == true
end

function Combat.framesLeft(fighter: Fighter): number
	local move = fighter.move
	if not move then
		return 0
	end
	if fighter.state == "active" then
		return (move.active - fighter.frame) + move.recovery
	elseif fighter.state == "recover" then
		return math.max(0, move.recovery - fighter.frame)
	elseif fighter.state == "windup" then
		return (move.startup - fighter.frame) + move.active + move.recovery
	end
	return 0
end

function Combat.hitReach(fighter: Fighter): number
	local move = fighter.move
	if not move then
		return 0
	end
	return fighter.boxer.reach * move.reach + Config.REACH_PAD
end

function Combat.walkSpeed(fighter: Fighter, phase: string): number
	if phase ~= "fight" then
		return 0
	end
	local state = fighter.state
	if BUSY[state] or state == "hitstun" or state == "blockstun" or state == "down" or state == "getup" then
		return 0
	elseif state == "block" then
		return fighter.boxer.walkSpeed * Config.BLOCK_SPEED
	end
	return fighter.boxer.walkSpeed
end

function Combat.newFighter(model: Model, boxer: Boxer, userId: number, displayName: string, isAI: boolean): Fighter
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:WaitForChild("HumanoidRootPart") :: BasePart
	return {
		model = model,
		humanoid = humanoid,
		root = root,
		userId = userId,
		displayName = displayName,
		boxer = boxer,
		isAI = isAI,
		stamina = boxer.maxStamina,
		hitsLanded = 0,
		hitsTaken = 0,
		state = "idle",
		frame = 0,
		moveId = "",
		move = nil,
		didHit = false,
		stunFrames = 0,
		invuln = 0,
		gassedSelf = false,
		serial = 0,
		stepDir = Vector3.zero,
		dashLeft = 0,
		knockdowns = 0,
		pendingStun = nil,
		nextThink = 0.4,
		readSerial = -1,
		readBlock = false,
		canCancel = false,
	}
end

function Combat.forceIdle(fighter: Fighter)
	fighter.state = "idle"
	fighter.frame = 0
	fighter.move = nil
	fighter.moveId = ""
	fighter.didHit = false
	fighter.pendingStun = nil
	fighter.dashLeft = 0
	fighter.canCancel = false
end

function Combat.startMove(fighter: Fighter, moveId: string, stepDir: Vector3)
	local move = fighter.boxer.moves[moveId]
	if not move then
		return
	end
	fighter.stamina = math.max(0, fighter.stamina - move.staminaCost)
	fighter.gassedSelf = fighter.stamina <= 0
	fighter.move = move
	fighter.moveId = moveId
	fighter.serial = fighter.serial + 1
	fighter.canCancel = false
	fighter.didHit = false
	fighter.frame = 0
	fighter.pendingStun = nil
	if moveId == "step" then
		local flat = Vector3.new(stepDir.X, 0, stepDir.Z)
		if flat.Magnitude < 0.05 then
			local look = fighter.root.CFrame.LookVector
			flat = Vector3.new(-look.X, 0, -look.Z)
		end
		if flat.Magnitude < 0.05 then
			flat = Vector3.new(0, 0, 1)
		end
		fighter.stepDir = flat.Unit
		fighter.dashLeft = fighter.boxer.stepDistance
	end
	fighter.state = if move.startup > 0 then "windup" else "active"
end

-- Advances one frame. Returns true when this frame should be checked for a hit.
function Combat.advance(fighter: Fighter, input: Input): boolean
	if fighter.invuln > 0 then
		fighter.invuln = fighter.invuln - 1
	end

	local state = fighter.state
	if state == "down" or state == "getup" then
		return false
	end

	-- Stun and recovery last exactly their listed frames. The frame they end on can start a new action.
	if state == "hitstun" or state == "blockstun" then
		fighter.frame = fighter.frame + 1
		if fighter.frame <= fighter.stunFrames then
			return false
		end
		Combat.forceIdle(fighter)
	elseif state == "windup" and fighter.move then
		local move = fighter.move
		fighter.frame = fighter.frame + 1
		if fighter.frame < move.startup then
			return false
		end
		fighter.state = "active"
		fighter.frame = 0
		fighter.didHit = false
		return false
	elseif state == "active" and fighter.move then
		local move = fighter.move
		fighter.frame = fighter.frame + 1
		local wantsHit = not fighter.didHit and move.damage > 0
		if fighter.frame >= move.active then
			fighter.state = "recover"
			fighter.frame = 0
		end
		return wantsHit
	elseif state == "recover" and fighter.move then
		local move = fighter.move
		if fighter.canCancel and input.attack and fighter.stamina > 0 and Boxers.canCancel(fighter.moveId, input.attack) then
			Combat.startMove(fighter, input.attack, input.stepDir)
			return false
		end
		fighter.frame = fighter.frame + 1
		if fighter.frame <= move.recovery then
			return false
		end
		Combat.forceIdle(fighter)
	end

	if input.attack and fighter.stamina > 0 then
		Combat.startMove(fighter, input.attack, input.stepDir)
		return false
	end

	if input.block then
		fighter.state = "block"
		fighter.frame = 0
		fighter.move = nil
		fighter.moveId = ""
	else
		fighter.state = "idle"
		fighter.frame = 0
	end
	return false
end

function Combat.canConnect(attacker: Fighter, defender: Fighter): boolean
	local move = attacker.move
	if not move or move.damage <= 0 or attacker.didHit then
		return false
	end
	if defender.invuln > 0 or defender.state == "down" or defender.state == "getup" then
		return false
	end
	local aPos = attacker.root.Position
	local dPos = defender.root.Position
	local flat = Vector3.new(dPos.X - aPos.X, 0, dPos.Z - aPos.Z)
	local dist = flat.Magnitude
	if dist > Combat.hitReach(attacker) then
		return false
	end
	if dist < 0.08 then
		return true
	end
	local look = attacker.root.CFrame.LookVector
	local facing = Vector3.new(look.X, 0, look.Z)
	if facing.Magnitude < 0.05 then
		return false
	end
	return facing.Unit:Dot(flat.Unit) >= 0.2
end

function Combat.resolve(attacker: Fighter, defender: Fighter): HitEvent
	local move = attacker.move :: Move
	local blocking = defender.state == "block"
	local counter = (not blocking) and (defender.state == "windup" or defender.state == "recover")

	local damage: number
	local stun: number
	if blocking then
		damage = move.chip
		stun = move.blockstun
	else
		damage = move.damage * defender.boxer.defense
		stun = move.hitstun
		if counter then
			damage = damage * Config.COUNTER_DAMAGE
			stun = stun + Config.COUNTER_BONUS_STUN
		end
	end
	local minimum = 1
	if blocking and move.chip == 0 then
		minimum = 0
	end
	damage = math.max(minimum, math.floor(damage + 0.5))
	stun = math.max(1, math.floor(stun + 0.5))

	local advantage = stun - Combat.framesLeft(attacker)
	attacker.didHit = true

	defender.stamina = math.max(0, defender.stamina - damage)
	defender.gassedSelf = false
	if not blocking and damage > 0 then
		attacker.hitsLanded = attacker.hitsLanded + 1
		defender.hitsTaken = defender.hitsTaken + 1
		attacker.canCancel = true
	end

	defender.pendingStun = {
		frames = stun,
		blocking = blocking,
	}

	return {
		attackerId = attacker.userId,
		defenderId = defender.userId,
		moveId = attacker.moveId,
		damage = damage,
		advantage = advantage,
		counter = counter,
		blocked = blocking,
	}
end

function Combat.applyStuns(fighters: { Fighter })
	for _, fighter in fighters do
		local stun = fighter.pendingStun
		if stun then
			fighter.state = if stun.blocking then "blockstun" else "hitstun"
			fighter.stunFrames = stun.frames
			fighter.frame = 0
			fighter.move = nil
			fighter.moveId = ""
			fighter.dashLeft = 0
			fighter.pendingStun = nil
			fighter.didHit = false
			fighter.canCancel = false
		end
	end
end

function Combat.shouldDrop(fighter: Fighter): boolean
	if fighter.stamina > 0 or fighter.state == "down" or fighter.state == "getup" then
		return false
	end
	if fighter.gassedSelf and Combat.busy(fighter) then
		return false
	end
	return true
end

function Combat.drop(fighter: Fighter)
	fighter.state = "down"
	fighter.frame = 0
	fighter.move = nil
	fighter.moveId = ""
	fighter.didHit = false
	fighter.pendingStun = nil
	fighter.dashLeft = 0
	fighter.gassedSelf = false
	fighter.stamina = 0
	fighter.humanoid.PlatformStand = true
	fighter.root.AssemblyLinearVelocity = Vector3.zero
end

function Combat.getUp(fighter: Fighter)
	fighter.stamina = fighter.boxer.getUpStamina
	fighter.knockdowns = fighter.knockdowns + 1
	fighter.invuln = math.floor(Config.INVULN_SECONDS / Config.FRAME)
	fighter.humanoid.PlatformStand = false
	Combat.forceIdle(fighter)
end

return Combat

--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boxers = require(Shared:WaitForChild("Boxers"))
local Config = require(Shared:WaitForChild("Config"))
local Difficulty = require(Shared:WaitForChild("Difficulty"))

local Combat = {}

export type Move = Boxers.Move
export type Boxer = Boxers.Boxer

export type Input = {
	attack: string?,
	-- Holding the low guard. The high one needs no input.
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
	-- Main stamina recovers over time, up to greyStamina.
	stamina: number,
	greyStamina: number,
	-- Frames until main stamina starts recovering.
	restFrames: number,
	hitsLanded: number,
	hitsTaken: number,
	-- Counter hits and punishes landed this fight. They pay a bonus.
	counters: number,
	punishes: number,
	state: string,
	frame: number,
	moveId: string,
	move: Move?,
	didHit: boolean,
	stunFrames: number,
	invuln: number,
	-- Took a clean normal punch with main stamina already empty.
	floored: boolean,
	-- Which guard took the last punch. Only means something in "blockstun".
	guardLow: boolean,
	-- Training dummies only: no high guard, so combos can be practised.
	open: boolean,
	serial: number,
	-- Where a step goes. For a punch that was sidestepped, where it is aimed instead of at the enemy.
	stepDir: Vector3,
	dashLeft: number,
	-- The enemy punch this boxer has sidestepped, by serial.
	slipped: number,
	-- Frames until a sidestep can dodge again.
	sidestepWait: number,
	-- Frames this player's inputs take to arrive.
	lagFrames: number,
	knockdowns: number,
	pendingStun: Stun?,
	nextThink: number,
	-- AI only: how well it plays.
	level: Difficulty.Level,
	-- AI only: the last enemy move it reacted to, whether it chose to block it, and at which height.
	readSerial: number,
	readBlock: boolean,
	readLow: boolean,
	-- AI only: whether it answers that move with a sidestep, and to which side.
	readStep: boolean,
	readSide: number,
	-- AI only: the last enemy move it could punish, and whether it chose to.
	punishSerial: number,
	willPunish: boolean,
	-- AI only: the last punch of its own that it could follow up, and whether it chose to.
	followSerial: number,
	willFollow: boolean,
	-- AI only: how many frames in a row the enemy has held the low guard.
	guardFrames: number,
	-- AI only: whether its next punch should be a low.
	wantLow: boolean,
	-- AI only: seconds left of holding the low guard on a guess.
	crouchLeft: number,
	-- AI only: backing off to recover stamina.
	resting: boolean,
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
	punish: boolean,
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

-- How much longer than its startup a punch thrown next needs. It starts on the frame after the last
-- one of the punch before it, and can hit on the frame after its startup ends.
Combat.FOLLOW_UP = 2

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
		greyStamina = boxer.maxStamina,
		restFrames = 0,
		hitsLanded = 0,
		hitsTaken = 0,
		counters = 0,
		punishes = 0,
		state = "idle",
		frame = 0,
		moveId = "",
		move = nil,
		didHit = false,
		stunFrames = 0,
		invuln = 0,
		floored = false,
		guardLow = false,
		open = false,
		serial = 0,
		stepDir = Vector3.zero,
		dashLeft = 0,
		slipped = -1,
		sidestepWait = 0,
		lagFrames = 0,
		knockdowns = 0,
		pendingStun = nil,
		nextThink = 0.4,
		level = Difficulty.get(Difficulty.DEFAULT),
		readSerial = -1,
		readBlock = false,
		readLow = false,
		readStep = false,
		readSide = 1,
		punishSerial = -1,
		willPunish = false,
		followSerial = -1,
		willFollow = false,
		guardFrames = 0,
		wantLow = false,
		crouchLeft = 0,
		resting = false,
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

local REST_FRAMES = math.floor(Config.STAMINA_REST_SECONDS / Config.FRAME + 0.5)

local function spend(fighter: Fighter, amount: number)
	fighter.stamina = math.max(0, fighter.stamina - amount)
	fighter.restFrames = REST_FRAMES
end

local function recover(fighter: Fighter)
	if fighter.restFrames > 0 then
		fighter.restFrames = fighter.restFrames - 1
		return
	end
	local rate = Config.STAMINA_REGEN * Config.FRAME
	if fighter.state == "block" then
		rate = rate * Config.STAMINA_BLOCK_REGEN
	end
	fighter.stamina = math.min(fighter.greyStamina, fighter.stamina + rate)
end

function Combat.startMove(fighter: Fighter, moveId: string, stepDir: Vector3)
	local move = fighter.boxer.moves[moveId]
	if not move then
		return
	end
	spend(fighter, move.staminaCost)
	fighter.move = move
	fighter.moveId = moveId
	fighter.serial = fighter.serial + 1
	fighter.canCancel = false
	fighter.didHit = false
	fighter.frame = 0
	fighter.pendingStun = nil
	fighter.stepDir = Vector3.zero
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
	if fighter.sidestepWait > 0 then
		fighter.sidestepWait = fighter.sidestepWait - 1
	end

	local state = fighter.state
	if state == "down" or state == "getup" then
		return false
	end

	recover(fighter)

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

-- A step to the side can only dodge if the last one started at least this many frames ago. One that
-- comes sooner still moves, but starts the wait again, so mashing steps doesn't dodge.
Combat.SIDESTEP_WAIT = 40

-- How far a step may point away from straight sideways and still count as one: 45 degrees.
local SIDEWAYS = 0.7
-- A sidestepped punch also swings this much wide, so it never looks like it landed.
local MISS_ANGLE = math.rad(20)

-- 1 for a step to the enemy's right, -1 to their left, 0 for one that isn't sideways.
function Combat.stepSide(stepDir: Vector3, enemy: Vector3, own: Vector3): number
	local line = Vector3.new(own.X - enemy.X, 0, own.Z - enemy.Z)
	if line.Magnitude < 0.05 then
		return 0
	end
	local across = stepDir:Dot(line.Unit:Cross(Vector3.yAxis))
	return if math.abs(across) < SIDEWAYS then 0 else math.sign(across)
end

-- Whether a step starting now, to this side, makes the enemy's punch miss.
function Combat.canSlip(stepper: Fighter, enemy: Fighter, side: number): boolean
	local punch = enemy.move
	if side == 0 or not punch or punch.damage <= 0 then
		return false
	end
	local untilHit: number
	if enemy.state == "windup" and enemy.frame >= Boxers.aimFrame(punch) then
		untilHit = punch.startup + 1 - enemy.frame
	elseif enemy.state == "active" and enemy.frame == 0 then
		untilHit = 1
	else
		return false
	end
	if punch.curved and side == (if punch.hand == "right" then 1 else -1) then
		return false
	end
	-- The step has to be moving by then. A late message is forgiven, but only up to that.
	return stepper.boxer.moves.step.startup - stepper.lagFrames <= untilHit
end

-- Call on the frame a step starts. If it dodges, that one punch can't land any more.
function Combat.sidestep(stepper: Fighter, enemy: Fighter)
	if stepper.moveId ~= "step" then
		return
	end
	local own, other = stepper.root.Position, enemy.root.Position
	local side = Combat.stepSide(stepper.stepDir, other, own)
	if side == 0 then
		return
	end
	local rested = stepper.sidestepWait <= 0
	stepper.sidestepWait = Combat.SIDESTEP_WAIT
	if not rested or not Combat.canSlip(stepper, enemy, side) then
		return
	end
	stepper.slipped = enemy.serial
	local line = Vector3.new(own.X - other.X, 0, own.Z - other.Z).Unit
	-- Turning left is positive, and the miss goes the other way from the step.
	enemy.stepDir = CFrame.Angles(0, side * MISS_ANGLE, 0):VectorToWorldSpace(line)
end

function Combat.canConnect(attacker: Fighter, defender: Fighter): boolean
	local move = attacker.move
	if not move or move.damage <= 0 or attacker.didHit or defender.slipped == attacker.serial then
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

-- Anyone free to act guards high by themselves. Holding the low guard swaps it.
local function blocks(defender: Fighter, move: Move): boolean
	if move.low then
		return defender.state == "block"
	end
	return defender.state == "idle" and not defender.open
end

-- A trade is both boxers landing on the same frame.
function Combat.resolve(attacker: Fighter, defender: Fighter, trade: boolean): HitEvent
	local move = attacker.move :: Move
	local blocking = blocks(defender, move)
	-- A step is not a punch, so catching one earns nothing extra.
	local punching = defender.move ~= nil and defender.move.damage > 0
	-- On its last active frame a punch has already moved on to frame 0 of its recovery.
	local finished = defender.state == "recover" and defender.frame > 0
	local counter = punching and not finished
	local punish = punching and finished

	local damage: number
	local stun: number
	if blocking then
		damage = if defender.boxer.sealedGuard then 0 else move.chip
		stun = move.blockstun
	else
		damage = move.damage * defender.boxer.defense
		stun = move.hitstun
		if counter or punish then
			damage = damage * Config.COUNTER_DAMAGE
			stun = stun + Config.COUNTER_BONUS_STUN
		end
		-- A counter guarantees a jab: enough stun to finish this punch, then throw one. Not after a low,
		-- and not in a trade, where the attacker is stunned too.
		if counter and not move.low and not trade then
			stun = math.max(stun, Combat.framesLeft(attacker) + attacker.boxer.moves.jab.startup + Combat.FOLLOW_UP)
		end
	end
	local minimum = 1
	if blocking and damage == 0 then
		minimum = 0
	end
	damage = math.max(minimum, math.floor(damage + 0.5))
	stun = math.max(1, math.floor(stun + 0.5))

	local advantage = stun - Combat.framesLeft(attacker)
	attacker.didHit = true

	-- Running out is survivable. The next clean normal punch is not. The right guard still saves you.
	-- Lows only wear stamina down, so they never finish anyone.
	if not blocking and not move.low and defender.stamina <= 0 then
		defender.floored = true
	end
	spend(defender, damage)
	if not blocking and damage > 0 then
		attacker.hitsLanded = attacker.hitsLanded + 1
		defender.hitsTaken = defender.hitsTaken + 1
		attacker.canCancel = true
	end

	if counter then
		attacker.counters = attacker.counters + 1
	elseif punish then
		attacker.punishes = attacker.punishes + 1
	end

	defender.guardLow = blocking and move.low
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
		punish = punish,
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
	return fighter.floored and fighter.state ~= "down" and fighter.state ~= "getup"
end

function Combat.drop(fighter: Fighter)
	fighter.state = "down"
	fighter.frame = 0
	fighter.move = nil
	fighter.moveId = ""
	fighter.didHit = false
	fighter.pendingStun = nil
	fighter.dashLeft = 0
	fighter.floored = false
	fighter.stamina = 0
	fighter.humanoid.PlatformStand = true
	fighter.root.AssemblyLinearVelocity = Vector3.zero
end

function Combat.canGetUp(fighter: Fighter): boolean
	return fighter.greyStamina > fighter.boxer.getUpLoss
end

-- Getting up costs grey stamina, and refills main stamina to what is left of it.
function Combat.getUp(fighter: Fighter)
	fighter.greyStamina = math.max(1, fighter.greyStamina - fighter.boxer.getUpLoss)
	fighter.stamina = fighter.greyStamina
	fighter.restFrames = 0
	fighter.knockdowns = fighter.knockdowns + 1
	fighter.invuln = math.floor(Config.INVULN_SECONDS / Config.FRAME)
	fighter.humanoid.PlatformStand = false
	Combat.forceIdle(fighter)
end

return Combat

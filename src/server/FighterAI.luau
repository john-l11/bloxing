--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Combat = require(script.Parent:WaitForChild("Combat"))

local FighterAI = {}

-- How well it plays is in Difficulty. This is how long it holds a guessed low guard, in seconds.
local CROUCH_MIN, CROUCH_MAX = 0.4, 0.8
-- How often it sidesteps a punch it saw coming and chose to defend, instead of using a guard.
local STEP_SHARE = 0.35
-- How often it sidesteps on a guess, instead of attacking.
local STEP_GUESS = 0.08
-- How far it looks before backing away, and how much of that must be free. With less, it is cornered.
local LOOK_AHEAD = 6
local BACK_ROOM = 3
-- How often it steps out sideways when cornered, instead of punching.
local STEP_OUT = 0.35

local function flat(from: Vector3, to: Vector3): Vector3
	return Vector3.new(to.X - from.X, 0, to.Z - from.Z)
end

local function lowReach(ai: Combat.Fighter, id: string): number
	return ai.boxer.reach * ai.boxer.moves[id].reach + Config.REACH_PAD
end

local function seesLowGuard(ai: Combat.Fighter): boolean
	return ai.guardFrames >= ai.level.reaction
end

-- Whether the enemy's punch has been going for long enough to react to.
local function seesPunch(ai: Combat.Fighter, target: Combat.Fighter): boolean
	local move = target.move
	if not move or move.damage <= 0 then
		return false
	end
	local shown = target.frame
	if target.state ~= "windup" then
		shown = shown + move.startup
	end
	if target.state == "recover" then
		shown = shown + move.active
	end
	return shown >= ai.level.reaction
end

-- Whether a jab right after its own punch would land before the enemy can move again.
local function jabIsGuaranteed(ai: Combat.Fighter, target: Combat.Fighter, dist: number): boolean
	if target.state ~= "hitstun" or (ai.state ~= "recover" and ai.state ~= "idle") then
		return false
	end
	local jab = ai.boxer.moves.jab
	return target.stunFrames - target.frame >= Combat.framesLeft(ai) + jab.startup + Combat.FOLLOW_UP
		and dist <= ai.boxer.reach * jab.reach + Config.REACH_PAD
end

-- The heaviest punch that lands before the enemy has recovered from theirs. Too late for any means a jab.
local function punishWith(ai: Combat.Fighter, target: Combat.Fighter, dist: number): string
	if target.state == "recover" then
		for _, id in { "hook", "cross" } do
			local move = ai.boxer.moves[id]
			local lands = move.startup + Combat.FOLLOW_UP <= Combat.framesLeft(target)
			if lands and dist <= ai.boxer.reach * move.reach + Config.REACH_PAD then
				return id
			end
		end
	end
	return "jab"
end

-- Straight to the enemy's right (1) or left (-1).
local function sideways(toward: Vector3, side: number): Vector3
	return (-toward):Cross(Vector3.yAxis) * side
end

-- Where a move of LOOK_AHEAD studs would really take it. The ropes stop it, but it can slide along them.
local function slide(ai: Combat.Fighter, origin: Vector3, direction: Vector3): Vector3
	local from = ai.root.Position - origin
	local limit = Config.RING_LIMIT
	local to = from + direction * LOOK_AHEAD
	return Vector3.new(
		math.clamp(to.X, -limit, limit) - math.clamp(from.X, -limit, limit),
		0,
		math.clamp(to.Z, -limit, limit) - math.clamp(from.Z, -limit, limit)
	)
end

local function roomBehind(ai: Combat.Fighter, origin: Vector3, away: Vector3): boolean
	return slide(ai, origin, away):Dot(away) > BACK_ROOM
end

-- The way out from the ropes: sideways, to the side with more room.
local function wayOut(ai: Combat.Fighter, origin: Vector3, toward: Vector3): Vector3
	local side = sideways(toward, 1)
	local right, left = slide(ai, origin, side), slide(ai, origin, -side)
	local best = if right.Magnitude >= left.Magnitude then right else left
	-- Already on its way to one side: keep going, or it would turn back halfway.
	local going = ai.humanoid.MoveDirection:Dot(side)
	if going > 0.5 and right.Magnitude > BACK_ROOM then
		best = right
	elseif going < -0.5 and left.Magnitude > BACK_ROOM then
		best = left
	end
	return if best.Magnitude > 0.1 then best.Unit else side
end

-- origin is the middle of the ring.
function FighterAI.decide(ai: Combat.Fighter, target: Combat.Fighter, origin: Vector3, dt: number): Combat.Input
	local input: Combat.Input = {
		attack = nil,
		block = false,
		stepDir = Vector3.zero,
	}

	local offset = flat(ai.root.Position, target.root.Position)
	local dist = offset.Magnitude
	local toward = if dist > 0.05 then offset.Unit else Vector3.zero
	local away = -toward
	local reach = ai.boxer.reach + 2
	local preferred = ai.boxer.reach * ai.boxer.preferred + 1.2

	-- Out of breath: back off and guard until there is enough stamina to fight again.
	if ai.stamina < ai.greyStamina * 0.15 then
		ai.resting = true
	elseif ai.stamina > ai.greyStamina * 0.35 then
		ai.resting = false
	end

	ai.guardFrames = if target.state == "block" then ai.guardFrames + 1 else 0

	-- The high guard is automatic. Decide once per incoming punch whether to defend, and at which height,
	-- then stay on it until the punch has landed or missed.
	local seen = seesPunch(ai, target)
	local inDanger = dist <= target.boxer.reach + 2.4
	if seen and target.state ~= "recover" and target.move and inDanger and (ai.state == "idle" or ai.state == "block") then
		if ai.readSerial ~= target.serial then
			ai.readSerial = target.serial
			ai.readBlock = math.random() < ai.boxer.aiBlock * ai.level.guard
			ai.readLow = target.move.low ~= (math.random() < ai.level.wrongHeight)
			ai.readStep = math.random() < STEP_SHARE and not ai.resting
			ai.readSide = if math.random() < 0.5 then 1 else -1
			-- Only one side beats a curved punch. It gets that wrong as often as a height.
			if target.move.curved then
				local right = (target.move.hand == "left") ~= (math.random() < ai.level.wrongHeight)
				ai.readSide = if right then 1 else -1
			end
		end
		-- Only while there is still time to get moving. Otherwise a guard is the better answer.
		local inTime = target.state == "windup" and target.move.startup - target.frame >= ai.boxer.moves.step.startup
		if ai.readBlock and ai.readStep and inTime and ai.sidestepWait <= 0 then
			ai.readStep = false
			input.attack = "step"
			input.stepDir = sideways(toward, ai.readSide)
			return input
		end
		if ai.readBlock then
			input.block = ai.readLow
			ai.nextThink = math.max(ai.nextThink, 0.18)
			return input
		end
	end

	-- Presses the jab until it comes out, like a player would.
	if jabIsGuaranteed(ai, target, dist) and ai.followSerial ~= ai.serial then
		ai.followSerial = ai.serial
		ai.willFollow = math.random() < ai.level.followUp
	end
	if ai.willFollow and ai.followSerial == ai.serial and target.state == "hitstun" then
		input.attack = "jab"
		return input
	end

	local punish = seen and target.state ~= "active" and dist <= reach and ai.state == "idle"
	if punish then
		if ai.punishSerial ~= target.serial then
			ai.punishSerial = target.serial
			ai.willPunish = math.random() < ai.level.punish
		end
		punish = ai.willPunish
	end
	-- Only counts while free to act. Otherwise the delay runs out mid-punch and there is no gap to answer in.
	if ai.state == "idle" or ai.state == "block" then
		ai.nextThink = ai.nextThink - dt
	end

	if ai.resting and not (punish and ai.stamina > ai.greyStamina * 0.1) then
		return input
	end

	if ai.crouchLeft > 0 and not punish then
		ai.crouchLeft = ai.crouchLeft - dt
		input.block = true
		return input
	end
	ai.crouchLeft = 0

	if punish or (ai.state == "idle" and ai.nextThink <= 0 and dist <= reach + 0.4) then
		local wait = ai.boxer.thinkMin + math.random() * (ai.boxer.thinkMax - ai.boxer.thinkMin)
		ai.nextThink = wait * ai.level.wait
		local crowded = dist < preferred - 1.4 and ai.boxer.retreat and not punish
		if dist > reach and ai.boxer.retreat then
			input.attack = nil
		elseif not punish and math.random() < ai.level.guess then
			ai.crouchLeft = CROUCH_MIN + math.random() * (CROUCH_MAX - CROUCH_MIN)
		elseif not punish and ai.sidestepWait <= 0 and math.random() < STEP_GUESS then
			input.attack = "step"
			input.stepDir = sideways(toward, if math.random() < 0.5 then 1 else -1)
		elseif crowded and roomBehind(ai, origin, away) then
			input.attack = "step"
			input.stepDir = away
		elseif crowded and math.random() < STEP_OUT then
			input.attack = "step"
			input.stepDir = wayOut(ai, origin, toward)
		else
			local roll = math.random()
			if punish then
				input.attack = punishWith(ai, target, dist)
			elseif roll < 0.55 then
				input.attack = "jab"
			elseif roll < 0.82 then
				input.attack = "cross"
			else
				input.attack = "hook"
			end
			if input.attack == "hook" and dist > ai.boxer.reach * 0.8 + 2 then
				input.attack = "jab"
			end
			if not punish then
				local low = if math.random() < 0.6 then "lowJab" else "lowCross"
				if ai.wantLow and not seesLowGuard(ai) and dist <= lowReach(ai, low) then
					input.attack = low
				end
				ai.wantLow = math.random() < ai.level.low
			end
		end
	end

	return input
end

function FighterAI.moveDirection(ai: Combat.Fighter, target: Combat.Fighter, origin: Vector3): Vector3
	if ai.state ~= "idle" and ai.state ~= "block" then
		return Vector3.zero
	end
	local offset = flat(ai.root.Position, target.root.Position)
	local dist = offset.Magnitude
	if dist < 0.05 then
		return Vector3.zero
	end
	local toward = offset.Unit
	local preferred = ai.boxer.reach * ai.boxer.preferred + 1.2
	local side = toward:Cross(Vector3.yAxis)
	local orbit = side * math.sin(os.clock() * 1.4) * 0.45
	local function backOff(): Vector3
		return if roomBehind(ai, origin, -toward) then (-toward + orbit).Unit else wayOut(ai, origin, toward)
	end

	if ai.resting then
		return if dist < ai.boxer.reach + 5 then backOff() else Vector3.zero
	end
	-- Long arms stop outside low range, so step in to throw one.
	if ai.wantLow and not seesLowGuard(ai) and dist > lowReach(ai, "lowJab") - 0.3 then
		return toward
	end
	if dist > preferred + 1.15 then
		return (toward + orbit).Unit
	end
	if dist < preferred - 1.15 and ai.boxer.retreat then
		return backOff()
	end
	if ai.boxer.id == "outboxer" then
		return orbit.Magnitude > 0.05 and orbit.Unit or Vector3.zero
	end
	if dist > preferred + 0.2 then
		return toward
	end
	return Vector3.zero
end

return FighterAI

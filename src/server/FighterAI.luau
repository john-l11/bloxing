--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Combat = require(script.Parent:WaitForChild("Combat"))

local FighterAI = {}

local function flat(from: Vector3, to: Vector3): Vector3
	return Vector3.new(to.X - from.X, 0, to.Z - from.Z)
end

function FighterAI.decide(ai: Combat.Fighter, target: Combat.Fighter, dt: number): Combat.Input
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

	-- Decide once per incoming punch, then hold the guard until it has landed or missed.
	local incoming = (target.state == "windup" or target.state == "active") and target.move ~= nil
	local threat = incoming and target.move ~= nil and target.move.damage > 0 and (ai.resting or target.move.startup >= 12)
	local inDanger = dist <= target.boxer.reach + 2.4
	if threat and inDanger and (ai.state == "idle" or ai.state == "block") then
		if ai.readSerial ~= target.serial then
			ai.readSerial = target.serial
			ai.readBlock = math.random() < ai.boxer.aiBlock
		end
		if ai.readBlock then
			input.block = true
			ai.nextThink = math.max(ai.nextThink, 0.18)
			return input
		end
	end

	local readable = target.state == "recover" or (target.state == "windup" and target.frame >= Config.AI_REACTION_FRAMES)
	local punish = readable and dist <= reach and ai.state == "idle"
	-- Only counts while free to act. Otherwise the delay runs out mid-punch and there is no gap to answer in.
	if ai.state == "idle" or ai.state == "block" then
		ai.nextThink = ai.nextThink - dt
	end

	if ai.resting and not (punish and ai.stamina > ai.greyStamina * 0.1) then
		return input
	end

	if punish or (ai.state == "idle" and ai.nextThink <= 0 and dist <= reach + 0.4) then
		ai.nextThink = ai.boxer.thinkMin + math.random() * (ai.boxer.thinkMax - ai.boxer.thinkMin)
		if dist > reach and ai.boxer.retreat then
			input.attack = nil
		elseif dist < preferred - 1.4 and ai.boxer.retreat and not punish then
			input.attack = "step"
			input.stepDir = away
		else
			local roll = math.random()
			local fastest = ai.boxer.moves.jab
			if punish and fastest then
				input.attack = "jab"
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
		end
	end

	return input
end

function FighterAI.moveDirection(ai: Combat.Fighter, target: Combat.Fighter): Vector3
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

	if ai.resting then
		return if dist < ai.boxer.reach + 5 then (-toward + orbit).Unit else Vector3.zero
	end
	if dist > preferred + 1.15 then
		return (toward + orbit).Unit
	end
	if dist < preferred - 1.15 and ai.boxer.retreat then
		return (-toward + orbit).Unit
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

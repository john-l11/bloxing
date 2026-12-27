--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boxers = require(Shared:WaitForChild("Boxers"))
local Config = require(Shared:WaitForChild("Config"))
local Gear = require(Shared:WaitForChild("Gear"))
local Types = require(Shared:WaitForChild("Types"))

type Snapshot = Types.Snapshot

local FighterController = {}

-- Closest two boxers can stand. Any nearer and physics lifts one onto the other.
local MIN_GAP = 2.8

local player = Players.LocalPlayer

local lastSerial = -1
local dashLeft = 0
local dashDir = Vector3.zero
local dashSpeed = 0
-- A step played early on this client. Its server confirmation must not play it again.
local predictedUntil = 0
local shakeAmount = 0
local orbiting = false
-- The fight camera's last view. The result keeps it once a boxer is gone.
local lastView: CFrame? = nil

local function modelByUserId(userId: number): Model?
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("BoxerUserId") == userId then
			return child
		end
	end
	return nil
end

local function rootOf(model: Model?): BasePart?
	if not model then
		return nil
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function walkSpeed(snap: Snapshot): number
	local you = snap.you
	if not you or snap.phase ~= "fight" then
		return 0
	end
	local boxer = Gear.build(you.boxerId, you.gloves, you.shoes)
	if not boxer then
		return 0
	end
	if you.state == "idle" then
		return boxer.walkSpeed
	elseif you.state == "block" then
		return boxer.walkSpeed * Config.BLOCK_SPEED
	end
	return 0
end

function FighterController.predictStep(dir: Vector3)
	local character = player.Character
	if not character then
		return
	end
	local boxerId = character:GetAttribute("BoxerId")
	if type(boxerId) ~= "string" then
		return
	end
	local boxer = Boxers.get(boxerId)
	if not boxer then
		return
	end
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 0.05 then
		local root = rootOf(character)
		if not root then
			return
		end
		local look = root.CFrame.LookVector
		flat = Vector3.new(-look.X, 0, -look.Z)
	end
	if flat.Magnitude < 0.05 then
		return
	end
	local duration = math.max(Config.FRAME, Boxers.total(boxer.moves.step) * Config.FRAME)
	dashDir = flat.Unit
	dashLeft = boxer.stepDistance
	dashSpeed = boxer.stepDistance / duration
	predictedUntil = os.clock() + 0.6
end

function FighterController.update(dt: number, snap: Snapshot?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = rootOf(character)
	if not humanoid or not root then
		return
	end

	local fighting = snap and (snap.phase == "intro" or snap.phase == "fight" or snap.phase == "getup" or snap.phase == "end" or snap.phase == "starting")
	local boxing = fighting and snap ~= nil and snap.you ~= nil
	humanoid.AutoRotate = not boxing
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, not boxing)
	-- Otherwise walking into the other boxer climbs them.
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, not boxing)
	if not boxing or not snap or not snap.you then
		-- Move serials restart at 0 each match.
		lastSerial = -1
		dashLeft = 0
		predictedUntil = 0
		return
	end

	humanoid.WalkSpeed = walkSpeed(snap)
	if snap.you.state == "down" or snap.you.state == "getup" then
		humanoid.PlatformStand = true
	elseif humanoid.PlatformStand and snap.phase == "fight" then
		humanoid.PlatformStand = false
	end

	local you = snap.you
	if you.state == "hitstun" or you.state == "blockstun" or you.state == "down" or you.state == "getup" then
		dashLeft = 0
	end
	if you.moveId == "step" and you.serial ~= lastSerial then
		lastSerial = you.serial
		if os.clock() < predictedUntil then
			predictedUntil = 0
		else
			local boxer = Gear.build(you.boxerId, you.gloves, you.shoes)
			if boxer then
				local flat = Vector3.new(you.stepX, 0, you.stepZ)
				if flat.Magnitude > 0.05 then
					local duration = math.max(Config.FRAME, Boxers.total(boxer.moves.step) * Config.FRAME)
					dashDir = flat.Unit
					dashLeft = boxer.stepDistance
					dashSpeed = boxer.stepDistance / duration
				end
			end
		end
	end

	local opponent = modelByUserId(snap.opponent and snap.opponent.userId or 0)
	local oppRoot = rootOf(opponent)
	if dashLeft > 0 then
		local step = math.min(dashLeft, dashSpeed * dt)
		local nextPos = root.Position + dashDir * step
		nextPos = Vector3.new(
			math.clamp(nextPos.X, snap.origin.X - Config.RING_LIMIT, snap.origin.X + Config.RING_LIMIT),
			nextPos.Y,
			math.clamp(nextPos.Z, snap.origin.Z - Config.RING_LIMIT, snap.origin.Z + Config.RING_LIMIT)
		)
		if oppRoot then
			dashDir = Boxers.turnStep(dashDir, root.Position, nextPos, oppRoot.Position)
		end
		root.CFrame = CFrame.new(nextPos) * root.CFrame.Rotation
		dashLeft = dashLeft - step
	end

	local focus = if oppRoot then oppRoot.Position else root.Position + root.CFrame.LookVector * 8
	local flat = Vector3.new(focus.X - root.Position.X, 0, focus.Z - root.Position.Z)
	if oppRoot and flat.Magnitude < MIN_GAP and snap.phase == "fight" then
		local away = if flat.Magnitude > 0.05 then -flat.Unit else -root.CFrame.LookVector
		local limit = Config.RING_LIMIT
		local spot = focus + Vector3.new(away.X, 0, away.Z) * MIN_GAP
		root.CFrame = CFrame.new(
			math.clamp(spot.X, snap.origin.X - limit, snap.origin.X + limit),
			root.Position.Y,
			math.clamp(spot.Z, snap.origin.Z - limit, snap.origin.Z + limit)
		) * root.CFrame.Rotation
		flat = Vector3.new(focus.X - root.Position.X, 0, focus.Z - root.Position.Z)
	end
	-- A punch the other boxer sidestepped keeps going where it was aimed. The server says where.
	local punching = you.moveId ~= "step" and (you.state == "windup" or you.state == "active" or you.state == "recover")
	local aim = Vector3.new(you.stepX, 0, you.stepZ)
	if punching and aim.Magnitude > 0.5 then
		flat = aim
	end
	if flat.Magnitude > 0.05 and snap.phase ~= "end" and you.state ~= "down" and you.state ~= "getup" then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
	end
end

function FighterController.shake(event: Types.ExchangeSnap)
	if event.attackerId == player.UserId or event.defenderId == player.UserId then
		shakeAmount = math.min(0.6, shakeAmount + event.damage * (if event.blocked then 0.01 else 0.018))
	end
end

-- Only a boxer's fight character has their id on it. A new one doesn't.
local function bothInRing(snap: Snapshot): boolean
	for _, fighter in snap.fighters do
		local model = modelByUserId(fighter.userId)
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		if not rootOf(model) or not humanoid or humanoid.Health <= 0 then
			return false
		end
	end
	return true
end

function FighterController.camera(snap: Snapshot?, dt: number)
	local current = workspace.CurrentCamera
	if not current then
		return
	end
	-- Roblox brings a boxer who reset back in the plaza before the result is over. Don't follow them there.
	if snap and snap.phase == "end" and lastView and not bothInRing(snap) then
		orbiting = true
		current.CameraType = Enum.CameraType.Scriptable
		current.CFrame = lastView
		return
	end
	local character = player.Character
	local root = rootOf(character)
	local fighting = snap and root and (snap.phase == "intro" or snap.phase == "fight" or snap.phase == "getup" or snap.phase == "end" or snap.phase == "starting")
	if snap and snap.phase == "select" then
		-- Slow lap of the ring behind the select screen.
		orbiting = true
		local angle = os.clock() * 0.08
		current.CameraType = Enum.CameraType.Scriptable
		current.CFrame = CFrame.lookAt(
			snap.origin + Vector3.new(math.sin(angle) * 29, 13, math.cos(angle) * 29),
			snap.origin + Vector3.new(0, 4, 0)
		)
		return
	end
	if not fighting or not snap or not root then
		lastView = nil
		if orbiting then
			orbiting = false
			current.CameraType = Enum.CameraType.Custom
		end
		return
	end
	orbiting = true
	local opponent = if snap.opponent then modelByUserId(snap.opponent.userId) else nil
	local oppRoot = rootOf(opponent)
	local focus = if oppRoot then oppRoot.Position else root.Position + root.CFrame.LookVector * 8
	current.CameraType = Enum.CameraType.Scriptable
	local back = Vector3.new(root.Position.X - focus.X, 0, root.Position.Z - focus.Z)
	if back.Magnitude < 0.1 then
		back = Vector3.new(0, 0, 1)
	else
		back = back.Unit
	end
	-- Over the right shoulder, so your own boxer never hides the other one.
	local right = Vector3.yAxis:Cross(back)
	local camPos = root.Position + back * 12 + right * 5 + Vector3.new(0, 5.6, 0)
	shakeAmount = shakeAmount * math.exp(-9 * dt)
	local jolt = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * shakeAmount
	current.CFrame = CFrame.lookAt(camPos + jolt, focus + Vector3.new(0, 1.6, 0) + jolt)
	lastView = CFrame.lookAt(camPos, focus + Vector3.new(0, 1.6, 0))
end

return FighterController

--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boxers = require(Shared:WaitForChild("Boxers"))
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

type Snapshot = Types.Snapshot

local FighterController = {}

local player = Players.LocalPlayer

local lastSerial = -1
local dashLeft = 0
local dashDir = Vector3.zero
local dashSpeed = 0
local predicting = false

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
	local boxer = Boxers.get(you.boxerId)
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
	predicting = true
end

function FighterController.update(dt: number, snap: Snapshot?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = rootOf(character)
	if not humanoid or not root then
		return
	end
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	humanoid.AutoRotate = false

	local fighting = snap and (snap.phase == "intro" or snap.phase == "fight" or snap.phase == "getup" or snap.phase == "end" or snap.phase == "starting")
	if not fighting or not snap or not snap.you then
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
		if predicting then
			predicting = false
		else
			local boxer = Boxers.get(you.boxerId)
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
	elseif you.moveId ~= "step" then
		predicting = false
	end

	if dashLeft > 0 then
		local step = math.min(dashLeft, dashSpeed * dt)
		local nextPos = root.Position + dashDir * step
		nextPos = Vector3.new(
			math.clamp(nextPos.X, -Config.RING_LIMIT, Config.RING_LIMIT),
			nextPos.Y,
			math.clamp(nextPos.Z, -Config.RING_LIMIT, Config.RING_LIMIT)
		)
		root.CFrame = CFrame.new(nextPos) * root.CFrame.Rotation
		dashLeft = dashLeft - step
	end

	local opponent = modelByUserId(snap.opponent and snap.opponent.userId or -999)
	local oppRoot = rootOf(opponent)
	local focus = if oppRoot then oppRoot.Position else root.Position + root.CFrame.LookVector * 8
	local flat = Vector3.new(focus.X - root.Position.X, 0, focus.Z - root.Position.Z)
	if flat.Magnitude > 0.05 and snap.phase ~= "end" and you.state ~= "down" and you.state ~= "getup" then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
	end

end

function FighterController.camera(snap: Snapshot?)
	local current = workspace.CurrentCamera
	if not current then
		return
	end
	local character = player.Character
	local root = rootOf(character)
	local fighting = snap and root and (snap.phase == "intro" or snap.phase == "fight" or snap.phase == "getup" or snap.phase == "end" or snap.phase == "starting")
	if not fighting or not snap or not root then
		current.CameraType = Enum.CameraType.Custom
		return
	end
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
	local camPos = root.Position + back * 13 + Vector3.new(0, 5.6, 0)
	current.CFrame = CFrame.lookAt(camPos, focus + Vector3.new(0, 1.6, 0))
end

return FighterController

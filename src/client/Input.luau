--!strict

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Input = {}

type Remotes = {
	CombatInput: RemoteEvent,
	GetUpPress: RemoteEvent,
}

local ATTACK_BY_KEY: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.J] = "jab",
	[Enum.KeyCode.K] = "cross",
	[Enum.KeyCode.F] = "hook",
	[Enum.KeyCode.Q] = "step",
	[Enum.KeyCode.ButtonR2] = "jab",
	[Enum.KeyCode.ButtonR1] = "cross",
	[Enum.KeyCode.ButtonX] = "hook",
	[Enum.KeyCode.ButtonB] = "step",
}

local ATTACK_BY_TYPE: { [Enum.UserInputType]: string } = {
	[Enum.UserInputType.MouseButton1] = "jab",
	[Enum.UserInputType.MouseButton2] = "cross",
}

local function blocking(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.ButtonL1)
end

local function stepDirection(): (number, number)
	local player = Players.LocalPlayer
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and root and root:IsA("BasePart") and humanoid.MoveDirection.Magnitude > 0.15 then
		local dir = humanoid.MoveDirection
		return dir.X, dir.Z
	end
	if root and root:IsA("BasePart") then
		local look = root.CFrame.LookVector
		return -look.X, -look.Z
	end
	return 0, -1
end

function Input.start(remotes: Remotes, inFight: () -> boolean, inGetUp: () -> boolean, onStep: (Vector3) -> ())
	ContextActionService:BindAction("BloxingNoJump", function()
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.Space)

	local function send(attack: string?)
		local stepX, stepZ = stepDirection()
		remotes.CombatInput:FireServer({
			attack = attack,
			block = blocking(),
			stepX = stepX,
			stepZ = stepZ,
		})
	end

	local function tryGetUp()
		if inGetUp() then
			remotes.GetUpPress:FireServer()
		end
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			tryGetUp()
		end
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift or input.KeyCode == Enum.KeyCode.ButtonL1 then
			if inFight() then
				send(nil)
			end
		end
		if processed then
			return
		end
		local attack = ATTACK_BY_KEY[input.KeyCode] or ATTACK_BY_TYPE[input.UserInputType]
		if attack and inFight() then
			local stepX, stepZ = stepDirection()
			if attack == "step" then
				onStep(Vector3.new(stepX, 0, stepZ))
			end
			send(attack)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift or input.KeyCode == Enum.KeyCode.ButtonL1 then
			if inFight() then
				send(nil)
			end
		end
	end)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		if not inFight() then
			return
		end
		acc = acc + dt
		if acc < 0.08 then
			return
		end
		acc = 0
		send(nil)
	end)
end

return Input

--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Input = {}

type Remotes = {
	CombatInput: RemoteEvent,
	GetUpPress: RemoteEvent,
}

local ATTACKS: { [string]: { Enum.KeyCode } } = {
	jab = { Enum.KeyCode.J, Enum.KeyCode.MouseLeftButton, Enum.KeyCode.ButtonR2 },
	cross = { Enum.KeyCode.K, Enum.KeyCode.MouseRightButton, Enum.KeyCode.ButtonR1 },
	hook = { Enum.KeyCode.F, Enum.KeyCode.ButtonX },
	step = { Enum.KeyCode.Q, Enum.KeyCode.ButtonB },
}
local BLOCK_KEYS = { Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.ButtonL1 }
local TRAINING: { [string]: { Enum.KeyCode } } = {
	dummy = { Enum.KeyCode.One, Enum.KeyCode.DPadUp },
	reset = { Enum.KeyCode.Two, Enum.KeyCode.DPadDown },
	boxer = { Enum.KeyCode.Three, Enum.KeyCode.DPadRight },
	leave = { Enum.KeyCode.Four, Enum.KeyCode.DPadLeft },
}
local GETUP_KEYS = { Enum.KeyCode.Space, Enum.KeyCode.ButtonA }

local function context(name: string, parent: Instance): InputContext
	local object = Instance.new("InputContext")
	object.Name = name
	-- Above the default player scripts, so punches and get-ups never also jump or turn the camera.
	object.Priority = 2000
	object.Sink = true
	object.Enabled = false
	object.Parent = parent
	return object
end

local function action(parent: InputContext, name: string, keys: { Enum.KeyCode }, button: GuiButton?): InputAction
	local object = Instance.new("InputAction")
	object.Name = name
	object.Type = Enum.InputActionType.Bool
	for _, key in keys do
		local binding = Instance.new("InputBinding")
		binding.Name = key.Name
		binding.KeyCode = key
		binding.Parent = object
	end
	if button then
		local binding = Instance.new("InputBinding")
		binding.Name = "Touch"
		binding.UIButton = button
		binding.Parent = object
	end
	object.Parent = parent
	return object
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

function Input.start(
	remotes: Remotes,
	buttons: { [string]: GuiButton },
	inFight: () -> boolean,
	inGetUp: () -> boolean,
	inTraining: () -> boolean,
	onStep: (Vector3) -> (),
	onTraining: (string) -> ()
)
	local folder = Instance.new("Folder")
	folder.Name = "Inputs"
	folder.Parent = ReplicatedStorage

	local fight = context("FightContext", folder)
	local getUp = context("GetUpContext", folder)
	local training = context("TrainingContext", folder)
	for name, keys in TRAINING do
		action(training, name, keys, nil).Pressed:Connect(function()
			onTraining(name)
		end)
	end
	local block = action(fight, "block", BLOCK_KEYS, buttons.block)
	-- Does nothing on purpose: binding the jump keys here stops them reaching the default controls.
	action(fight, "noJump", GETUP_KEYS, nil)

	local function send(attack: string?)
		local stepX, stepZ = stepDirection()
		remotes.CombatInput:FireServer({
			attack = attack,
			block = block:GetState() == true,
			stepX = stepX,
			stepZ = stepZ,
		})
	end

	for name, keys in ATTACKS do
		action(fight, name, keys, buttons[name]).Pressed:Connect(function()
			if not inFight() then
				return
			end
			if name == "step" then
				local stepX, stepZ = stepDirection()
				onStep(Vector3.new(stepX, 0, stepZ))
			end
			send(name)
		end)
	end
	block.StateChanged:Connect(function()
		if inFight() then
			send(nil)
		end
	end)
	action(getUp, "getUp", GETUP_KEYS, buttons.getUp).Pressed:Connect(function()
		if inGetUp() then
			remotes.GetUpPress:FireServer()
		end
	end)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		local fighting = inFight()
		local down = inGetUp()
		if fight.Enabled ~= fighting then
			fight.Enabled = fighting
		end
		local practicing = inTraining()
		if training.Enabled ~= practicing then
			training.Enabled = practicing
		end
		if getUp.Enabled ~= down then
			getUp.Enabled = down
		end
		if not fighting then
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

--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local UI = require(script.Parent:WaitForChild("UI"))

local Input = {}

-- Change controls in the tables below. The hints on screen read from them, so they always match.

type Remotes = {
	CombatInput: RemoteEvent,
	GetUpPress: RemoteEvent,
}

local ATTACKS: { [string]: { Enum.KeyCode } } = {
	jab = { Enum.KeyCode.J, Enum.KeyCode.MouseLeftButton, Enum.KeyCode.ButtonR2 },
	cross = { Enum.KeyCode.K, Enum.KeyCode.MouseRightButton, Enum.KeyCode.ButtonR1 },
	hook = { Enum.KeyCode.F, Enum.KeyCode.ButtonX },
	lowJab = { Enum.KeyCode.U, Enum.KeyCode.ButtonY },
	lowCross = { Enum.KeyCode.I, Enum.KeyCode.ButtonA },
	step = { Enum.KeyCode.Q, Enum.KeyCode.ButtonB },
}
-- The low guard. The high one is automatic.
local BLOCK_KEYS = {
	Enum.KeyCode.LeftShift,
	Enum.KeyCode.RightShift,
	Enum.KeyCode.C,
	Enum.KeyCode.ButtonL1,
	Enum.KeyCode.ButtonL2,
}
-- The D-pad walks, so the training shortcuts on it need this held down.
local SHORTCUT_HOLD = Enum.KeyCode.ButtonL2
local TRAINING: { [string]: { key: Enum.KeyCode, pad: Enum.KeyCode } } = {
	dummy = { key = Enum.KeyCode.One, pad = Enum.KeyCode.DPadUp },
	reset = { key = Enum.KeyCode.Two, pad = Enum.KeyCode.DPadDown },
	boxer = { key = Enum.KeyCode.Three, pad = Enum.KeyCode.DPadRight },
	leave = { key = Enum.KeyCode.Four, pad = Enum.KeyCode.DPadLeft },
}
-- Two presses of the same D-pad direction this close together make a dash.
local DOUBLE_TAP = 0.28
-- The server may start a dash a little late, after the punch before it. Keep its direction until then.
local DASH_MEMORY = 0.4
local GETUP_KEYS = { Enum.KeyCode.Space, Enum.KeyCode.ButtonA }
-- Jump keys with no job in a fight. ButtonA also jumps, but there it throws the low cross.
local NO_JUMP_KEYS = { Enum.KeyCode.Space }

local function isPad(key: Enum.KeyCode): boolean
	return string.find(key.Name, "^Button") ~= nil
		or string.find(key.Name, "^DPad") ~= nil
		or string.find(key.Name, "^Thumbstick") ~= nil
end

-- The keys for an action on a controller or a keyboard, like "J / Left click". Empty if it has none.
local function describe(keys: { Enum.KeyCode }, pad: boolean): string
	local names: { string } = {}
	for _, key in keys do
		local name = UI.keyName(key)
		-- Both Shift keys share a name, so only say it once.
		if isPad(key) == pad and not table.find(names, name) then
			table.insert(names, name)
		end
	end
	return table.concat(names, " / ")
end

-- One line listing every fight control.
function Input.fightHint(pad: boolean): string
	local parts: { string } = {}
	for _, info in {
		{ keys = ATTACKS.jab, title = "Jab" },
		{ keys = ATTACKS.cross, title = "Cross" },
		{ keys = ATTACKS.hook, title = "Hook" },
		{ keys = ATTACKS.lowJab, title = "Low jab" },
		{ keys = ATTACKS.lowCross, title = "Low cross" },
		{ keys = ATTACKS.step, title = "Step" },
		{ keys = BLOCK_KEYS, title = "Low block" },
	} do
		local names = describe(info.keys, pad)
		if names ~= "" then
			table.insert(parts, names .. "  " .. info.title)
		end
	end
	return table.concat(parts, "     ")
end

function Input.getUpHint(pad: boolean): string
	return describe(GETUP_KEYS, pad)
end

function Input.trainingHint(name: string, pad: boolean): string
	local keys = TRAINING[name]
	return if pad then UI.keyName(SHORTCUT_HOLD) .. " + " .. UI.keyName(keys.pad) else UI.keyName(keys.key)
end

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

-- A D-pad direction as seen from the camera, turned into a direction in the ring.
local function fromCamera(pad: Vector2): Vector3
	local camera = workspace.CurrentCamera
	local look = if camera then camera.CFrame.LookVector else -Vector3.zAxis
	local ahead = Vector3.new(look.X, 0, look.Z)
	ahead = if ahead.Magnitude > 0.01 then ahead.Unit else -Vector3.zAxis
	return (ahead * pad.Y + ahead:Cross(Vector3.yAxis) * pad.X).Unit
end

-- Walks with the D-pad, on top of the default thumbstick controls. A double tap dashes.
local function startDpad(folder: Folder, inTraining: () -> boolean, onDash: (Vector3) -> ())
	local walk = context("WalkContext", folder)
	-- First in line but passing everything on, so training shortcuts still get their presses.
	walk.Priority = 2100
	walk.Sink = false
	local move = Instance.new("InputAction")
	move.Name = "move"
	move.Type = Enum.InputActionType.Direction2D
	local binding = Instance.new("InputBinding")
	binding.Name = "DPad"
	binding.Up = Enum.KeyCode.DPadUp
	binding.Down = Enum.KeyCode.DPadDown
	binding.Left = Enum.KeyCode.DPadLeft
	binding.Right = Enum.KeyCode.DPadRight
	binding.Parent = move
	move.Parent = walk
	local hold = action(walk, "shortcutHold", { SHORTCUT_HOLD }, nil)
	walk.Enabled = true

	local function free(): boolean
		-- In a menu the D-pad moves between buttons instead, and in training the hold makes it run shortcuts.
		local shortcut = inTraining() and hold:GetState() == true
		return not shortcut and not GuiService.SelectedObject
	end

	local wasHeld = false
	local lastTap = Vector2.zero
	local lastTapAt = 0
	move.StateChanged:Connect(function(state: Vector2)
		local held = state.Magnitude > 0.1
		local pressed = held and not wasHeld
		wasHeld = held
		if not pressed then
			return
		end
		if not free() then
			lastTapAt = 0
			return
		end
		local tap = state.Unit
		local now = os.clock()
		if now - lastTapAt <= DOUBLE_TAP and tap:Dot(lastTap) > 0.9 then
			-- Start over, so a third tap doesn't dash again.
			lastTapAt = 0
			onDash(fromCamera(tap))
		else
			lastTap = tap
			lastTapAt = now
		end
	end)

	-- Right after the default controls, so the D-pad wins while it is held.
	local walking = false
	RunService:BindToRenderStep("DpadWalk", Enum.RenderPriority.Input.Value + 1, function()
		local state = move:GetState() :: Vector2
		if state.Magnitude > 0.1 and free() then
			walking = true
			Players.LocalPlayer:Move(Vector3.new(state.X, 0, -state.Y).Unit, true)
		elseif walking then
			-- The last direction sticks until something clears it.
			walking = false
			Players.LocalPlayer:Move(Vector3.zero, false)
		end
	end)
end

function Input.start(
	remotes: Remotes,
	buttons: { [string]: GuiButton },
	inMatch: () -> boolean,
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
		local shortcut = action(training, name, { keys.key }, nil)
		local binding = Instance.new("InputBinding")
		binding.Name = keys.pad.Name
		binding.KeyCode = keys.pad
		binding.PrimaryModifier = SHORTCUT_HOLD
		binding.Parent = shortcut
		shortcut.Pressed:Connect(function()
			onTraining(name)
		end)
	end
	-- Always on: a context ignores keys that were already down when it was enabled, and a guard held
	-- through the bell or a get-up has to count. It only does something once send() runs in a match.
	local guard = context("GuardContext", folder)
	guard.Sink = false
	guard.Enabled = true
	local block = action(guard, "block", BLOCK_KEYS, buttons.block)
	-- Does nothing on purpose: binding the jump keys here stops them reaching the default controls.
	action(fight, "noJump", NO_JUMP_KEYS, nil)

	local dashX, dashZ, dashUntil = 0, 0, 0
	local function send(attack: string?)
		local stepX, stepZ = stepDirection()
		if os.clock() < dashUntil then
			stepX, stepZ = dashX, dashZ
		end
		remotes.CombatInput:FireServer({
			attack = attack,
			block = block:GetState() == true,
			stepX = stepX,
			stepZ = stepZ,
		})
	end

	startDpad(folder, inTraining, function(dir: Vector3)
		if not inFight() then
			return
		end
		dashX, dashZ, dashUntil = dir.X, dir.Z, os.clock() + DASH_MEMORY
		onStep(dir)
		send("step")
	end)

	for name, keys in ATTACKS do
		action(fight, name, keys, buttons[name]).Pressed:Connect(function()
			if not inFight() then
				return
			end
			if name == "step" then
				dashUntil = 0
				local stepX, stepZ = stepDirection()
				onStep(Vector3.new(stepX, 0, stepZ))
			end
			send(name)
		end)
	end
	block.StateChanged:Connect(function()
		if inMatch() then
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
		-- Also during the intro and while someone is down, so the server knows the guard before the first frame.
		if not inMatch() then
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

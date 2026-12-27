--!strict

-- The Controls button in the plaza and the menu behind it, where players pick their own buttons.
-- The rules for that are in Controls. The buttons themselves are in Input.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Controls = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Controls"))
local Input = require(script.Parent:WaitForChild("Input"))
local UI = require(script.Parent:WaitForChild("UI"))

local ControlsMenu = {}

local player = Players.LocalPlayer

-- How long to wait for a press before giving up.
local WAIT_SECONDS = 5
-- Opens the menu on a controller.
local OPEN_BUTTON = Enum.KeyCode.ButtonY

local ROW_COLOR = UI.PANEL:Lerp(UI.LINE, 0.25)
local MOUSE: { [Enum.UserInputType]: string } = {
	[Enum.UserInputType.MouseButton1] = "MouseLeftButton",
	[Enum.UserInputType.MouseButton2] = "MouseRightButton",
	[Enum.UserInputType.MouseButton3] = "MouseMiddleButton",
}

local function button(props: { [string]: any }): TextButton
	local object = UI.new("TextButton", {
		BackgroundColor3 = UI.LINE,
		TextColor3 = UI.CREAM,
		Font = UI.BOLD,
		TextSize = 18,
	}, { UI.corner(8) })
	local parent = props.Parent
	for key, value in props do
		if key ~= "Parent" then
			object[key] = value
		end
	end
	object.Parent = parent
	return object
end

-- The KeyCode name of a key, mouse button or controller button. Nil for touches and movement.
local function keyOf(input: InputObject): string?
	if input.KeyCode ~= Enum.KeyCode.Unknown then
		return input.KeyCode.Name
	end
	return MOUSE[input.UserInputType]
end

local function nameOf(key: string): string
	return UI.keyName((Enum.KeyCode :: any)[key])
end

-- cover(true) makes the lobby close its own panels and hide what would draw over this menu.
function ControlsMenu.new(parent: Instance, cover: (boolean) -> (), save: (Controls.Layout) -> ())
	local gui = UI.new("ScreenGui", {
		Name = "ControlsMenu",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 4,
		Parent = parent,
	})
	local stage = UI.new("Frame", {
		Name = "Stage",
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(1280, 720),
		BackgroundTransparency = 1,
	})
	UI.autoScale(gui, stage)

	-- Right of the coin counter.
	local opener = button({
		Name = "Controls",
		Parent = stage,
		Position = UDim2.new(0.5, 107, 0, 24),
		Size = UDim2.fromOffset(150, 42),
		BackgroundColor3 = UI.PANEL,
		BackgroundTransparency = 0.15,
	})
	local panel = UI.new("Frame", {
		Name = "Panel",
		Parent = stage,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.525),
		Size = UDim2.fromOffset(820, 618),
		BackgroundColor3 = UI.PANEL,
		Visible = false,
		Active = true,
	}, { UI.corner(12), UI.stroke(UI.LINE, 1) })
	UI.trapFocus(panel)
	UI.label({
		Parent = panel,
		Position = UDim2.fromOffset(26, 14),
		Size = UDim2.new(1, -120, 0, 44),
		Font = UI.HEAD,
		TextSize = 36,
		Text = "CONTROLS",
	})
	local closeButton = button({
		Name = "Close",
		Parent = panel,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 18),
		Size = UDim2.fromOffset(84, 40),
		Text = "Close",
	})
	local tabs: { [string]: TextButton } = {}
	for index, info in { { "keyboard", "Keyboard" }, { "pad", "Controller" } } do
		tabs[info[1]] = button({
			Name = info[2],
			Parent = panel,
			Position = UDim2.fromOffset(26 + (index - 1) * 172, 64),
			Size = UDim2.fromOffset(162, 42),
			Text = info[2],
		})
	end
	local message = UI.label({
		Name = "Message",
		Parent = panel,
		Position = UDim2.fromOffset(26, 112),
		Size = UDim2.new(1, -52, 0, 30),
		Font = UI.BOLD,
		TextSize = 18,
		TextColor3 = UI.GOLD,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local note = UI.label({
		Name = "Note",
		Parent = panel,
		Position = UDim2.fromOffset(26, 562),
		Size = UDim2.new(1, -250, 0, 42),
		TextColor3 = UI.MUTED,
		TextWrapped = true,
	})
	local resetButton = button({
		Name = "Reset",
		Parent = panel,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -26, 0, 562),
		Size = UDim2.fromOffset(190, 42),
	})

	type Row = { frame: Frame, title: TextLabel, chips: { TextButton } }
	local rows: { [string]: Row } = {}
	local moveNames: { [string]: string } = {}

	local isOpen = false
	local allowed = true
	local device = "keyboard"
	local confirmingReset = false
	-- Set once the player changes something, because that beats a save that arrives later.
	local changed = false
	-- What a press is being awaited for. It goes up with every wait, so old countdowns stop.
	local waiting: { move: string, slot: number }? = nil
	local waitId = 0
	-- The button that was just picked, until it is let go.
	local holding: string? = nil
	local stickPushed = false

	-- Takes the clicks while waiting, so picking a mouse button doesn't press something here.
	local shield = UI.new("TextButton", {
		Name = "Shield",
		Parent = gui,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		Selectable = false,
		Visible = false,
		ZIndex = 10,
	})

	local function busy(): boolean
		return waiting ~= nil or holding ~= nil
	end

	local function draw()
		local layout = Input.layout()
		for name, tab in tabs do
			tab.BackgroundColor3 = if name == device then UI.RED else UI.LINE
		end
		for move, row in rows do
			local dim = if waiting and waiting.move ~= move then 0.65 else 0
			row.title.TextTransparency = dim
			local keys = layout[device][move]
			for index, chip in row.chips do
				local key = keys[index]
				local picked = waiting ~= nil and waiting.move == move and waiting.slot == index
				chip.Visible = key ~= nil
				chip.TextTransparency = dim
				chip.BackgroundColor3 = if picked then UI.GOLD else UI.LINE
				chip.TextColor3 = if picked then UI.INK else UI.CREAM
				if key and not picked then
					chip.Text = nameOf(key)
				end
			end
		end
		resetButton.Text = if confirmingReset then "Press again to reset" else "Reset this tab"
		resetButton.BackgroundColor3 = if confirmingReset then UI.RED else UI.LINE
		local pad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		opener.Text = if pad then nameOf(OPEN_BUTTON.Name) .. "  Controls" else "Controls"
		note.Text = if UserInputService.PreferredInput == Enum.PreferredInput.Touch
			then "Touch buttons can't be changed yet. This is for a keyboard or controller."
			else "Walking, menus and training shortcuts can't be changed."
	end

	local function flash(move: string)
		local frame = rows[move].frame
		frame.BackgroundColor3 = UI.GOLD:Lerp(UI.PANEL, 0.35)
		TweenService:Create(frame, TweenInfo.new(0.9), { BackgroundColor3 = ROW_COLOR }):Play()
	end

	local back: InputContext
	local openContext: InputContext
	local function updateContexts()
		shield.Visible = busy()
		back.Enabled = isOpen and not busy()
		openContext.Enabled = allowed and not isOpen
	end

	-- Ends a wait. After a pick the menu stays off until that button is let go.
	local function stopWaiting(text: string, picked: string?)
		local was = waiting
		if not was then
			return
		end
		waiting = nil
		waitId = waitId + 1
		holding = picked
		message.Text = text
		draw()
		updateContexts()
		local function done()
			holding = nil
			updateContexts()
			if isOpen then
				UI.focus(rows[was.move].chips[was.slot])
			end
		end
		if not picked then
			done()
			return
		end
		local id = waitId
		task.spawn(function()
			-- A controller that is unplugged may never say it let go.
			local deadline = os.clock() + 2
			while holding and os.clock() < deadline do
				task.wait()
			end
			-- One more frame, so the release doesn't press the button that gets selected.
			task.wait()
			if id == waitId then
				done()
			end
		end)
	end

	local function countDown(chip: TextButton)
		waitId = waitId + 1
		local id = waitId
		task.spawn(function()
			for left = WAIT_SECONDS, 1, -1 do
				if id ~= waitId then
					return
				end
				chip.Text = "Press...  " .. left
				task.wait(1)
			end
			if id == waitId then
				stopWaiting("Nothing changed.", nil)
			end
		end)
	end

	local function startWaiting(move: string, slot: number)
		if busy() then
			return
		end
		confirmingReset = false
		waiting = { move = move, slot = slot }
		message.Text = "Press "
			.. (if device == "pad" then "a controller button" else "a key or mouse button")
			.. " for "
			.. string.upper(moveNames[move])
			.. "."
		GuiService.SelectedObject = nil
		draw()
		updateContexts()
		countDown(rows[move].chips[slot])
	end

	-- A button that can't be used says why and keeps waiting, with a new countdown.
	local function refuse(text: string)
		if waiting then
			message.Text = text
			countDown(rows[waiting.move].chips[waiting.slot])
		end
	end

	local function pick(key: string)
		local target = waiting
		if not target then
			return
		end
		if Controls.isPad(key) ~= (device == "pad") then
			refuse(if device == "pad" then "Press a button on the controller." else "Press a key or a mouse button.")
			return
		elseif not Controls.allowed(device, key) then
			refuse(nameOf(key) .. " " .. Controls.refusal(key) .. ". Try another one.")
			return
		end
		local layout = Input.layout()
		local traded, different = Controls.assign(layout[device], target.move, target.slot, key)
		local name = moveNames[target.move]
		if not different then
			stopWaiting(name .. " already has " .. nameOf(key) .. ". Nothing changed.", key)
			return
		end
		changed = true
		local old = Input.layout()[device][target.move][target.slot]
		Input.setLayout(layout)
		save(layout)
		local text = name .. " is now " .. nameOf(key) .. "."
		if traded == target.move then
			text = name .. "'s two buttons traded places."
		elseif traded then
			text = text .. " " .. moveNames[traded] .. " moved to " .. nameOf(old) .. "."
			flash(traded)
		end
		flash(target.move)
		stopWaiting(text, key)
	end

	local function showTab(name: string)
		device = name
		confirmingReset = false
		message.Text = "Pick a button to change it."
		draw()
	end

	local function focusMenu()
		if isOpen and not busy() then
			UI.focus(rows.jab.chips[1])
		end
	end

	local screen = {}

	function screen.close()
		if not isOpen then
			return
		end
		isOpen = false
		stopWaiting("", nil)
		holding = nil
		waitId = waitId + 1
		panel.Visible = false
		GuiService.SelectedObject = nil
		ProximityPromptService.Enabled = true
		updateContexts()
		cover(false)
	end

	local function open()
		if isOpen or not allowed then
			return
		end
		isOpen = true
		cover(true)
		-- E would use a stand nearby.
		ProximityPromptService.Enabled = false
		showTab(if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then "pad" else "keyboard")
		panel.Visible = true
		updateContexts()
		focusMenu()
	end

	-- Off in a match and while a fight is offered. That also closes the menu.
	function screen.allow(value: boolean)
		allowed = value
		if not value then
			screen.close()
		end
		opener.Visible = value
		updateContexts()
	end

	back = UI.backButton("ControlsBackContext", screen.close)
	openContext = UI.new("InputContext", { Name = "ControlsOpenContext", Priority = 2000, Sink = true, Enabled = false })
	local openAction = UI.new("InputAction", { Name = "open", Type = Enum.InputActionType.Bool, Parent = openContext })
	UI.new("InputBinding", { KeyCode = OPEN_BUTTON, Parent = openAction })
	openAction.Pressed:Connect(function()
		-- Not from inside another menu.
		if not GuiService.SelectedObject then
			open()
		end
	end)
	openContext.Parent = ReplicatedStorage

	opener.Activated:Connect(function()
		if isOpen then
			screen.close()
		else
			open()
		end
	end)
	closeButton.Activated:Connect(screen.close)
	for name, tab in tabs do
		tab.Activated:Connect(function()
			showTab(name)
		end)
	end
	resetButton.Activated:Connect(function()
		local layout = Input.layout()
		if Controls.isDefault(device, layout[device]) then
			message.Text = "These are the defaults already."
			return
		elseif not confirmingReset then
			confirmingReset = true
			draw()
			return
		end
		changed = true
		layout[device] = Controls.defaults()[device]
		Input.setLayout(layout)
		save(layout)
		showTab(device)
		message.Text = "Back to the defaults."
	end)

	for index, info in Controls.MOVES do
		moveNames[info.id] = info.name
		local frame = UI.new("Frame", {
			Name = info.id,
			Parent = panel,
			Position = UDim2.fromOffset(26, 148 + (index - 1) * 51),
			Size = UDim2.new(1, -52, 0, 47),
			BackgroundColor3 = ROW_COLOR,
		}, { UI.corner(8) })
		local title = UI.label({
			Parent = frame,
			Position = UDim2.fromOffset(16, 0),
			Size = UDim2.fromOffset(300, 47),
			Font = UI.BOLD,
			TextSize = 20,
			Text = info.name,
		})
		local chips = {}
		for slot = 1, 2 do
			local chip = button({
				Name = "Button" .. slot,
				Parent = frame,
				Position = UDim2.new(1, -412 + (slot - 1) * 206, 0, 4),
				Size = UDim2.fromOffset(200, 39),
			})
			chip.Activated:Connect(function()
				startWaiting(info.id, slot)
			end)
			chips[slot] = chip
		end
		rows[info.id] = { frame = frame, title = title, chips = chips }
	end

	UserInputService.InputBegan:Connect(function(input)
		if not isOpen then
			return
		end
		if waiting and input.UserInputType == Enum.UserInputType.Touch then
			stopWaiting("Nothing changed.", nil)
			return
		end
		local key = keyOf(input)
		if not key then
			return
		elseif waiting then
			pick(key)
		elseif not holding and key ~= "MouseLeftButton" then
			-- Show what a button does.
			for move, keys in Input.layout()[device] do
				if table.find(keys, Controls.same(key)) then
					flash(move)
				end
			end
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		local stick = input.KeyCode == Enum.KeyCode.Thumbstick1 or input.KeyCode == Enum.KeyCode.Thumbstick2
		if waiting and stick then
			local pushed = input.Position.Magnitude > 0.6
			if pushed and not stickPushed then
				pick(input.KeyCode.Name)
			end
			stickPushed = pushed
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if holding and keyOf(input) == holding then
			holding = nil
		end
	end)
	local function giveUp()
		stopWaiting("Nothing changed.", nil)
	end
	GuiService.MenuOpened:Connect(giveUp)
	UserInputService.WindowFocusReleased:Connect(giveUp)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		draw()
		focusMenu()
	end)

	local function readSaved()
		local text = player:GetAttribute("Controls")
		if changed or type(text) ~= "string" then
			return
		end
		local ok, data = pcall(HttpService.JSONDecode, HttpService, text)
		if ok then
			Input.setLayout(Controls.fill((Controls.check(data))))
			draw()
		end
	end
	player:GetAttributeChangedSignal("Controls"):Connect(readSaved)
	readSaved()

	draw()
	updateContexts()
	return screen
end

return ControlsMenu

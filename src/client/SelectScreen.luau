--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boxers = require(Shared:WaitForChild("Boxers"))
local Config = require(Shared:WaitForChild("Config"))
local Difficulty = require(Shared:WaitForChild("Difficulty"))
local Gear = require(Shared:WaitForChild("Gear"))
local Types = require(Shared:WaitForChild("Types"))

local FighterAnimator = require(script.Parent:WaitForChild("FighterAnimator"))
local UI = require(script.Parent:WaitForChild("UI"))

type Card = {
	button: TextButton,
	stroke: UIStroke,
	tag: TextLabel,
	viewport: ViewportFrame,
	-- Rebuilt whenever the gear changes, so the numbers always include it.
	stats: Frame,
	preview: Model?,
}

-- One choice, drawn the same on the closed dropdown and in its open list.
type Option = {
	button: TextButton,
	stroke: UIStroke,
	strip: Frame,
	name: TextLabel,
	effect: TextLabel,
}

type Dropdown = {
	head: Option,
	arrow: TextLabel,
	list: Frame,
	-- By gear id. "" is wearing nothing.
	rows: { [string]: Option },
}

local SelectScreen = {}

-- Every card has to fit side by side, as wide as the dropdowns under them.
local CARD_GAP = 12
local CARD_W = math.min(292, math.floor((1216 + CARD_GAP) / #Boxers.list()) - CARD_GAP)
local CARD_H = 438

local player = Players.LocalPlayer

local function signed(value: number): string
	return if value >= 0 then "+" .. value else tostring(value)
end

-- Numbers changed by gear are gold.
local function moveTable(parent: Instance, y: number, boxer: Boxers.Boxer, base: Boxers.Boxer)
	local columns = { { 18, 42 }, { 58, 53 }, { 116, 54 }, { 168, 47 } }
	local function row(rowY: number, cells: { string }, color: Color3, font: Enum.Font, plain: { string }?)
		for index, text in cells do
			UI.label({
				Parent = parent,
				Position = UDim2.fromOffset(columns[index][1], rowY),
				Size = UDim2.fromOffset(columns[index][2], 16),
				Text = text,
				TextSize = 13,
				Font = font,
				TextColor3 = if plain and plain[index] ~= text then UI.GOLD else color,
				TextXAlignment = if index == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right,
			})
		end
	end
	row(y, { "Punch", "Startup", "Damage", "On hit" }, UI.MUTED, UI.BODY)
	for index, id in { "jab", "cross", "hook" } do
		local function cells(move: Boxers.Move): { string }
			return { move.name, move.startup .. "f", tostring(move.damage), signed(Boxers.advantage(move)) }
		end
		row(y + index * 18, cells(boxer.moves[id]), UI.CREAM, UI.BOLD, cells(base.moves[id]))
	end
end

local function lighten(color: Color3): Color3
	return color:Lerp(Color3.new(1, 1, 1), 0.28)
end

-- Fills each card with the player's own avatar in guard, ready for Gear.dress.
local function fillPreview(viewport: ViewportFrame, character: Model): Model?
	character.Archivable = true
	local model = character:Clone()
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") or descendant:IsA("BillboardGui") or descendant:IsA("Highlight") then
			descendant:Destroy()
		end
	end
	Gear.undress(model)
	if not FighterAnimator.poseStatic(model) then
		model:Destroy()
		return nil
	end
	model.Parent = viewport

	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.lookAt(Vector3.new(-2.4, 1.6, -8.6), Vector3.new(0, 0.55, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	return model
end

function SelectScreen.new(parent: Instance, onPick: (string, string, string, string) -> (), onBack: () -> ())
	local gui = UI.new("ScreenGui", {
		Name = "BoxerSelect",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 5,
		Enabled = false,
		Parent = parent,
	})
	UI.new("Frame", {
		Parent = gui,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = UI.INK,
		BackgroundTransparency = 0.3,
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

	UI.label({
		Parent = stage,
		Position = UDim2.fromOffset(0, 10),
		Size = UDim2.new(1, 0, 0, 56),
		Text = "CHOOSE YOUR BOXER",
		Font = UI.HEAD,
		TextSize = 48,
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	local cards: { [string]: Card } = {}
	local list = Boxers.list()
	local selected = list[1].id
	-- Gear ids by slot, "" for none. Empty until the screen first opens.
	local gear: { [string]: string } = {}
	local function refreshGear()
		for id, card in cards do
			local base = Boxers.get(id) :: Boxers.Boxer
			local boxer = Gear.build(id, gear.gloves, gear.shoes) :: Boxers.Boxer
			card.stats:ClearAllChildren()
			UI.statBars(card.stats, 0, 20, boxer, lighten(boxer.color))
			moveTable(card.stats, 108, boxer, base)
			if card.preview then
				Gear.dress(card.preview, boxer)
			end
		end
	end
	local function highlight()
		for id, card in cards do
			local on = id == selected
			local color = lighten((Boxers.get(id) :: Boxers.Boxer).color)
			TweenService:Create(card.stroke, TweenInfo.new(0.12), {
				Color = if on then UI.GOLD else UI.LINE,
				Thickness = if on then 4 else 1,
			}):Play()
			card.viewport.BackgroundColor3 = if on then color else color:Lerp(UI.INK, 0.45)
		end
	end

	local totalWidth = #list * CARD_W + (#list - 1) * CARD_GAP
	for index, boxer in list do
		local accent = lighten(boxer.color)
		local card = UI.new("TextButton", {
			Name = boxer.id,
			Parent = stage,
			Position = UDim2.new(0.5, -totalWidth / 2 + (index - 1) * (CARD_W + CARD_GAP), 0, 72),
			Size = UDim2.fromOffset(CARD_W, CARD_H),
			BackgroundColor3 = UI.PANEL,
			AutoButtonColor = false,
			Text = "",
			SelectionOrder = index,
		}, { UI.corner(10) })
		local stroke = UI.stroke(UI.LINE, 1)
		stroke.Parent = card

		local viewport = UI.new("ViewportFrame", {
			Parent = card,
			Size = UDim2.new(1, 0, 0, 118),
			BackgroundColor3 = accent,
			Ambient = Color3.fromRGB(170, 164, 170),
			LightColor = Color3.fromRGB(255, 244, 226),
			LightDirection = Vector3.new(0.6, -1, 1),
		}, { UI.corner(10) })

		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(18, 119),
			Size = UDim2.new(1, -36, 0, 38),
			Text = string.upper(boxer.name),
			Font = UI.HEAD,
			TextSize = 34,
		})
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(18, 155),
			Size = UDim2.new(1, -36, 0, 18),
			Text = boxer.style,
			TextSize = 14,
			TextColor3 = UI.MUTED,
		})
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(18, 175),
			Size = UDim2.new(1, -36, 0, 64),
			Text = boxer.blurb,
			TextSize = 13,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
		})

		local stats = UI.new("Frame", {
			Name = "Stats",
			Parent = card,
			Position = UDim2.fromOffset(0, 240),
			Size = UDim2.new(1, 0, 0, 190),
			BackgroundTransparency = 1,
		})

		local tag = UI.label({
			Parent = card,
			Position = UDim2.fromOffset(12, 12),
			Size = UDim2.fromOffset(118, 26),
			BackgroundTransparency = 0,
			BackgroundColor3 = UI.GOLD,
			TextColor3 = UI.INK,
			Text = "LOCKED IN",
			Font = UI.BOLD,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Center,
			Visible = false,
		})
		UI.corner(6).Parent = tag

		cards[boxer.id] = { button = card, stroke = stroke, tag = tag, viewport = viewport, stats = stats, preview = nil }
		card.Activated:Connect(function()
			selected = boxer.id
			highlight()
		end)
	end

	-- Gloves, shoes and badge: a dropdown for each, side by side under the cards.
	local training = false
	local function owns(id: string): boolean
		return player:GetAttribute("Owns_" .. id) == true
	end
	-- Everything is free to try in training, except the badge that doesn't exist yet.
	local function canUse(id: string): boolean
		return id == "" or (id ~= "mystery" and (training or owns(id)))
	end

	local dropdowns: { [string]: Dropdown } = {}
	local openSlot: string? = nil
	-- Fills the screen behind an open list, so a click anywhere else closes it.
	local backdrop = UI.new("TextButton", {
		Name = "Backdrop",
		Parent = stage,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(4, 4),
		ZIndex = 9,
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		Visible = false,
	})
	local function setOpen(slot: string?)
		local before = openSlot
		openSlot = slot
		backdrop.Visible = slot ~= nil
		for id, dropdown in dropdowns do
			dropdown.list.Visible = id == slot
			dropdown.arrow.Text = if id == slot then "▲" else "▼"
		end
		if slot then
			local rows = dropdowns[slot].rows
			UI.focus((rows[gear[slot] or ""] or rows[""]).button)
		elseif before then
			UI.focus(dropdowns[before].head.button)
		end
	end
	backdrop.Activated:Connect(function()
		setOpen(nil)
	end)

	local function option(props: { [string]: any }): Option
		local stroke = UI.stroke(UI.LINE, 1)
		local button = UI.new("TextButton", {
			BackgroundColor3 = UI.PANEL,
			Text = "",
			SelectionOrder = 8,
		}, { UI.corner(8), stroke })
		local strip = UI.new("Frame", {
			Parent = button,
			Position = UDim2.fromOffset(8, 9),
			Size = UDim2.new(0, 6, 1, -18),
			BackgroundColor3 = UI.LINE,
		}, { UI.corner(3) })
		local name = UI.label({
			Parent = button,
			Position = UDim2.fromOffset(26, 0),
			Size = UDim2.new(0, 130, 1, 0),
			Font = UI.BOLD,
			TextSize = 16,
		})
		local effect = UI.label({
			Parent = button,
			Position = UDim2.fromOffset(158, 0),
			Size = UDim2.new(1, -190, 1, 0),
			TextSize = 13,
			TextColor3 = UI.MUTED,
			TextXAlignment = Enum.TextXAlignment.Right,
		})
		local parent = props.Parent
		for key, value in props do
			if key ~= "Parent" then
				button[key] = value
			end
		end
		button.Parent = parent
		return { button = button, stroke = stroke, strip = strip, name = name, effect = effect }
	end

	local DROP_W = 394
	local ROW_H = 46
	local function dropdown(index: number, slot: string, ids: { string })
		local x = 32 + (index - 1) * (DROP_W + 17)
		UI.label({
			Parent = stage,
			Position = UDim2.fromOffset(x, 517),
			Size = UDim2.fromOffset(300, 18),
			Text = string.upper(slot),
			Font = UI.BOLD,
			TextSize = 13,
			TextColor3 = UI.MUTED,
		})
		local head = option({
			Name = slot,
			Parent = stage,
			Position = UDim2.fromOffset(x, 541),
			Size = UDim2.fromOffset(DROP_W, 50),
		})
		local arrow = UI.label({
			Parent = head.button,
			Position = UDim2.new(1, -30, 0, 0),
			Size = UDim2.new(0, 24, 1, 0),
			Text = "▼",
			TextSize = 26,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		-- Opens upward, because the fight buttons are right below.
		local frame = UI.new("Frame", {
			Name = slot .. "List",
			Parent = stage,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromOffset(x, 537),
			Size = UDim2.fromOffset(DROP_W, #ids * (ROW_H + 6) + 10),
			BackgroundColor3 = UI.INK,
			Active = true,
			Visible = false,
			ZIndex = 10,
		}, { UI.corner(10), UI.stroke(UI.GOLD, 2) })
		UI.trapFocus(frame)
		local rows: { [string]: Option } = {}
		for row, id in ids do
			rows[id] = option({
				Name = if id == "" then "None" else id,
				Parent = frame,
				Position = UDim2.fromOffset(8, 8 + (row - 1) * (ROW_H + 6)),
				Size = UDim2.new(1, -16, 0, ROW_H),
			})
			rows[id].button.Activated:Connect(function()
				if not canUse(id) then
					return
				end
				if gear[slot] ~= id then
					gear[slot] = id
					refreshGear()
				end
				setOpen(nil)
			end)
		end
		head.button.Activated:Connect(function()
			setOpen(if openSlot == slot then nil else slot)
		end)
		dropdowns[slot] = { head = head, arrow = arrow, list = frame, rows = rows }
	end
	for index, slot in Gear.SLOTS do
		local ids = { "" }
		for _, item in Gear.list() do
			if item.slot == slot then
				table.insert(ids, item.id)
			end
		end
		dropdown(index, slot, ids)
	end
	-- Placeholder until there are badges to pick. They will work with every boxer.
	dropdown(#Gear.SLOTS + 1, "badge", { "", "mystery" })

	local function paint(target: Option, id: string, slot: string)
		local item = Gear.get(id)
		local usable = canUse(id)
		target.strip.BackgroundColor3 = if item then item.color elseif id == "mystery" then UI.GOLD else UI.LINE
		if item then
			target.name.Text = item.name
			target.effect.Text = if usable then item.effect else item.price .. " coins in the shop"
		elseif id == "mystery" then
			target.name.Text = "Mystery badge"
			target.effect.Text = "COMING SOON"
		elseif slot == "badge" then
			target.name.Text = "No badge"
			target.effect.Text = "COMING SOON"
		else
			target.name.Text = "Standard"
			target.effect.Text = "No bonus"
		end
		target.effect.TextColor3 = if usable and slot ~= "badge" then UI.MUTED else UI.GOLD
		target.name.TextTransparency = if usable then 0 else 0.45
	end
	local function paintDropdowns()
		for slot, dropdown in dropdowns do
			local worn = gear[slot] or ""
			paint(dropdown.head, worn, slot)
			dropdown.head.stroke.Color = if worn ~= "" or openSlot == slot then UI.GOLD else UI.LINE
			for id, row in dropdown.rows do
				paint(row, id, slot)
				row.stroke.Color = if id == worn then UI.GOLD else UI.LINE
				row.stroke.Thickness = if id == worn then 2 else 1
			end
			-- The plain badge row has nothing to announce. Only the closed dropdown and the mystery one do.
			if slot == "badge" then
				dropdown.rows[""].effect.Text = ""
			end
		end
	end

	local function action(name: string, offset: number, color: Color3, textColor: Color3): TextButton
		return UI.new("TextButton", {
			Name = name,
			Parent = stage,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, offset, 0, 608),
			Size = UDim2.fromOffset(270, 54),
			BackgroundColor3 = color,
			TextColor3 = textColor,
			Font = UI.HEAD,
			TextSize = 26,
			Text = "",
			SelectionOrder = 10,
		}, { UI.corner(8) })
	end
	local confirm = action("Confirm", 0, UI.RED, UI.CREAM)
	local back = action("Back", -145, UI.LINE, UI.CREAM)
	back.Text = "BACK TO LOBBY"
	local status = UI.label({
		Parent = stage,
		Position = UDim2.fromOffset(0, 670),
		Size = UDim2.new(1, 0, 0, 24),
		TextSize = 15,
		TextColor3 = UI.MUTED,
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	-- How well the CPU plays. Beside the fight buttons, and only there for CPU fights.
	-- Remembered until the player leaves the game.
	local level = Difficulty.DEFAULT
	local levels = UI.new("Frame", {
		Name = "Levels",
		Parent = stage,
		Position = UDim2.fromOffset(938, 608),
		Size = UDim2.fromOffset(310, 80),
		BackgroundTransparency = 1,
		Visible = false,
	})
	UI.label({
		Parent = levels,
		Position = UDim2.fromOffset(0, 60),
		Size = UDim2.new(1, 0, 0, 18),
		Text = "CPU DIFFICULTY",
		Font = UI.BOLD,
		TextSize = 13,
		TextColor3 = UI.MUTED,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local levelButtons: { [string]: { name: TextLabel, stroke: UIStroke } } = {}
	local function paintLevels()
		for id, entry in levelButtons do
			local on = id == level
			entry.stroke.Color = if on then UI.GOLD else UI.LINE
			entry.stroke.Thickness = if on then 3 else 1
			entry.name.TextColor3 = if on then UI.GOLD else UI.CREAM
		end
	end
	for index, item in Difficulty.list() do
		local stroke = UI.stroke(UI.LINE, 1)
		local button = UI.new("TextButton", {
			Name = item.id,
			Parent = levels,
			Position = UDim2.fromOffset((index - 1) * 105, 0),
			Size = UDim2.fromOffset(100, 54),
			BackgroundColor3 = UI.PANEL,
			Text = "",
			SelectionOrder = 10 + index,
		}, { UI.corner(8), stroke })
		local name = UI.label({
			Parent = button,
			Position = UDim2.fromOffset(0, 5),
			Size = UDim2.new(1, 0, 0, 26),
			Text = string.upper(item.name),
			Font = UI.HEAD,
			TextSize = 22,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		UI.label({
			Parent = button,
			Position = UDim2.fromOffset(0, 31),
			Size = UDim2.new(1, 0, 0, 18),
			Text = "x" .. Config.LEVEL_REWARDS[item.id] .. " coins",
			TextSize = 14,
			TextColor3 = UI.MUTED,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		levelButtons[item.id] = { name = name, stroke = stroke }
		button.Activated:Connect(function()
			level = item.id
			paintLevels()
		end)
	end
	paintLevels()

	local function choice(): string
		return selected .. "|" .. gear.gloves .. "|" .. gear.shoes
	end
	local sent = ""
	confirm.Activated:Connect(function()
		if canUse(selected) then
			sent = choice()
			onPick(selected, gear.gloves, gear.shoes, level)
		end
	end)
	back.Activated:Connect(onBack)
	local backContext = UI.backButton("SelectBackContext", function()
		if openSlot then
			setOpen(nil)
		elseif back.Visible then
			onBack()
		end
	end)
	-- Picking up a controller while choosing.
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		if gui.Enabled then
			UI.focus(if openSlot then dropdowns[openSlot].rows[""].button else cards[selected].button)
		end
	end)

	highlight()

	-- Runs while the screen is open, until every card has a whole avatar on it.
	local filling = false
	local function fillPreviews()
		if filling then
			return
		end
		filling = true
		local missing = true
		while missing and gui.Enabled do
			missing = false
			local character = player.Character
			local ready = character ~= nil and player:HasAppearanceLoaded()
			for _, card in cards do
				if not card.preview then
					card.preview = if ready and character then fillPreview(card.viewport, character) else nil
					missing = missing or card.preview == nil
				end
			end
			if missing then
				task.wait(0.3)
			end
		end
		filling = false
		refreshGear()
	end

	local screen = {}

	function screen.update(snap: Types.Snapshot?)
		local visible = snap ~= nil and snap.phase == "select"
		training = snap ~= nil and snap.mode == "training"
		if visible and not gui.Enabled then
			-- A boxer tried in training may still be locked everywhere else.
			if not canUse(selected) then
				selected = list[1].id
				highlight()
			end
			-- Keep the gear picked last time, unless it was only borrowed in training.
			for _, slot in Gear.SLOTS do
				if not gear[slot] or not canUse(gear[slot]) then
					gear[slot] = player:GetAttribute("Equipped_" .. slot) or ""
				end
			end
			refreshGear()
			gui.Enabled = true
			backContext.Enabled = true
			task.spawn(fillPreviews)
			UI.focus(cards[selected].button)
		elseif not visible and gui.Enabled then
			setOpen(nil)
			gui.Enabled = false
			backContext.Enabled = false
			GuiService.SelectedObject = nil
		end
		if not visible or not snap then
			return
		end

		for id, card in cards do
			local owned = owns(id)
			local usable = canUse(id)
			local boxer = Boxers.get(id) :: Boxers.Boxer
			card.tag.Visible = snap.picked == id or not owned
			card.tag.Text = if snap.picked == id
				then "LOCKED IN"
				elseif training then "FREE TO TRY"
				else boxer.price .. " COINS"
			card.tag.BackgroundColor3 = if owned then UI.GOLD else UI.INK
			card.tag.TextColor3 = if owned then UI.INK else UI.GOLD
			card.viewport.ImageTransparency = if usable then 0 else 0.55
		end

		paintDropdowns()

		local usable = canUse(selected)
		confirm.BackgroundTransparency = if usable then 0 else 0.6
		confirm.TextTransparency = if usable then 0 else 0.3
		local solo = snap.players < 2
		back.Visible = solo
		levels.Visible = snap.mode == "cpu"
		confirm.Position = UDim2.new(0.5, if solo then 145 else 0, 0, 608)
		if not usable then
			confirm.Text = "SOLD IN THE SHOP"
		elseif snap.waiting then
			confirm.Text = if sent == choice()
				then "LOCKED IN"
				elseif snap.picked == selected then "CHANGE GEAR"
				else "SWITCH BOXER"
		elseif snap.mode == "training" then
			confirm.Text = "START TRAINING"
		else
			confirm.Text = if solo then "FIGHT" else "LOCK IN"
		end

		if solo then
			status.Text = if snap.mode == "training"
				then "Every boxer and all gear are free to try here. Practice against a dummy, with live frame data."
				else "One round. Drop them, or land more punches before the bell."
		else
			status.Text = (if snap.waiting
				then "Waiting for the other player."
				elseif snap.opponentReady then "The other player is locked in."
				else "Pick your boxer.") .. "  " .. math.ceil(snap.selectLeft) .. "s"
		end
	end

	return screen
end

return SelectScreen

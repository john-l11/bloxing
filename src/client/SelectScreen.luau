--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boxers = require(Shared:WaitForChild("Boxers"))
local Types = require(Shared:WaitForChild("Types"))

local FighterAnimator = require(script.Parent:WaitForChild("FighterAnimator"))
local UI = require(script.Parent:WaitForChild("UI"))

type Card = {
	button: TextButton,
	stroke: UIStroke,
	tag: TextLabel,
	viewport: ViewportFrame,
}

local SelectScreen = {}

local CARD_W = 372
local CARD_H = 496
local CARD_GAP = 24

local player = Players.LocalPlayer

local function statBar(parent: Instance, y: number, name: string, value: number, color: Color3)
	UI.label({
		Parent = parent,
		Position = UDim2.fromOffset(18, y),
		Size = UDim2.fromOffset(80, 16),
		Text = name,
		TextSize = 13,
		TextColor3 = UI.MUTED,
	})
	UI.new("Frame", {
		Parent = parent,
		Position = UDim2.fromOffset(100, y + 4),
		Size = UDim2.new(1, -118, 0, 8),
		BackgroundColor3 = UI.INK,
	}, {
		UI.corner(4),
		UI.new("Frame", {
			Size = UDim2.fromScale(math.clamp(value, 0.06, 1), 1),
			BackgroundColor3 = color,
		}, { UI.corner(4) }),
	})
end

local function signed(value: number): string
	return if value >= 0 then "+" .. value else tostring(value)
end

local function moveTable(parent: Instance, y: number, boxer: Boxers.Boxer)
	local columns = { { 18, 90 }, { 118, 70 }, { 198, 70 }, { 278, 76 } }
	local function row(rowY: number, cells: { string }, color: Color3, font: Enum.Font)
		for index, text in cells do
			UI.label({
				Parent = parent,
				Position = UDim2.fromOffset(columns[index][1], rowY),
				Size = UDim2.fromOffset(columns[index][2], 16),
				Text = text,
				TextSize = 13,
				Font = font,
				TextColor3 = color,
				TextXAlignment = if index == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right,
			})
		end
	end
	row(y, { "Punch", "Startup", "Damage", "On hit" }, UI.MUTED, UI.BODY)
	for index, id in { "jab", "cross", "hook" } do
		local move = boxer.moves[id]
		row(y + index * 18, {
			move.name,
			move.startup .. "f",
			tostring(move.damage),
			signed(Boxers.advantage(move)),
		}, UI.CREAM, UI.BOLD)
	end
end

local function lighten(color: Color3): Color3
	return color:Lerp(Color3.new(1, 1, 1), 0.28)
end

-- Fills each card with the player's own avatar in guard, wearing that boxer's gloves.
local function fillPreview(viewport: ViewportFrame, character: Model, color: Color3)
	character.Archivable = true
	local model = character:Clone()
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") or descendant:IsA("BillboardGui") or descendant:IsA("Highlight") or descendant.Name == "BoxerGlove" then
			descendant:Destroy()
		end
	end
	FighterAnimator.poseStatic(model)
	for _, name in { "LeftHand", "RightHand" } do
		local hand = model:FindFirstChild(name)
		if hand and hand:IsA("BasePart") then
			local glove = Instance.new("Part")
			glove.Shape = Enum.PartType.Ball
			glove.Size = Vector3.one * 1.15
			glove.Color = color
			glove.Material = Enum.Material.SmoothPlastic
			glove.CFrame = hand.CFrame
			glove.Parent = model
		end
	end
	model.Parent = viewport

	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.lookAt(Vector3.new(-2.4, 1.6, -8.6), Vector3.new(0, 0.55, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

function SelectScreen.new(parent: Instance, onPick: (string, string) -> ())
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
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 58),
		Text = "CHOOSE YOUR BOXER",
		Font = UI.HEAD,
		TextSize = 54,
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	local cards: { [string]: Card } = {}
	local list = Boxers.list()
	local selected = list[1].id
	local reachMax, speedMax, powerMax, staminaMax, fastest = 0, 0, 0, 0, math.huge
	for _, boxer in list do
		reachMax = math.max(reachMax, boxer.reach)
		speedMax = math.max(speedMax, boxer.walkSpeed)
		powerMax = math.max(powerMax, boxer.moves.hook.damage)
		-- Defense scales damage taken, so effective stamina is what matters.
		staminaMax = math.max(staminaMax, boxer.maxStamina / boxer.defense)
		fastest = math.min(fastest, boxer.moves.jab.startup)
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
			Position = UDim2.new(0.5, -totalWidth / 2 + (index - 1) * (CARD_W + CARD_GAP), 0, 108),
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
			Size = UDim2.new(1, 0, 0, 184),
			BackgroundColor3 = accent,
			Ambient = Color3.fromRGB(170, 164, 170),
			LightColor = Color3.fromRGB(255, 244, 226),
			LightDirection = Vector3.new(0.6, -1, 1),
		}, { UI.corner(10) })

		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(18, 190),
			Size = UDim2.new(1, -36, 0, 38),
			Text = string.upper(boxer.name),
			Font = UI.HEAD,
			TextSize = 34,
		})
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(18, 194),
			Size = UDim2.new(1, -36, 0, 34),
			Text = boxer.style,
			TextSize = 15,
			TextColor3 = UI.MUTED,
			TextXAlignment = Enum.TextXAlignment.Right,
		})
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(18, 230),
			Size = UDim2.new(1, -36, 0, 54),
			Text = boxer.blurb,
			TextSize = 14,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
		})

		statBar(card, 294, "Reach", boxer.reach / reachMax, accent)
		statBar(card, 314, "Feet", boxer.walkSpeed / speedMax, accent)
		statBar(card, 334, "Hands", fastest / boxer.moves.jab.startup, accent)
		statBar(card, 354, "Power", boxer.moves.hook.damage / powerMax, accent)
		statBar(card, 374, "Chin", (boxer.maxStamina / boxer.defense) / staminaMax, accent)
		moveTable(card, 406, boxer)

		local tag = UI.label({
			Parent = card,
			Position = UDim2.fromOffset(12, 12),
			Size = UDim2.fromOffset(92, 26),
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

		cards[boxer.id] = { button = card, stroke = stroke, tag = tag, viewport = viewport }
		card.Activated:Connect(function()
			selected = boxer.id
			highlight()
		end)
	end

	local function action(name: string, x: number, color: Color3, textColor: Color3): TextButton
		return UI.new("TextButton", {
			Name = name,
			Parent = stage,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, x, 0, 624),
			Size = UDim2.fromOffset(270, 54),
			BackgroundColor3 = color,
			TextColor3 = textColor,
			Font = UI.HEAD,
			TextSize = 26,
			Text = "",
			SelectionOrder = 10,
		}, { UI.corner(8) })
	end
	local solo = action("Solo", -145, UI.RED, UI.CREAM)
	solo.Text = "FIGHT THE CPU"
	local versus = action("Versus", 145, UI.CREAM, UI.INK)
	local status = UI.label({
		Parent = stage,
		Position = UDim2.fromOffset(0, 684),
		Size = UDim2.new(1, 0, 0, 24),
		TextSize = 15,
		TextColor3 = UI.MUTED,
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	local canVersus = false
	solo.Activated:Connect(function()
		onPick(selected, "solo")
	end)
	versus.Activated:Connect(function()
		if canVersus then
			onPick(selected, "queue")
		end
	end)

	highlight()

	task.spawn(function()
		local character = player.Character or player.CharacterAdded:Wait()
		character:WaitForChild("HumanoidRootPart", 10)
		local deadline = os.clock() + 10
		while not player:HasAppearanceLoaded() and os.clock() < deadline do
			task.wait(0.2)
		end
		character = player.Character or character
		for _, boxer in list do
			fillPreview(cards[boxer.id].viewport, character, boxer.color)
		end
	end)

	local screen = {}

	function screen.update(snap: Types.Snapshot?)
		local visible = snap ~= nil and snap.phase == "select"
		if visible and not gui.Enabled then
			gui.Enabled = true
			if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
				GuiService.SelectedObject = cards[selected].button
			end
		elseif not visible and gui.Enabled then
			gui.Enabled = false
			GuiService.SelectedObject = nil
		end
		if not visible or not snap then
			return
		end

		for id, card in cards do
			card.tag.Visible = snap.picked == id
		end
		canVersus = snap.players >= 2
		versus.BackgroundTransparency = if canVersus then 0 else 0.6
		versus.TextTransparency = if canVersus then 0 else 0.4
		if snap.waiting then
			versus.Text = if snap.picked == selected then "LOCKED IN" else "SWITCH BOXER"
			status.Text = "Waiting for another player to lock in."
		else
			versus.Text = "FIGHT A PLAYER"
			if not canVersus then
				status.Text = "Player fights need a second player in the server."
			elseif snap.opponentReady then
				status.Text = "Another player is locked in and waiting for a fight."
			else
				status.Text = "One round. Drop them, or land more punches before the bell."
			end
		end
	end

	return screen
end

return SelectScreen

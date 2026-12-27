--!strict

-- Everything on screen while walking around the plaza: coins, queue status, fight offers,
-- the friendly match list and the shop.

local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boxers = require(Shared:WaitForChild("Boxers"))
local Config = require(Shared:WaitForChild("Config"))
local Gear = require(Shared:WaitForChild("Gear"))
local Types = require(Shared:WaitForChild("Types"))

local UI = require(script.Parent:WaitForChild("UI"))

local LobbyUI = {}

local player = Players.LocalPlayer

local ROBUX = utf8.char(0xE002)

local function button(props: { [string]: any }): TextButton
	local object = UI.new("TextButton", {
		BackgroundColor3 = UI.RED,
		TextColor3 = UI.CREAM,
		Font = UI.BOLD,
		TextSize = 17,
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

-- A pair of gloves or shoes, drawn from plain shapes like the ones worn in the ring.
local function gearPicture(card: Frame, item: Gear.Item)
	local view = UI.new("ViewportFrame", {
		Parent = card,
		Size = UDim2.new(1, 0, 0, 128),
		BackgroundColor3 = item.color:Lerp(UI.INK, 0.6),
		Ambient = Color3.fromRGB(170, 164, 170),
		LightColor = Color3.fromRGB(255, 244, 226),
		LightDirection = Vector3.new(0.6, -1, 1),
	}, { UI.corner(10) })
	local function shape(kind: Enum.PartType, size: Vector3, position: Vector3, color: Color3)
		local part = Instance.new("Part")
		part.Shape = kind
		part.Size = size
		part.Position = position
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.Parent = view
	end
	for _, side in { -1, 1 } do
		if item.slot == "gloves" then
			shape(Enum.PartType.Ball, Vector3.one * 1.3, Vector3.new(side * 0.8, 0.25, 0), item.color)
			shape(Enum.PartType.Ball, Vector3.one * 0.6, Vector3.new(side * 0.2, 0.2, -0.35), item.color)
			shape(Enum.PartType.Block, Vector3.new(0.9, 0.5, 0.9), Vector3.new(side * 0.8, -0.6, 0), UI.CREAM)
		else
			shape(Enum.PartType.Block, Vector3.new(0.8, 0.45, 1.5), Vector3.new(side * 0.65, -0.5, -0.2), item.color)
			shape(Enum.PartType.Block, Vector3.new(0.76, 1, 0.8), Vector3.new(side * 0.65, 0.2, 0.15), item.color)
			shape(Enum.PartType.Block, Vector3.new(0.86, 0.14, 1.56), Vector3.new(side * 0.65, -0.76, -0.2), UI.CREAM)
		end
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.lookAt(Vector3.new(2.2, 1.8, -5), Vector3.new(0, -0.1, 0))
	camera.Parent = view
	view.CurrentCamera = camera
end

-- A stand's window closes when the player is this many studs from where they opened it.
local WALK_AWAY = 10

local function playerRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

function LobbyUI.new(parent: Instance, act: (string, any) -> ())
	local gui = UI.new("ScreenGui", {
		Name = "LobbyUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 3,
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

	local coins = UI.label({
		Name = "Coins",
		Parent = stage,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 24),
		Size = UDim2.fromOffset(190, 42),
		BackgroundTransparency = 0.15,
		BackgroundColor3 = UI.PANEL,
		Font = UI.BOLD,
		TextSize = 20,
		TextColor3 = UI.GOLD,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	UI.corner(21).Parent = coins

	local banner = UI.label({
		Name = "QueueBanner",
		Parent = stage,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -40),
		Size = UDim2.fromOffset(520, 48),
		BackgroundTransparency = 0.1,
		BackgroundColor3 = UI.PANEL,
		Font = UI.BOLD,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
	})
	UI.corner(10).Parent = banner

	-- Fight offer
	local offerCard = UI.new("Frame", {
		Name = "Offer",
		Parent = stage,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(500, 220),
		BackgroundColor3 = UI.PANEL,
		Visible = false,
		ZIndex = 5,
	}, { UI.corner(12), UI.stroke(UI.GOLD, 2) })
	local offerTitle = UI.label({
		Parent = offerCard,
		Position = UDim2.fromOffset(20, 16),
		Size = UDim2.new(1, -40, 0, 46),
		Font = UI.HEAD,
		TextSize = 38,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 6,
	})
	local offerText = UI.label({
		Parent = offerCard,
		Position = UDim2.fromOffset(20, 66),
		Size = UDim2.new(1, -40, 0, 26),
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 6,
	})
	local offerTrack = UI.new("Frame", {
		Parent = offerCard,
		Position = UDim2.fromOffset(30, 106),
		Size = UDim2.new(1, -60, 0, 8),
		BackgroundColor3 = UI.INK,
		ZIndex = 6,
	}, { UI.corner(4) })
	local offerFill = UI.new("Frame", {
		Parent = offerTrack,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = UI.GOLD,
		ZIndex = 7,
	}, { UI.corner(4) })
	local acceptButton = button({
		Name = "Accept",
		Parent = offerCard,
		Position = UDim2.fromOffset(30, 138),
		Size = UDim2.fromOffset(212, 56),
		BackgroundColor3 = UI.GREEN,
		TextColor3 = UI.INK,
		Font = UI.HEAD,
		TextSize = 26,
		Text = "ACCEPT",
		ZIndex = 6,
	})
	local declineButton = button({
		Name = "Decline",
		Parent = offerCard,
		Position = UDim2.fromOffset(258, 138),
		Size = UDim2.fromOffset(212, 56),
		BackgroundColor3 = UI.LINE,
		Font = UI.HEAD,
		TextSize = 26,
		ZIndex = 6,
	})
	UI.trapFocus(offerCard)
	acceptButton.Activated:Connect(function()
		act("accept", nil)
	end)
	declineButton.Activated:Connect(function()
		act("decline", nil)
	end)

	-- Side panels share one frame style and close button.
	local openName: string? = nil
	-- Where the player stood when it opened.
	local openedAt = Vector3.zero
	-- The shop item that was clicked once and needs a second click.
	local confirming: string? = nil
	local state: Types.LobbySnap = { queued = false, queueCount = 0, offer = nil }
	local inMatch = false
	-- Another menu is open on top.
	local covered = false
	local panels: { [string]: Frame } = {}
	-- Chat and the player list draw over our screens and take their clicks, so they only show in the open lobby.
	local function updateCoreGui()
		local show = not inMatch and openName == nil and state.offer == nil and not covered
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, show)
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, show)
	end

	local closePanel: () -> ()
	local function panel(name: string, title: string, size: Vector2): Frame
		local frame = UI.new("Frame", {
			Name = name,
			Parent = stage,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.fromOffset(size.X, size.Y),
			BackgroundColor3 = UI.PANEL,
			Visible = false,
			Active = true,
		}, { UI.corner(12), UI.stroke(UI.LINE, 1) })
		UI.trapFocus(frame)
		UI.label({
			Parent = frame,
			Position = UDim2.fromOffset(26, 16),
			Size = UDim2.new(1, -120, 0, 44),
			Font = UI.HEAD,
			TextSize = 36,
			Text = title,
		})
		button({
			Name = "Close",
			Parent = frame,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -20, 0, 18),
			Size = UDim2.fromOffset(84, 40),
			BackgroundColor3 = UI.LINE,
			Text = "Close",
		}).Activated:Connect(function()
			closePanel()
		end)
		panels[name] = frame
		return frame
	end
	closePanel = function()
		openName = nil
		confirming = nil
		for _, frame in panels do
			frame.Visible = false
		end
		GuiService.SelectedObject = nil
		updateCoreGui()
	end

	-- Friendly match
	local friendly = panel("friendly", "FRIENDLY MATCH", Vector2.new(600, 480))
	local list = UI.new("ScrollingFrame", {
		Name = "List",
		Parent = friendly,
		Position = UDim2.fromOffset(26, 74),
		Size = UDim2.new(1, -52, 1, -160),
		BackgroundTransparency = 1,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
	}, {
		UI.new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local inviteOutside = button({
		Name = "InviteToGame",
		Parent = friendly,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -20),
		Size = UDim2.new(1, -52, 0, 50),
		BackgroundColor3 = Color3.fromRGB(52, 98, 180),
		Text = "Invite friends to this game",
	})
	inviteOutside.Activated:Connect(function()
		local ok, allowed = pcall(function()
			return SocialService:CanSendGameInviteAsync(player)
		end)
		if ok and allowed then
			pcall(function()
				SocialService:PromptGameInvite(player)
			end)
		else
			inviteOutside.Text = "Invites aren't available here"
			task.delay(3, function()
				inviteOutside.Text = "Invite friends to this game"
			end)
		end
	end)

	local friends: { [number]: boolean } = {}
	local listToken = 0
	local function fillFriendly()
		listToken = listToken + 1
		local token = listToken
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local others = 0
		for _, other in Players:GetPlayers() do
			if other == player then
				continue
			end
			others = others + 1
			local row = UI.new("Frame", {
				Name = other.Name,
				Parent = list,
				Size = UDim2.new(1, -10, 0, 58),
				BackgroundColor3 = UI.INK,
				LayoutOrder = if friends[other.UserId] then 0 else 1,
			}, { UI.corner(8) })
			local status = other:GetAttribute("Status")
			local detail = if status == "fighting" then "In a match" elseif status == "deciding" then "Deciding on a fight" else "In the lobby"
			if friends[other.UserId] then
				detail = "Friend. " .. detail
			end
			UI.label({
				Parent = row,
				Position = UDim2.fromOffset(16, 8),
				Size = UDim2.new(1, -170, 0, 22),
				Font = UI.BOLD,
				TextSize = 18,
				Text = other.DisplayName,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			UI.label({
				Parent = row,
				Position = UDim2.fromOffset(16, 31),
				Size = UDim2.new(1, -170, 0, 18),
				TextSize = 14,
				TextColor3 = UI.MUTED,
				Text = detail,
			})
			local canInvite = status == "free"
			local ask = button({
				Name = "Challenge",
				Parent = row,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -10, 0.5, 0),
				Size = UDim2.fromOffset(130, 40),
				Text = if canInvite then "Challenge" else "Busy",
				BackgroundColor3 = if canInvite then UI.RED else UI.LINE,
			})
			ask.Activated:Connect(function()
				if other:GetAttribute("Status") == "free" then
					closePanel()
					act("invite", other.UserId)
				end
			end)
			if friends[other.UserId] == nil then
				task.spawn(function()
					local ok, isFriend = pcall(function()
						return player:IsFriendsWithAsync(other.UserId)
					end)
					friends[other.UserId] = ok and isFriend
					if ok and isFriend and token == listToken and openName == "friendly" then
						fillFriendly()
					end
				end)
			end
		end
		if others == 0 then
			UI.label({
				Parent = list,
				Size = UDim2.new(1, -10, 0, 60),
				Text = "Nobody else is in this server yet. Invite a friend to play.",
				TextWrapped = true,
				TextSize = 17,
				TextColor3 = UI.MUTED,
			})
		end
		-- The list was rebuilt, so the row a gamepad had selected may be gone.
		local current = GuiService.SelectedObject
		if friendly.Visible and (not current or not current:IsDescendantOf(friendly)) then
			UI.focus(inviteOutside)
		end
	end

	-- Shop
	local shop = panel("shop", "SHOP", Vector2.new(1010, 612))
	UI.label({
		Parent = shop,
		Position = UDim2.fromOffset(510, 26),
		Size = UDim2.fromOffset(390, 28),
		TextSize = 14,
		TextColor3 = UI.MUTED,
		Text = "Try anything free in the training gym before you buy.",
	})
	local pages: { [string]: Frame } = {}
	local tabs: { [string]: TextButton } = {}
	local fillShop: () -> ()
	local function showPage(name: string)
		for id, page in pages do
			page.Visible = id == name
			tabs[id].BackgroundColor3 = if id == name then UI.RED else UI.LINE
		end
	end
	for index, name in { "Boxers", "Gear", "Badges" } do
		pages[name] = UI.new("Frame", {
			Name = name,
			Parent = shop,
			Position = UDim2.fromOffset(0, 78),
			Size = UDim2.new(1, 0, 0, 414),
			BackgroundTransparency = 1,
		})
		tabs[name] = button({
			Name = name .. "Tab",
			Parent = shop,
			Position = UDim2.fromOffset(130 + (index - 1) * 122, 20),
			Size = UDim2.fromOffset(112, 38),
			Text = name,
		})
		tabs[name].Activated:Connect(function()
			-- Leaving the page takes the first click back.
			confirming = nil
			showPage(name)
			fillShop()
		end)
	end
	showPage("Boxers")
	local forSale: { Boxers.Boxer } = {}
	for _, boxer in Boxers.list() do
		if boxer.price > 0 then
			table.insert(forSale, boxer)
		end
	end
	local buyButtons: { [string]: TextButton } = {}
	local prices: { [string]: number } = {}
	fillShop = function()
		local balance = player:GetAttribute("Coins") or 0
		for id, buy in buyButtons do
			local price = prices[id]
			if player:GetAttribute("Owns_" .. id) then
				buy.Text = "OWNED"
				buy.BackgroundColor3 = UI.LINE
			elseif confirming == id then
				buy.Text = "CONFIRM " .. price .. " COINS"
				buy.BackgroundColor3 = UI.GREEN
			elseif balance >= price then
				buy.Text = "BUY FOR " .. price
				buy.BackgroundColor3 = UI.RED
			else
				buy.Text = (price - balance) .. " MORE COINS"
				buy.BackgroundColor3 = UI.LINE
			end
		end
	end
	local function buyButton(card: Frame, id: string, price: number, margin: number, textSize: number)
		local buy = button({
			Name = "Buy",
			Parent = card,
			Position = UDim2.new(0, margin, 1, -66),
			Size = UDim2.new(1, -margin * 2, 0, 48),
			Font = UI.HEAD,
			TextSize = textSize,
		})
		prices[id] = price
		buyButtons[id] = buy
		buy.Activated:Connect(function()
			if player:GetAttribute("Owns_" .. id) or (player:GetAttribute("Coins") or 0) < price then
				return
			end
			-- Two clicks, so a stray one never spends coins.
			if confirming == id then
				confirming = nil
				act("buy", id)
			else
				confirming = id
			end
			fillShop()
		end)
	end
	-- Side by side across the panel, however many there are.
	local cardWidth = (958 - 14 * (#forSale - 1)) / #forSale
	for index, boxer in forSale do
		local accent = boxer.color:Lerp(Color3.new(1, 1, 1), 0.28)
		local card = UI.new("Frame", {
			Name = boxer.id,
			Parent = pages.Boxers,
			Position = UDim2.fromOffset(26 + (index - 1) * (cardWidth + 14), 0),
			Size = UDim2.fromOffset(cardWidth, 414),
			BackgroundColor3 = UI.INK,
		}, { UI.corner(10) })
		UI.new("Frame", {
			Parent = card,
			Size = UDim2.new(1, 0, 0, 10),
			BackgroundColor3 = accent,
		}, { UI.corner(5) })
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(18, 22),
			Size = UDim2.new(1, -36, 0, 40),
			Font = UI.HEAD,
			TextSize = 34,
			Text = string.upper(boxer.name),
		})
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(18, 62),
			Size = UDim2.new(1, -36, 0, 20),
			TextSize = 15,
			TextColor3 = accent,
			Text = boxer.style,
		})
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(18, 92),
			Size = UDim2.new(1, -36, 0, 88),
			TextSize = 15,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Text = boxer.blurb,
		})
		UI.statBars(card, 188, 22, boxer, accent)
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(18, 306),
			Size = UDim2.new(1, -36, 0, 34),
			TextSize = 14,
			TextColor3 = UI.MUTED,
			Text = "Best combo: " .. (Boxers.combos(boxer)[1] or "counter hits only"),
		})
		buyButton(card, boxer.id, boxer.price, 18, 22)
	end
	for index, item in Gear.list() do
		local card = UI.new("Frame", {
			Name = item.id,
			Parent = pages.Gear,
			Position = UDim2.fromOffset(26 + (index - 1) * 194, 0),
			Size = UDim2.fromOffset(182, 414),
			BackgroundColor3 = UI.INK,
		}, { UI.corner(10) })
		gearPicture(card, item)
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(14, 138),
			Size = UDim2.new(1, -28, 0, 16),
			Font = UI.BOLD,
			TextSize = 12,
			TextColor3 = UI.MUTED,
			Text = string.upper(item.slot),
		})
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(14, 154),
			Size = UDim2.new(1, -28, 0, 34),
			Font = UI.HEAD,
			TextSize = 26,
			Text = string.upper(item.name),
		})
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(14, 194),
			Size = UDim2.new(1, -28, 0, 38),
			Font = UI.BOLD,
			TextSize = 15,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextColor3 = UI.GOLD,
			Text = item.effect,
		})
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(14, 240),
			Size = UDim2.new(1, -28, 0, 100),
			TextSize = 14,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Text = item.blurb,
		})
		buyButton(card, item.id, item.price, 12, 18)
	end

	-- Placeholders. Badges will be signature improvements any boxer can wear, sold here for coins
	-- and picked on the boxer select screen.
	for index, color in {
		Color3.fromRGB(150, 104, 36),
		Color3.fromRGB(36, 110, 130),
		Color3.fromRGB(112, 62, 150),
		Color3.fromRGB(148, 42, 84),
	} do
		local accent = color:Lerp(Color3.new(1, 1, 1), 0.28)
		local card = UI.new("Frame", {
			Name = "Badge" .. index,
			Parent = pages.Badges,
			Position = UDim2.fromOffset(26 + (index - 1) * 242, 0),
			Size = UDim2.fromOffset(232, 414),
			BackgroundColor3 = UI.INK,
		}, { UI.corner(10) })
		local medal = UI.new("Frame", {
			Name = "Medal",
			Parent = card,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 40),
			Size = UDim2.fromOffset(136, 136),
			BackgroundColor3 = color:Lerp(UI.INK, 0.35),
		}, { UI.corner(68), UI.stroke(accent, 5) })
		UI.label({
			Parent = medal,
			Size = UDim2.fromScale(1, 1),
			Font = UI.HEAD,
			TextSize = 80,
			TextColor3 = accent,
			TextTransparency = 0.35,
			TextXAlignment = Enum.TextXAlignment.Center,
			Text = "?",
		})
		local ribbon = UI.label({
			Name = "ComingSoon",
			Parent = card,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, 166),
			Size = UDim2.fromOffset(176, 36),
			Rotation = -6,
			BackgroundTransparency = 0,
			BackgroundColor3 = UI.GOLD,
			Font = UI.HEAD,
			TextSize = 22,
			TextColor3 = UI.INK,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 2,
			Text = "COMING SOON",
		})
		UI.corner(6).Parent = ribbon
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(12, 214),
			Size = UDim2.new(1, -24, 0, 36),
			Font = UI.HEAD,
			TextSize = 28,
			TextXAlignment = Enum.TextXAlignment.Center,
			Text = "MYSTERY BADGE",
		})
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(20, 256),
			Size = UDim2.new(1, -40, 0, 60),
			TextSize = 15,
			TextWrapped = true,
			TextColor3 = UI.MUTED,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Top,
			Text = "A signature improvement that any boxer can wear.",
		})
		local locked = UI.label({
			Parent = card,
			Position = UDim2.new(0, 14, 1, -66),
			Size = UDim2.new(1, -28, 0, 48),
			BackgroundTransparency = 0,
			BackgroundColor3 = UI.PANEL,
			Font = UI.HEAD,
			TextSize = 18,
			TextColor3 = UI.MUTED,
			TextXAlignment = Enum.TextXAlignment.Center,
			Text = "NOT ON SALE YET",
		})
		UI.corner(8).Parent = locked
	end

	-- Coin packs, sold for Robux
	local priceLoaders: { () -> () } = {}
	for index, pack in Config.COIN_PACKS do
		local card = UI.new("Frame", {
			Name = "Coins" .. pack.coins,
			Parent = shop,
			Position = UDim2.fromOffset(26 + (index - 1) * 324, 506),
			Size = UDim2.fromOffset(310, 92),
			BackgroundColor3 = UI.INK,
		}, { UI.corner(10) })
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(18, 16),
			Size = UDim2.fromOffset(150, 34),
			Font = UI.HEAD,
			TextSize = 28,
			TextColor3 = UI.GOLD,
			Text = pack.coins .. " COINS",
		})
		UI.label({
			Parent = card,
			Position = UDim2.fromOffset(18, 50),
			Size = UDim2.fromOffset(150, 34),
			TextSize = 13,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextColor3 = UI.MUTED,
			Text = pack.note,
		})
		local buy = button({
			Name = "BuyCoins",
			Parent = card,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -14, 0.5, 0),
			Size = UDim2.fromOffset(116, 48),
			BackgroundColor3 = UI.LINE,
			TextSize = 14,
			Text = "COMING SOON",
		})
		local onSale = false
		local loading = false
		table.insert(priceLoaders, function()
			if pack.productId == 0 or onSale or loading then
				return
			end
			loading = true
			buy.Text = "..."
			-- Asked for on the client, because Roblox can show each player a different price.
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfoAsync(pack.productId, Enum.InfoType.Product)
			end)
			loading = false
			onSale = ok and info.IsForSale and info.PriceInRobux ~= nil
			if onSale then
				buy.Text = ROBUX .. " " .. info.PriceInRobux
				buy.TextSize = 20
				buy.BackgroundColor3 = UI.GREEN
				buy.TextColor3 = UI.INK
			else
				buy.Text = "UNAVAILABLE"
			end
		end)
		buy.Activated:Connect(function()
			if onSale then
				MarketplaceService:PromptProductPurchase(player, pack.productId)
			end
		end)
	end

	-- Notices show over every screen, matches included.
	local noticeGui = UI.new("ScreenGui", {
		Name = "Notices",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 20,
		Parent = parent,
	})
	local noticeStage = UI.new("Frame", {
		Parent = noticeGui,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(1280, 720),
		BackgroundTransparency = 1,
	})
	UI.autoScale(noticeGui, noticeStage)
	local notice = UI.label({
		Parent = noticeStage,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 78),
		Size = UDim2.fromOffset(620, 44),
		BackgroundTransparency = 0.05,
		BackgroundColor3 = UI.INK,
		Font = UI.BOLD,
		TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
	})
	UI.corner(10).Parent = notice

	local noticeToken = 0
	local lastOffer = false
	local offerSpan = 1
	local lastAccepted = false
	local screen = {}

	local backContext = UI.backButton("LobbyBackContext", function()
		if state.offer then
			act("decline", nil)
		else
			closePanel()
		end
	end)
	local function updateBack()
		backContext.Enabled = not inMatch and (openName ~= nil or state.offer ~= nil)
	end
	-- In the plaza it is held at the middle of the screen, like the coin counter, so it stays below that on
	-- every screen shape. With a big window open it goes under the window instead.
	local function placeNotice()
		local anchor = if inMatch then 0 else 0.5
		noticeStage.AnchorPoint = Vector2.new(0.5, anchor)
		noticeStage.Position = UDim2.fromScale(0.5, anchor)
		notice.Position = UDim2.new(0.5, 0, 0, if openName == "shop" or covered then 676 else 78)
	end
	local hidePanels = closePanel
	closePanel = function()
		hidePanels()
		updateBack()
		placeNotice()
	end

	local function focusMenu()
		if inMatch then
			return
		elseif state.offer then
			UI.focus(if state.offer.accepted then declineButton else acceptButton)
		elseif openName == "friendly" then
			UI.focus(inviteOutside)
		elseif openName == "shop" then
			UI.focus(tabs.Boxers)
		end
	end
	-- Picking up a controller while a menu is already open.
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(focusMenu)

	local function redraw()
		gui.Enabled = not inMatch
		placeNotice()
		updateBack()
		updateCoreGui()
		if inMatch then
			return
		end
		coins.Text = (player:GetAttribute("Coins") or 0) .. " COINS"
		local offer = state.offer
		offerCard.Visible = offer ~= nil
		if offer then
			if not lastOffer then
				closePanel()
				offerSpan = math.max(1, offer.expires - workspace:GetServerTimeNow())
			end
			offerTitle.Text = if offer.kind == "queue" then "FIGHT FOUND" else "FRIENDLY MATCH"
			if offer.accepted then
				offerText.Text = "Waiting for " .. offer.otherName .. " to accept"
			elseif offer.kind == "queue" then
				offerText.Text = "You're matched with "
					.. offer.otherName
					.. (if offer.otherAccepted then ", who has accepted" else "")
			else
				offerText.Text = offer.otherName .. " wants to fight you"
			end
			acceptButton.Visible = not offer.accepted
			declineButton.Text = if offer.accepted then "CANCEL" else "DECLINE"
			declineButton.Position = if offer.accepted then UDim2.fromOffset(144, 138) else UDim2.fromOffset(258, 138)
			-- Accepting hides the button that was selected, so move on to Cancel.
			if not lastOffer or offer.accepted ~= lastAccepted then
				focusMenu()
			end
			lastAccepted = offer.accepted
		elseif lastOffer then
			GuiService.SelectedObject = nil
		end
		lastOffer = offer ~= nil

		banner.Visible = state.queued and offer == nil
		banner.Text = if state.queueCount > 1
			then "In the queue with " .. (state.queueCount - 1) .. " more. Finding your fight."
			else "In the queue. Waiting for another boxer to step in."
		if openName == "shop" then
			fillShop()
		end
	end

	function screen.setState(given: Types.LobbySnap)
		state = given
		redraw()
	end

	function screen.setInMatch(value: boolean)
		if value ~= inMatch then
			inMatch = value
			closePanel()
			redraw()
		end
	end

	function screen.open(name: string)
		if inMatch or not panels[name] then
			return
		end
		closePanel()
		openName = name
		local root = playerRoot()
		if root then
			openedAt = root.Position
		end
		if name == "friendly" then
			fillFriendly()
		else
			showPage("Boxers")
			fillShop()
			for _, loadPrice in priceLoaders do
				task.spawn(loadPrice)
			end
		end
		panels[name].Visible = true
		placeNotice()
		updateBack()
		updateCoreGui()
		focusMenu()
	end

	function screen.cover(value: boolean)
		if value then
			closePanel()
		end
		covered = value
		placeNotice()
		updateCoreGui()
	end

	function screen.notice(message: string)
		noticeToken = noticeToken + 1
		local token = noticeToken
		notice.Text = message
		placeNotice()
		notice.Visible = true
		task.delay(4, function()
			if token == noticeToken then
				notice.Visible = false
			end
		end)
	end

	function screen.step()
		local offer = state.offer
		if offer and not inMatch then
			local left = offer.expires - workspace:GetServerTimeNow()
			offerFill.Size = UDim2.fromScale(math.clamp(left / offerSpan, 0, 1), 1)
		end
		local root = if openName then playerRoot() else nil
		if root and (root.Position - openedAt).Magnitude > WALK_AWAY then
			closePanel()
		end
	end

	player.AttributeChanged:Connect(redraw)
	local function playersChanged()
		if openName == "friendly" then
			fillFriendly()
		end
	end
	local function watch(other: Player)
		if other ~= player then
			other:GetAttributeChangedSignal("Status"):Connect(playersChanged)
		end
	end
	for _, other in Players:GetPlayers() do
		watch(other)
	end
	Players.PlayerAdded:Connect(function(other)
		watch(other)
		playersChanged()
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(playersChanged)
	end)
	redraw()

	return screen
end

return LobbyUI

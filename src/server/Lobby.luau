--!strict

-- The plaza players spawn in. Five stations stand around the center, each with a kiosk to
-- interact with, except the queue, which is a ring you stand in.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Boxers = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Boxers"))

export type Built = {
	prompts: { [string]: ProximityPrompt },
	queueCenter: Vector3,
	queueRadius: number,
	setQueueText: (string) -> (),
}

local Lobby = {}

local PLAZA_HALF = 96
local QUEUE_RADIUS = 13

local STONE = Color3.fromRGB(122, 116, 112)
local STONE_DARK = Color3.fromRGB(88, 84, 86)
local INK = Color3.fromRGB(20, 19, 24)
local STEEL = Color3.fromRGB(70, 70, 78)
local WOOD = Color3.fromRGB(112, 78, 54)
local WHITE = Color3.fromRGB(240, 236, 228)
local RED = Color3.fromRGB(196, 44, 50)
local BLUE = Color3.fromRGB(44, 92, 176)
local GREEN = Color3.fromRGB(58, 146, 92)
local GOLD = Color3.fromRGB(232, 158, 52)
local PURPLE = Color3.fromRGB(122, 74, 168)

local function block(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): Part
	local piece = Instance.new("Part")
	piece.Name = name
	piece.Anchored = true
	piece.Size = size
	piece.CFrame = cframe
	piece.Color = color
	piece.Material = material
	piece.TopSurface = Enum.SurfaceType.Smooth
	piece.BottomSurface = Enum.SurfaceType.Smooth
	piece.Parent = parent
	return piece
end

-- A flat disc. Cylinders lie along X, so they need turning upright.
local function disc(parent: Instance, name: string, radius: number, height: number, cframe: CFrame, color: Color3, material: Enum.Material): Part
	local piece = block(parent, name, Vector3.new(height, radius * 2, radius * 2), cframe * CFrame.Angles(0, 0, math.rad(90)), color, material)
	piece.Shape = Enum.PartType.Cylinder
	return piece
end

local function text(part: BasePart, face: Enum.NormalId, content: string, color: Color3): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 14
	gui.LightInfluence = 0
	gui.Brightness = 1.3
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.Oswald
	label.Text = content
	label.TextColor3 = color
	label.TextScaled = true
	label.Parent = gui
	return label
end

local function kiosk(parent: Instance, frame: CFrame, color: Color3, action: string, object: string): ProximityPrompt
	block(parent, "KioskPost", Vector3.new(1.2, 3.4, 1.2), frame * CFrame.new(0, 1.7, 0), STEEL, Enum.Material.Metal)
	local head = block(parent, "Kiosk", Vector3.new(3.4, 2, 0.5), frame * CFrame.new(0, 4, 0) * CFrame.Angles(math.rad(18), 0, 0), color, Enum.Material.SmoothPlastic)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = head
	return prompt
end

-- Station frames look toward the plaza center, so local -Z is the side players arrive from.
local function booth(parent: Instance, frame: CFrame, title: string, color: Color3)
	disc(parent, "Pad", 15, 0.4, frame * CFrame.new(0, 0.2, 0), STONE_DARK, Enum.Material.Slate)
	disc(parent, "PadTrim", 15.5, 0.3, frame * CFrame.new(0, 0.15, 0), color, Enum.Material.Neon)
	block(parent, "Back", Vector3.new(28, 15, 1.4), frame * CFrame.new(0, 7.5, 13), INK, Enum.Material.Brick)
	for _, x in { -13.4, 13.4 } do
		block(parent, "Pillar", Vector3.new(1.8, 16, 1.8), frame * CFrame.new(x, 8, 12.4), color, Enum.Material.SmoothPlastic)
	end
	local roof = block(parent, "Awning", Vector3.new(28, 0.5, 8), frame * CFrame.new(0, 14.4, 9) * CFrame.Angles(math.rad(-10), 0, 0), color, Enum.Material.Fabric)
	roof.CanCollide = false
	local sign = block(parent, "Sign", Vector3.new(26, 5, 0.8), frame * CFrame.new(0, 18.6, 11), INK, Enum.Material.SmoothPlastic)
	text(sign, Enum.NormalId.Front, title, WHITE)
	local glow = Instance.new("PointLight")
	glow.Color = color:Lerp(WHITE, 0.5)
	glow.Range = 26
	glow.Brightness = 0.8
	glow.Parent = roof
end

local function gloves(parent: Instance, frame: CFrame, color: Color3)
	for _, x in { -0.8, 0.8 } do
		local glove = block(parent, "Glove", Vector3.one * 1.7, frame * CFrame.new(x, 0.8, 0), color, Enum.Material.SmoothPlastic)
		glove.Shape = Enum.PartType.Ball
		block(parent, "Cuff", Vector3.new(1, 0.7, 1), frame * CFrame.new(x, 0, 0), WHITE, Enum.Material.Fabric)
	end
end

local function buildQueue(parent: Instance, frame: CFrame): TextLabel
	disc(parent, "QueueTrim", QUEUE_RADIUS + 1.4, 0.5, frame * CFrame.new(0, 0.25, 0), RED, Enum.Material.Neon)
	disc(parent, "QueueFloor", QUEUE_RADIUS + 0.6, 0.7, frame * CFrame.new(0, 0.35, 0), Color3.fromRGB(214, 186, 140), Enum.Material.Fabric)
	-- Ropes around the back three sides. The front stays open.
	local half = QUEUE_RADIUS + 2.5
	for _, corner in { { -half, half }, { half, half }, { -half, -half }, { half, -half } } do
		local post = block(parent, "Post", Vector3.new(7, 1.2, 1.2), frame * CFrame.new(corner[1], 3.5, corner[2]) * CFrame.Angles(0, 0, math.rad(90)), WHITE, Enum.Material.Metal)
		post.Shape = Enum.PartType.Cylinder
	end
	for index, height in { 2.6, 4.2, 5.8 } do
		local color = if index == 2 then RED else WHITE
		block(parent, "Rope", Vector3.new(half * 2, 0.3, 0.3), frame * CFrame.new(0, height, half), color, Enum.Material.Fabric)
		for _, x in { -half, half } do
			block(parent, "Rope", Vector3.new(0.3, 0.3, half * 2), frame * CFrame.new(x, height, 0), color, Enum.Material.Fabric)
		end
	end
	for _, x in { -13, 13 } do
		block(parent, "SignLeg", Vector3.new(1.4, 20, 1.4), frame * CFrame.new(x, 10, half + 2), STEEL, Enum.Material.Metal)
	end
	local sign = block(parent, "Sign", Vector3.new(30, 6, 0.8), frame * CFrame.new(0, 19, half + 1), INK, Enum.Material.SmoothPlastic)
	text(sign, Enum.NormalId.Front, "FIGHT QUEUE", WHITE)
	local board = block(parent, "Status", Vector3.new(30, 3.4, 0.8), frame * CFrame.new(0, 13.6, half + 1), INK, Enum.Material.SmoothPlastic)
	return text(board, Enum.NormalId.Front, "Step in to find a fight", GOLD)
end

local function buildPlaza(parent: Instance)
	local base = workspace:FindFirstChild("Baseplate")
	if base and base:IsA("BasePart") then
		base.Color = Color3.fromRGB(86, 116, 74)
		base.Material = Enum.Material.Grass
	end
	disc(parent, "Plaza", 82, 0.2, CFrame.new(0, 0.1, 0), STONE, Enum.Material.Pavement)
	disc(parent, "Inner", 22, 0.3, CFrame.new(0, 0.15, 10), STONE_DARK, Enum.Material.Slate)

	-- Landmark: a pair of giant gloves, behind the spawn so it never hides the queue.
	local center = CFrame.new(0, 0, 40)
	disc(parent, "Plinth", 7, 3, center * CFrame.new(0, 1.5, 0), STONE_DARK, Enum.Material.Marble)
	disc(parent, "PlinthTrim", 7.3, 0.4, center * CFrame.new(0, 3, 0), GOLD, Enum.Material.Metal)
	for _, side in { -1, 1 } do
		local color = if side < 0 then RED else BLUE
		local tilt = center * CFrame.new(side * 2.6, 6.4, 0) * CFrame.Angles(0, 0, math.rad(side * -16))
		local fist = block(parent, "BigGlove", Vector3.new(5, 5.4, 5), tilt * CFrame.new(0, 2.4, 0), color, Enum.Material.SmoothPlastic)
		local round = Instance.new("SpecialMesh")
		round.MeshType = Enum.MeshType.Sphere
		round.Parent = fist
		local thumb = block(parent, "BigThumb", Vector3.new(2, 3.2, 2), tilt * CFrame.new(-side * 2, 1.8, -1.2), color, Enum.Material.SmoothPlastic)
		round:Clone().Parent = thumb
		disc(parent, "BigCuff", 1.9, 3, tilt * CFrame.new(0, -1.4, 0), WHITE, Enum.Material.SmoothPlastic)
	end

	-- Trees and lamps around the edge, between the stations.
	for index = 0, 11 do
		local angle = index / 12 * math.pi * 2 + math.pi / 12
		local at = CFrame.new(math.sin(angle) * 86, 0, math.cos(angle) * 86)
		block(parent, "Trunk", Vector3.new(2, 9, 2), at * CFrame.new(0, 4.5, 0), WOOD, Enum.Material.Wood)
		for _, leaf in { { 0, 12, 0, 11 }, { 3, 10, 2, 8 }, { -3, 11, -2, 8 } } do
			local crown = block(parent, "Leaves", Vector3.one * leaf[4], at * CFrame.new(leaf[1], leaf[2], leaf[3]), Color3.fromRGB(74, 118, 62), Enum.Material.Grass)
			crown.Shape = Enum.PartType.Ball
			crown.CanCollide = false
		end
	end
	-- In the gaps between stations, so no lamp covers a sign.
	for _, degrees in { -102, -34, 34, 102 } do
		local angle = math.rad(degrees)
		local at = CFrame.new(math.sin(angle) * 46, 0, -math.cos(angle) * 46)
		block(parent, "LampPost", Vector3.new(0.7, 12, 0.7), at * CFrame.new(0, 6, 0), INK, Enum.Material.Metal)
		local bulb = block(parent, "LampBulb", Vector3.one * 1.8, at * CFrame.new(0, 12.4, 0), Color3.fromRGB(255, 226, 170), Enum.Material.Neon)
		bulb.Shape = Enum.PartType.Ball
		local glow = Instance.new("PointLight")
		glow.Range = 30
		glow.Brightness = 0.9
		glow.Color = Color3.fromRGB(255, 214, 160)
		glow.Parent = bulb
	end

	-- A hedge hides the rings, which sit far beyond the plaza. Invisible walls above it keep
	-- anyone from climbing out.
	for side = 0, 3 do
		block(
			parent,
			"Hedge",
			Vector3.new(PLAZA_HALF * 2 + 6, 16, 6),
			CFrame.Angles(0, side * math.pi / 2, 0) * CFrame.new(0, 8, -PLAZA_HALF - 3),
			Color3.fromRGB(58, 96, 52),
			Enum.Material.Grass
		)
		local wall = block(
			parent,
			"Boundary",
			Vector3.new(PLAZA_HALF * 2, 60, 2),
			CFrame.Angles(0, side * math.pi / 2, 0) * CFrame.new(0, 30, -PLAZA_HALF),
			WHITE,
			Enum.Material.SmoothPlastic
		)
		wall.Transparency = 1
		wall.CanQuery = false
		wall.CastShadow = false
	end
end

local function light()
	-- Afternoon. Clients switch to indoor lighting while they are in a ring.
	Lighting.ClockTime = 14.6
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(112, 104, 110)
	Lighting.OutdoorAmbient = Color3.fromRGB(134, 126, 134)
	Lighting.EnvironmentDiffuseScale = 0.4
	Lighting.EnvironmentSpecularScale = 0.3
end

function Lobby.build(): Built
	light()
	local lobby = Instance.new("Model")
	lobby.Name = "Lobby"
	buildPlaza(lobby)

	local function station(degrees: number, distance: number): CFrame
		local angle = math.rad(degrees)
		local at = Vector3.new(math.sin(angle) * distance, 0, -math.cos(angle) * distance)
		return CFrame.lookAt(at, Vector3.zero)
	end

	local queue = station(0, 58)
	local queueLabel = buildQueue(lobby, queue)

	local friendly = station(-68, 58)
	booth(lobby, friendly, "FRIENDLY MATCH", BLUE)
	for _, x in { -7, 7 } do
		disc(lobby, "Podium", 2.6, 1.6, friendly * CFrame.new(x, 1, 5), WHITE, Enum.Material.Marble)
		gloves(lobby, friendly * CFrame.new(x, 2.6, 5), if x < 0 then BLUE else RED)
	end

	local cpu = station(68, 58)
	booth(lobby, cpu, "FIGHT THE CPU", PURPLE)
	block(lobby, "Monitor", Vector3.new(16, 8, 0.6), cpu * CFrame.new(0, 7.4, 12), INK, Enum.Material.SmoothPlastic)
	text(lobby:FindFirstChild("Monitor") :: BasePart, Enum.NormalId.Front, "EARN COINS", GOLD)

	local shop = station(-136, 58)
	booth(lobby, shop, "BOXER SHOP", GOLD)
	block(lobby, "Counter", Vector3.new(24, 3, 2.4), shop * CFrame.new(0, 1.7, 7), WOOD, Enum.Material.WoodPlanks)
	local forSale = {}
	for _, boxer in Boxers.list() do
		if boxer.price > 0 then
			table.insert(forSale, boxer)
		end
	end
	for index, boxer in forSale do
		local x = -(index - (#forSale + 1) / 2) * 8
		gloves(lobby, shop * CFrame.new(x, 3.6, 7), boxer.color:Lerp(WHITE, 0.15))
		local tag = block(lobby, "PriceTag", Vector3.new(6.4, 2.6, 0.3), shop * CFrame.new(x, 8, 12), INK, Enum.Material.SmoothPlastic)
		text(tag, Enum.NormalId.Front, boxer.name .. "\n" .. boxer.price, WHITE)
	end

	local training = station(136, 58)
	booth(lobby, training, "TRAINING", GREEN)
	for _, x in { -9, 9 } do
		block(lobby, "BagFrame", Vector3.new(0.6, 0.6, 7), training * CFrame.new(x, 11.4, 9), STEEL, Enum.Material.Metal)
		disc(lobby, "Bag", 1.4, 6, training * CFrame.new(x, 5.4, 6.4), RED, Enum.Material.Fabric)
		block(lobby, "Chain", Vector3.new(0.2, 3, 0.2), training * CFrame.new(x, 9.8, 6.4), STEEL, Enum.Material.Metal)
	end

	local spawnPad = Instance.new("SpawnLocation")
	spawnPad.Name = "LobbySpawn"
	spawnPad.Anchored = true
	spawnPad.Size = Vector3.new(18, 0.4, 10)
	-- Faces the queue, with the other stations in view on both sides.
	spawnPad.CFrame = CFrame.new(0, 0.2, 14)
	spawnPad.Color = STONE_DARK
	spawnPad.Material = Enum.Material.Slate
	spawnPad.Neutral = true
	spawnPad.Duration = 0
	spawnPad.Parent = lobby

	local prompts = {
		friendly = kiosk(lobby, friendly * CFrame.new(0, 0.4, -4), BLUE, "Pick a friend", "Friendly match"),
		cpu = kiosk(lobby, cpu * CFrame.new(0, 0.4, -4), PURPLE, "Fight", "CPU match"),
		shop = kiosk(lobby, shop * CFrame.new(0, 0.4, -4), GOLD, "Browse", "Boxer shop"),
		training = kiosk(lobby, training * CFrame.new(0, 0.4, -4), GREEN, "Train", "Training gym"),
	}

	lobby.Parent = workspace
	return {
		prompts = prompts,
		queueCenter = queue.Position,
		queueRadius = QUEUE_RADIUS,
		setQueueText = function(value: string)
			queueLabel.Text = value
		end,
	}
end

return Lobby

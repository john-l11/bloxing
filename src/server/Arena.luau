--!strict

-- The venue around the ring: hall, stands, crowd, light rig and walkout ramp.
-- Ring.luau owns everything the fighters touch. Nothing here affects gameplay.
-- The fight camera can sit 31 studs from center, so keep anything tall outside that.

local Arena = {}

local HALL_HALF = 76
local HALL_HEIGHT = 44
local STAND_START = 35
local STAND_LENGTH = 74
local ROWS = 6
local ROW_DEPTH = 4
local ROW_RISE = 2
local SEAT_SPACING = 3
local SEAT_FILL = 0.78

local DARK = Color3.fromRGB(26, 25, 31)
local STEEL = Color3.fromRGB(58, 58, 66)
local RED = Color3.fromRGB(196, 44, 50)
local GOLD = Color3.fromRGB(255, 164, 64)

local SHIRTS = {
	Color3.fromRGB(148, 42, 42),
	Color3.fromRGB(36, 78, 130),
	Color3.fromRGB(46, 92, 64),
	Color3.fromRGB(196, 188, 172),
	Color3.fromRGB(70, 66, 78),
	Color3.fromRGB(176, 126, 58),
}
local SKINS = {
	Color3.fromRGB(240, 200, 164),
	Color3.fromRGB(204, 152, 112),
	Color3.fromRGB(150, 102, 72),
	Color3.fromRGB(96, 64, 46),
}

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

local function decor(piece: BasePart)
	piece.CanCollide = false
	piece.CanTouch = false
	piece.CanQuery = false
	piece.CastShadow = false
end

local function sign(part: BasePart, face: Enum.NormalId, text: string, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 11
	gui.LightInfluence = 0
	gui.Brightness = 1.6
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.Oswald
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.Parent = gui
end

local function buildHall(folder: Instance)
	block(folder, "Floor", Vector3.new(HALL_HALF * 2 + 2, 2, HALL_HALF * 2 + 2), CFrame.new(0, -1, 0), Color3.fromRGB(44, 42, 48), Enum.Material.Concrete)

	for side = 0, 3 do
		local frame = CFrame.Angles(0, side * math.pi / 2, 0)
		block(
			folder,
			"HallWall",
			Vector3.new(HALL_HALF * 2 + 2, HALL_HEIGHT, 2),
			frame * CFrame.new(0, HALL_HEIGHT / 2, -HALL_HALF),
			DARK,
			Enum.Material.Brick
		)
		local trim = block(
			folder,
			"HallTrim",
			Vector3.new(HALL_HALF * 2, 0.5, 0.3),
			frame * CFrame.new(0, 24, -HALL_HALF + 1.2),
			RED,
			Enum.Material.Neon
		)
		decor(trim)
	end
	block(
		folder,
		"Ceiling",
		Vector3.new(HALL_HALF * 2 + 2, 1, HALL_HALF * 2 + 2),
		CFrame.new(0, HALL_HEIGHT, 0),
		DARK,
		Enum.Material.Metal
	)
end

local function buildStand(folder: Instance, angle: number, rng: Random)
	local stand = Instance.new("Model")
	stand.Name = "Stand"
	local frame = CFrame.Angles(0, angle, 0)

	block(
		stand,
		"Barrier",
		Vector3.new(STAND_LENGTH, 2.6, 0.5),
		frame * CFrame.new(0, 1.3, -(STAND_START - 2)),
		STEEL,
		Enum.Material.Metal
	)
	local strip = block(
		stand,
		"BarrierLight",
		Vector3.new(STAND_LENGTH, 0.2, 0.55),
		frame * CFrame.new(0, 2.7, -(STAND_START - 2)),
		GOLD,
		Enum.Material.Neon
	)
	decor(strip)

	for row = 1, ROWS do
		local top = row * ROW_RISE
		local z = -(STAND_START + (row - 0.5) * ROW_DEPTH)
		block(
			stand,
			"Row",
			Vector3.new(STAND_LENGTH, top, ROW_DEPTH),
			frame * CFrame.new(0, top / 2, z),
			if row % 2 == 0 then STEEL else Color3.fromRGB(48, 47, 55),
			Enum.Material.Concrete
		)

		local seats = math.floor(STAND_LENGTH / SEAT_SPACING) - 1
		for seat = 1, seats do
			if rng:NextNumber() > SEAT_FILL then
				continue
			end
			local x = (seat - (seats + 1) / 2) * SEAT_SPACING + rng:NextNumber(-0.4, 0.4)
			local height = rng:NextNumber(2, 2.7)
			local body = block(
				stand,
				"Fan",
				Vector3.new(1.7, height, 1.1),
				frame * CFrame.new(x, top + height / 2, z) * CFrame.Angles(0, rng:NextNumber(-0.25, 0.25), 0),
				SHIRTS[rng:NextInteger(1, #SHIRTS)],
				Enum.Material.Fabric
			)
			decor(body)
			local head = block(
				stand,
				"FanHead",
				Vector3.new(1.1, 1.1, 1.1),
				frame * CFrame.new(x, top + height + 0.55, z),
				SKINS[rng:NextInteger(1, #SKINS)],
				Enum.Material.SmoothPlastic
			)
			head.Shape = Enum.PartType.Ball
			decor(head)
		end
	end

	local banner = block(
		stand,
		"Banner",
		Vector3.new(44, 9, 0.4),
		frame * CFrame.new(0, 32, -HALL_HALF + 1.4),
		Color3.fromRGB(16, 15, 19),
		Enum.Material.SmoothPlastic
	)
	decor(banner)
	-- Local +Z points at the ring.
	sign(banner, Enum.NormalId.Back, "BLOXING", GOLD)

	stand.Parent = folder
end

local function buildRig(folder: Instance)
	local rig = Instance.new("Model")
	rig.Name = "LightRig"
	local height = 30
	local half = 17
	for side = 0, 3 do
		local frame = CFrame.Angles(0, side * math.pi / 2, 0)
		for _, lift in { 0, 1.6 } do
			decor(block(
				rig,
				"Truss",
				Vector3.new(half * 2 + 1, 0.4, 0.4),
				frame * CFrame.new(0, height + lift, -half),
				STEEL,
				Enum.Material.Metal
			))
		end
		decor(block(
			rig,
			"Hanger",
			Vector3.new(0.3, HALL_HEIGHT - height, 0.3),
			frame * CFrame.new(half, (HALL_HEIGHT + height) / 2, -half),
			STEEL,
			Enum.Material.Metal
		))
		for _, x in { -9, 9 } do
			local at = (frame * CFrame.new(x, height - 0.9, -half)).Position
			local can = block(
				rig,
				"Lamp",
				Vector3.new(1.6, 1.6, 1.2),
				CFrame.lookAt(at, Vector3.new(at.X * 0.3, 1.5, at.Z * 0.3)),
				Color3.fromRGB(255, 240, 214),
				Enum.Material.Neon
			)
			decor(can)
			local spot = Instance.new("SpotLight")
			spot.Face = Enum.NormalId.Front
			spot.Angle = 60
			spot.Range = 50
			spot.Brightness = 0.35
			spot.Color = Color3.fromRGB(255, 238, 214)
			spot.Shadows = false
			spot.Parent = can
		end
	end
	rig.Parent = folder
end

local function buildWalkout(folder: Instance)
	local walkout = Instance.new("Model")
	walkout.Name = "Walkout"
	-- Meets the lobby platform at z = 37.
	block(walkout, "Ramp", Vector3.new(14, 1, 37), CFrame.new(0, 0.5, 55.5), Color3.fromRGB(60, 22, 26), Enum.Material.Fabric)
	for _, x in { -7.2, 7.2 } do
		decor(block(walkout, "RampLight", Vector3.new(0.3, 0.3, 37), CFrame.new(x, 1.1, 55.5), GOLD, Enum.Material.Neon))
		block(walkout, "ArchPost", Vector3.new(2, 16, 2), CFrame.new(x * 1.25, 8, 73), STEEL, Enum.Material.Metal)
	end
	block(walkout, "Curtain", Vector3.new(16, 14, 0.4), CFrame.new(0, 7, 74.4), Color3.fromRGB(92, 20, 26), Enum.Material.Fabric)
	local header = block(walkout, "ArchHeader", Vector3.new(24, 5, 2), CFrame.new(0, 18.5, 73), Color3.fromRGB(16, 15, 19), Enum.Material.SmoothPlastic)
	sign(header, Enum.NormalId.Front, "BLOXING", RED)
	walkout.Parent = folder
end

local function buildRingside(folder: Instance)
	-- Stairs up to the apron at the red and blue corners.
	for _, corner in { { -1, RED }, { 1, Color3.fromRGB(44, 92, 176) } } do
		local sideX = corner[1] :: number
		local color = corner[2] :: Color3
		block(folder, "Step", Vector3.new(3, 0.5, 5), CFrame.new(sideX * 24.5, 0.25, sideX * 14), STEEL, Enum.Material.DiamondPlate)
		local stool = block(folder, "Stool", Vector3.new(1.6, 2, 2), CFrame.new(sideX * 26.5, 1, sideX * 19) * CFrame.Angles(0, 0, math.rad(90)), color, Enum.Material.SmoothPlastic)
		stool.Shape = Enum.PartType.Cylinder
	end
end

-- Both rooms are built around the world origin. The caller moves them into place and parents them.
function Arena.build(): Model
	local folder = Instance.new("Model")
	folder.Name = "Arena"

	buildHall(folder)
	buildRingside(folder)
	buildRig(folder)
	buildWalkout(folder)

	-- A fixed seed keeps the crowd the same on every server.
	local rng = Random.new(1225)
	for _, angle in { 0, math.pi / 2, -math.pi / 2 } do
		buildStand(folder, angle, rng)
	end

	return folder
end

-- The training gym: a plain, bright room, so nothing distracts from the frame data.
function Arena.buildGym(): Model
	local gym = Instance.new("Model")
	gym.Name = "Gym"
	local half = 44
	local height = 26
	block(gym, "Floor", Vector3.new(half * 2, 2, half * 2), CFrame.new(0, -1, 0), Color3.fromRGB(94, 78, 62), Enum.Material.WoodPlanks)
	block(gym, "Ceiling", Vector3.new(half * 2, 1, half * 2), CFrame.new(0, height, 0), DARK, Enum.Material.Metal)
	for side = 0, 3 do
		local frame = CFrame.Angles(0, side * math.pi / 2, 0)
		block(gym, "Wall", Vector3.new(half * 2, height, 1), frame * CFrame.new(0, height / 2, -half), Color3.fromRGB(112, 74, 60), Enum.Material.Brick)
		block(gym, "Skirting", Vector3.new(half * 2, 3, 0.4), frame * CFrame.new(0, 1.5, -half + 0.7), STEEL, Enum.Material.Metal)
		local board = block(gym, "Board", Vector3.new(26, 6, 0.3), frame * CFrame.new(0, 17, -half + 0.8), Color3.fromRGB(16, 15, 19), Enum.Material.SmoothPlastic)
		decor(board)
		sign(board, Enum.NormalId.Back, "TRAINING", GOLD)
		for _, x in { -30, -20, 20, 30 } do
			local bag = block(gym, "Bag", Vector3.new(6, 2.6, 2.6), frame * CFrame.new(x, 6, -half + 6) * CFrame.Angles(0, 0, math.rad(90)), RED, Enum.Material.Fabric)
			bag.Shape = Enum.PartType.Cylinder
			decor(block(gym, "Chain", Vector3.new(0.2, height - 9, 0.2), frame * CFrame.new(x, (height + 9) / 2, -half + 6), STEEL, Enum.Material.Metal))
		end
		local tube = block(gym, "Tube", Vector3.new(24, 0.4, 1), frame * CFrame.new(0, height - 0.8, -16), Color3.fromRGB(255, 244, 226), Enum.Material.Neon)
		decor(tube)
		local glow = Instance.new("SurfaceLight")
		glow.Face = Enum.NormalId.Bottom
		glow.Range = 34
		glow.Brightness = 0.5
		glow.Angle = 140
		glow.Parent = tube
	end
	return gym
end

return Arena

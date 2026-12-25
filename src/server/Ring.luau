--!strict

local Ring = {}

local HALF = 18

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): Part
	local piece = Instance.new("Part")
	piece.Name = name
	piece.Anchored = true
	piece.CanCollide = true
	piece.CastShadow = true
	piece.Size = size
	piece.CFrame = cframe
	piece.Color = color
	piece.Material = material
	piece.TopSurface = Enum.SurfaceType.Smooth
	piece.BottomSurface = Enum.SurfaceType.Smooth
	piece.Parent = parent
	return piece
end

function Ring.build(): Folder
	local existing = workspace:FindFirstChild("Ring")
	if existing then
		existing:Destroy()
	end

	local lighting = game:GetService("Lighting")
	lighting.ClockTime = 16
	lighting.Brightness = 2
	lighting.Ambient = Color3.fromRGB(70, 64, 58)
	lighting.OutdoorAmbient = Color3.fromRGB(150, 140, 126)
	lighting.EnvironmentDiffuseScale = 0.4
	lighting.EnvironmentSpecularScale = 0.3

	local base = workspace:FindFirstChild("Baseplate")
	if base and base:IsA("BasePart") then
		base.Color = Color3.fromRGB(34, 40, 34)
		base.Material = Enum.Material.Grass
	end

	local folder = Instance.new("Folder")
	folder.Name = "Ring"
	folder.Parent = workspace

	local canvas = Color3.fromRGB(214, 186, 140)
	local apron = Color3.fromRGB(92, 62, 48)
	local ropeRed = Color3.fromRGB(154, 36, 42)
	local ropeWhite = Color3.fromRGB(236, 232, 224)
	local post = Color3.fromRGB(232, 230, 226)
	local pad = Color3.fromRGB(186, 48, 52)

	part(folder, "Apron", Vector3.new(46, 1, 46), CFrame.new(0, 0.5, 0), apron, Enum.Material.WoodPlanks)
	local floor = part(folder, "Canvas", Vector3.new(36, 1, 36), CFrame.new(0, 1, 0), canvas, Enum.Material.Fabric)
	floor.Color = canvas

	part(folder, "LineX", Vector3.new(16, 0.05, 0.25), CFrame.new(0, 1.55, 0), ropeWhite, Enum.Material.SmoothPlastic)
	part(folder, "LineZ", Vector3.new(0.25, 0.05, 16), CFrame.new(0, 1.55, 0), ropeWhite, Enum.Material.SmoothPlastic)

	local corners = {
		Vector3.new(-HALF, 0, -HALF),
		Vector3.new(HALF, 0, -HALF),
		Vector3.new(HALF, 0, HALF),
		Vector3.new(-HALF, 0, HALF),
	}
	for index, cornerPos in corners do
		local postPart = part(
			folder,
			"Post" .. index,
			Vector3.new(8, 1.15, 1.15),
			CFrame.new(cornerPos + Vector3.new(0, 5, 0)),
			post,
			Enum.Material.Metal
		)
		postPart.Shape = Enum.PartType.Cylinder
		postPart.CFrame = CFrame.new(cornerPos + Vector3.new(0, 5, 0)) * CFrame.Angles(0, 0, math.rad(90))
		part(
			folder,
			"Pad" .. index,
			Vector3.new(1.6, 1.4, 1.6),
			CFrame.new(cornerPos + Vector3.new(0, 2.4, 0)),
			pad,
			Enum.Material.Fabric
		)
	end

	local ropeHeights = { 3.2, 4.5, 5.8 }
	local ropeColors = { ropeWhite, ropeRed, ropeWhite }
	local sides = {
		{ Vector3.new(0, 0, -HALF), Vector3.new(36, 0.28, 0.28) },
		{ Vector3.new(0, 0, HALF), Vector3.new(36, 0.28, 0.28) },
		{ Vector3.new(-HALF, 0, 0), Vector3.new(0.28, 0.28, 36) },
		{ Vector3.new(HALF, 0, 0), Vector3.new(0.28, 0.28, 36) },
	}
	for sideIndex, side in sides do
		for ropeIndex, height in ropeHeights do
			local center = side[1] + Vector3.new(0, 1 + height, 0)
			local rope = part(folder, "Rope", side[2], CFrame.new(center), ropeColors[ropeIndex], Enum.Material.Fabric)
			rope.CanCollide = false
		end
	end

	local wallY = 7
	local wallH = 12
	local span = 38
	local walls = {
		{ Vector3.new(0, wallY, -18.7), Vector3.new(span, wallH, 1.2) },
		{ Vector3.new(0, wallY, 18.7), Vector3.new(span, wallH, 1.2) },
		{ Vector3.new(-18.7, wallY, 0), Vector3.new(1.2, wallH, span) },
		{ Vector3.new(18.7, wallY, 0), Vector3.new(1.2, wallH, span) },
	}
	for _, wall in walls do
		local piece = part(folder, "Wall", wall[2], CFrame.new(wall[1]), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
		piece.Transparency = 1
		piece.CanCollide = true
	end

	local lamp = Instance.new("Part")
	lamp.Name = "Lamp"
	lamp.Anchored = true
	lamp.CanCollide = false
	lamp.Transparency = 1
	lamp.Size = Vector3.new(1, 1, 1)
	lamp.CFrame = CFrame.lookAt(Vector3.new(0, 26, 0), Vector3.new(0, 0, 0))
	lamp.Parent = folder
	local spot = Instance.new("SpotLight")
	spot.Brightness = 3.5
	spot.Range = 70
	spot.Angle = 80
	spot.Color = Color3.fromRGB(255, 236, 210)
	spot.Parent = lamp

	local lobby = part(folder, "Lobby", Vector3.new(28, 1, 14), CFrame.new(0, 0.5, 30), apron, Enum.Material.WoodPlanks)
	lobby.Name = "Lobby"

	return folder
end

function Ring.spawnCFrame(index: number): CFrame
	if index == 1 then
		return CFrame.lookAt(Vector3.new(-8, 6, 0), Vector3.new(8, 6, 0))
	end
	return CFrame.lookAt(Vector3.new(8, 6, 0), Vector3.new(-8, 6, 0))
end

function Ring.lobbyCFrame(index: number): CFrame
	local x = if index == 1 then -6 else 6
	return CFrame.lookAt(Vector3.new(x, 6, 30), Vector3.new(0, 6, 0))
end

return Ring

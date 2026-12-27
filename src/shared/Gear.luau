--!strict

-- Gloves and shoes sold in the shop. A boxer wears one of each, picked on the boxer select screen.

local Boxers = require(script.Parent:WaitForChild("Boxers"))

export type Item = {
	id: string,
	slot: string, -- "gloves" or "shoes"
	name: string,
	effect: string,
	blurb: string,
	price: number,
	color: Color3,
	-- Only the stats an item changes are set.
	damage: number?,
	attackFrames: number?,
	walkSpeed: number?,
	damageTaken: number?,
	sealedGuard: boolean?,
}

local Gear = {}

Gear.SLOTS = { "gloves", "shoes" }

local LIST: { Item } = {
	{
		id = "gloves_power",
		slot = "gloves",
		name = "Heavy Hitters",
		effect = "+20% punch damage",
		blurb = "Packed tight over the knuckles. Every clean punch takes more out of them.",
		price = 400,
		color = Color3.fromRGB(196, 84, 28),
		damage = 1.2,
	},
	{
		id = "gloves_speed",
		slot = "gloves",
		name = "Quick Hands",
		effect = "10% faster punches",
		blurb = "Light as tape. Every punch starts sooner, recovers sooner, or both.",
		price = 400,
		color = Color3.fromRGB(240, 206, 58),
		attackFrames = 0.9,
	},
	{
		id = "gloves_guard",
		slot = "gloves",
		name = "Iron Guard",
		effect = "Blocking is free",
		blurb = "Thick enough to hide behind. Blocked punches cost you no stamina at all.",
		price = 1000,
		color = Color3.fromRGB(158, 172, 190),
		sealedGuard = true,
	},
	{
		id = "shoes_speed",
		slot = "shoes",
		name = "Fleet Feet",
		effect = "+12% movement speed",
		blurb = "Thin soles and good grip. Close the gap, or keep it open.",
		price = 400,
		color = Color3.fromRGB(64, 176, 214),
		walkSpeed = 1.12,
	},
	{
		id = "shoes_defense",
		slot = "shoes",
		name = "Bedrock Boots",
		effect = "-12% stamina lost to hits",
		blurb = "Planted feet ride out a punch. Clean hits take less out of you.",
		price = 400,
		color = Color3.fromRGB(122, 92, 66),
		damageTaken = 0.88,
	},
}

local BY_ID: { [string]: Item } = {}
for _, item in LIST do
	BY_ID[item.id] = item
end

function Gear.list(): { Item }
	return LIST
end

function Gear.get(id: string?): Item?
	return if id then BY_ID[id] else nil
end

local function scaled(value: number, by: number): number
	return math.max(1, math.floor(value * by + 0.5))
end

local built: { [string]: Boxers.Boxer } = {}

-- The boxer with this gear's effects in its numbers. The server fights with it and clients draw from it,
-- so both always agree. "" or an unknown id means nothing worn.
function Gear.build(boxerId: string, gloves: string?, shoes: string?): Boxers.Boxer?
	local base = Boxers.get(boxerId)
	local worn = { Gear.get(gloves), Gear.get(shoes) }
	if not base or next(worn) == nil then
		return base
	end
	local key = boxerId .. "|" .. (gloves or "") .. "|" .. (shoes or "")
	local known = built[key]
	if known then
		return known
	end

	local boxer = table.clone(base)
	boxer.moves = {}
	for id, move in base.moves do
		boxer.moves[id] = table.clone(move)
	end
	for _, item in worn do
		boxer.walkSpeed = boxer.walkSpeed * (item.walkSpeed or 1)
		boxer.defense = boxer.defense * (item.damageTaken or 1)
		boxer.sealedGuard = boxer.sealedGuard or item.sealedGuard
		for _, move in boxer.moves do
			-- Steps are footwork, so gloves leave them alone.
			if move.damage > 0 then
				move.damage = scaled(move.damage, item.damage or 1)
				move.startup = scaled(move.startup, item.attackFrames or 1)
				move.recovery = scaled(move.recovery, item.attackFrames or 1)
			end
		end
		if item.slot == "gloves" then
			boxer.gloves = item.id
		else
			boxer.shoes = item.id
		end
	end
	built[key] = boxer
	return boxer
end

local function attach(model: Model, name: string, limb: BasePart, size: Vector3, offset: CFrame, color: Color3, ball: boolean)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = if ball then Enum.PartType.Ball else Enum.PartType.Block
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CFrame = limb.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = limb
	weld.Part1 = part
	weld.Parent = part
	part.Parent = model
end

function Gear.undress(model: Model)
	for _, child in model:GetChildren() do
		if child.Name == "BoxerGlove" or child.Name == "BoxerShoe" then
			child:Destroy()
		end
	end
end

-- Puts gloves on a character, and shoes if it has any. Plain gloves are the boxer's own color.
function Gear.dress(model: Model, boxer: Boxers.Boxer)
	Gear.undress(model)
	local gloves, shoes = Gear.get(boxer.gloves), Gear.get(boxer.shoes)
	for _, name in { "LeftHand", "RightHand" } do
		local hand = model:FindFirstChild(name)
		if hand and hand:IsA("BasePart") then
			attach(model, "BoxerGlove", hand, Vector3.one * 1.15, CFrame.identity, if gloves then gloves.color else boxer.color, true)
			if gloves then
				-- A cuff in the boxer's color shows who is who under bought gloves.
				attach(model, "BoxerGlove", hand, Vector3.new(0.9, 0.35, 0.9), CFrame.new(0, 0.6, 0), boxer.color, false)
			end
		end
	end
	if shoes then
		for _, name in { "LeftFoot", "RightFoot" } do
			local foot = model:FindFirstChild(name)
			if foot and foot:IsA("BasePart") then
				attach(model, "BoxerShoe", foot, foot.Size + Vector3.new(0.12, 0.08, 0.16), CFrame.new(0, 0.02, 0), shoes.color, false)
				attach(model, "BoxerShoe", foot, Vector3.new(foot.Size.X + 0.08, 0.5, foot.Size.X + 0.08), CFrame.new(0, 0.35, 0), shoes.color, false)
			end
		end
	end
end

return Gear

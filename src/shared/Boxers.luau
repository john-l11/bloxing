--!strict

--[[
	The boxers. Numbers are the whole ruleset.

	Frames are 60fps. A move is startup, then active, then recovery.
	Listed advantage assumes the hit connects on the first active frame:
	    hitstun - ((active - 1) + recovery)
	Negative means the defender can act first. Counter hits and punishes add extra stun.

	A clean hit can be cancelled into a heavier punch (jab, then cross, then hook)
	as soon as its active frames end. It is a true combo when the next punch lands
	before the hitstun runs out: see Boxers.links.

	There are two guards. The high one is up by itself whenever a boxer is free to act, and
	stops normal punches. The low one is held, replaces it, and stops low punches. The
	wrong one stops nothing. Low punches are pokes that wear stamina down:
	slower to start, shorter and much weaker than the normal punch. They never cancel into
	or out of another one, their advantage stays negative so they start no combos, and
	they never cause a knockdown.

	A step to the side makes a punch miss if it starts late enough in the wind-up that the
	punch is already aimed (Boxers.aimFrame), and early enough to be moving when it lands.
	A curved punch still catches a step toward the side of the hand that throws it.

	Main stamina is spent by punching and by being hit, and recovers over time.
	A clean normal punch while it is empty is a knockdown. Grey stamina is the most that
	main stamina can recover to. Beating the count costs some grey stamina, then
	refills main stamina to what is left.
]]

export type Move = {
	id: string,
	name: string,
	startup: number,
	active: number,
	recovery: number,
	damage: number,
	chip: number,
	staminaCost: number,
	reach: number,
	hitstun: number,
	blockstun: number,
	-- Goes under a high guard. Only a low guard stops it.
	low: boolean,
	-- The hand that throws it, "left" or "right".
	hand: string,
	-- Swings in from that hand's side, so it catches a step that way.
	curved: boolean,
}

export type Boxer = {
	id: string,
	name: string,
	style: string,
	blurb: string,
	color: Color3,
	-- Coins in the shop. 0 is owned from the start.
	price: number,
	reach: number,
	walkSpeed: number,
	stepDistance: number,
	preferred: number,
	maxStamina: number,
	defense: number,
	-- Grey stamina lost by getting up. Too little left to pay it means no getting up.
	getUpLoss: number,
	getUpDuration: number,
	getUpWindow: number,
	getUpChance: number,
	thinkMin: number,
	thinkMax: number,
	aiBlock: number,
	retreat: boolean,
	moves: { [string]: Move },
	-- Set by Gear.build when gear is worn.
	gloves: string?,
	shoes: string?,
	-- Blocked punches cost no stamina.
	sealedGuard: boolean?,
}

local Boxers = {}

-- The same for every boxer. FighterAnimator's poses have to match.
local RIGHT_HAND = { cross = true, lowCross = true }
local CURVED = { hook = true }

local function move(
	id: string,
	name: string,
	startup: number,
	active: number,
	recovery: number,
	damage: number,
	chip: number,
	staminaCost: number,
	reach: number,
	hitstun: number,
	blockstun: number
): Move
	return {
		id = id,
		name = name,
		startup = startup,
		active = active,
		recovery = recovery,
		damage = damage,
		chip = chip,
		staminaCost = staminaCost,
		reach = reach,
		hitstun = hitstun,
		blockstun = blockstun,
		low = false,
		hand = if RIGHT_HAND[id] then "right" else "left",
		curved = CURVED[id] == true,
	}
end

local function low(
	id: string,
	name: string,
	startup: number,
	active: number,
	recovery: number,
	damage: number,
	chip: number,
	staminaCost: number,
	reach: number,
	hitstun: number,
	blockstun: number
): Move
	local made = move(id, name, startup, active, recovery, damage, chip, staminaCost, reach, hitstun, blockstun)
	made.low = true
	return made
end

local LIST: { Boxer } = {
	{
		id = "allrounder",
		name = "Contender",
		style = "All-rounder",
		blurb = "Does everything well and nothing best. No tricks, no weak spots, and yours for free.",
		color = Color3.fromRGB(150, 104, 36),
		price = 0,
		reach = 6,
		walkSpeed = 16,
		stepDistance = 5,
		preferred = 0.7,
		maxStamina = 105,
		defense = 0.95,
		getUpLoss = 36,
		getUpDuration = 2.05,
		getUpWindow = 0.08,
		getUpChance = 0.68,
		thinkMin = 0.22,
		thinkMax = 0.4,
		aiBlock = 0.46,
		retreat = false,
		moves = {
			jab = move("jab", "Jab", 7, 3, 9, 8, 1, 2, 1, 14, 8),
			cross = move("cross", "Cross", 8, 3, 14, 12, 2, 3, 1, 15, 8),
			hook = move("hook", "Hook", 13, 4, 15, 14, 2, 4, 0.75, 18, 10),
			lowJab = low("lowJab", "Low jab", 10, 3, 12, 3, 1, 1, 0.9, 12, 8),
			lowCross = low("lowCross", "Low cross", 13, 3, 16, 5, 1, 2, 0.9, 15, 8),
			step = move("step", "Step", 2, 1, 8, 0, 0, 2, 0, 0, 0),
		},
	},
	{
		id = "outboxer",
		name = "Longarm",
		style = "Out-boxer",
		blurb = "Long reach and sharp feet. He wins at the end of the jab, and he hates fighting on the inside.",
		color = Color3.fromRGB(36, 78, 130),
		price = 300,
		reach = 7.6,
		walkSpeed = 17,
		stepDistance = 7.5,
		preferred = 0.92,
		maxStamina = 100,
		defense = 1,
		getUpLoss = 36,
		getUpDuration = 2.05,
		getUpWindow = 0.075,
		getUpChance = 0.72,
		thinkMin = 0.28,
		thinkMax = 0.55,
		aiBlock = 0.62,
		retreat = true,
		moves = {
			jab = move("jab", "Jab", 8, 3, 11, 8, 1, 2, 1, 15, 8),
			cross = move("cross", "Cross", 11, 4, 14, 12, 2, 3, 1.06, 16, 9),
			hook = move("hook", "Hook", 13, 4, 16, 13, 2, 4, 0.66, 18, 10),
			lowJab = low("lowJab", "Low jab", 11, 3, 14, 3, 1, 1, 0.88, 14, 8),
			lowCross = low("lowCross", "Low cross", 15, 4, 16, 5, 1, 2, 0.92, 16, 9),
			step = move("step", "Step", 2, 1, 8, 0, 0, 2, 0, 0, 0),
		},
	},
	{
		id = "swarmer",
		name = "Buzzsaw",
		style = "Swarmer",
		blurb = "Short arms, fast feet, and a jab that comes back before yours leaves. He smothers anyone who lets him in.",
		color = Color3.fromRGB(148, 42, 42),
		price = 450,
		reach = 4.4,
		walkSpeed = 20,
		stepDistance = 4.6,
		preferred = 0.42,
		maxStamina = 82,
		defense = 1.2,
		getUpLoss = 24,
		getUpDuration = 2.35,
		getUpWindow = 0.1,
		getUpChance = 0.77,
		thinkMin = 0.1,
		thinkMax = 0.3,
		aiBlock = 0.28,
		retreat = false,
		moves = {
			jab = move("jab", "Jab", 5, 2, 7, 6, 1, 1, 1, 10, 6),
			cross = move("cross", "Cross", 7, 3, 8, 10, 2, 2, 0.96, 13, 7),
			hook = move("hook", "Hook", 9, 3, 11, 12, 2, 3, 0.82, 17, 9),
			lowJab = low("lowJab", "Low jab", 9, 2, 11, 3, 1, 1, 0.9, 10, 6),
			lowCross = low("lowCross", "Low cross", 12, 3, 12, 4, 1, 1, 0.88, 11, 7),
			step = move("step", "Step", 1, 1, 6, 0, 0, 1, 0, 0, 0),
		},
	},
	{
		id = "slugger",
		name = "Ironjaw",
		style = "Slugger",
		blurb = "Slow feet, slow hands, and a chin that stays. One clean hook is worth a whole flurry.",
		color = Color3.fromRGB(46, 92, 64),
		price = 450,
		reach = 6.5,
		walkSpeed = 14.5,
		stepDistance = 2.6,
		preferred = 0.7,
		maxStamina = 160,
		defense = 0.6,
		getUpLoss = 45,
		getUpDuration = 1.65,
		getUpWindow = 0.055,
		getUpChance = 0.6,
		thinkMin = 0.2,
		thinkMax = 0.42,
		aiBlock = 0.35,
		retreat = false,
		moves = {
			jab = move("jab", "Jab", 9, 4, 14, 12, 2, 3, 0.96, 17, 8),
			cross = move("cross", "Cross", 15, 5, 16, 20, 3, 6, 1, 26, 12),
			hook = move("hook", "Hook", 18, 5, 20, 26, 4, 8, 0.8, 34, 14),
			lowJab = low("lowJab", "Low jab", 12, 4, 16, 5, 1, 2, 0.88, 17, 8),
			lowCross = low("lowCross", "Low cross", 17, 5, 19, 8, 2, 3, 0.9, 20, 12),
			step = move("step", "Step", 4, 1, 14, 0, 0, 3, 0, 0, 0),
		},
	},
	{
		id = "glasscannon",
		name = "Matchstick",
		style = "Glass cannon",
		blurb = "Quick hands and a big finish, held together with tape. He ends fights early, one way or the other.",
		color = Color3.fromRGB(118, 58, 150),
		price = 500,
		reach = 6,
		walkSpeed = 18,
		stepDistance = 5.5,
		preferred = 0.5,
		maxStamina = 60,
		defense = 1.5,
		getUpLoss = 32,
		getUpDuration = 2.05,
		getUpWindow = 0.075,
		getUpChance = 0.7,
		thinkMin = 0.18,
		thinkMax = 0.4,
		aiBlock = 0.45,
		retreat = true,
		moves = {
			jab = move("jab", "Jab", 6, 3, 10, 10, 1, 3, 1, 14, 7),
			cross = move("cross", "Cross", 9, 3, 17, 17, 2, 4, 1, 13, 8),
			hook = move("hook", "Hook", 13, 3, 22, 24, 3, 6, 0.8, 20, 9),
			lowJab = low("lowJab", "Low jab", 9, 3, 13, 4, 1, 1, 0.9, 12, 7),
			lowCross = low("lowCross", "Low cross", 12, 3, 18, 6, 1, 2, 0.88, 15, 8),
			step = move("step", "Step", 2, 1, 7, 0, 0, 2, 0, 0, 0),
		},
	},
}

local BY_ID: { [string]: Boxer } = {}
for _, boxer in LIST do
	BY_ID[boxer.id] = boxer
end

function Boxers.list(): { Boxer }
	return LIST
end

function Boxers.get(id: string): Boxer?
	return BY_ID[id]
end

-- Every boxer has the same punches under the same names.
function Boxers.moveName(id: string): string
	local known = LIST[1].moves[id]
	return if known then known.name else id
end

function Boxers.advantage(m: Move): number
	local after = (m.active - 1) + m.recovery
	return m.hitstun - after
end

-- Advantage when the punch is blocked on its first active frame.
function Boxers.blockAdvantage(m: Move): number
	return m.blockstun - ((m.active - 1) + m.recovery)
end

-- Lows are left out on purpose, so they never chain.
local CANCEL_RANK = { jab = 1, cross = 2, hook = 3 }

-- A clean hit may only be cancelled into a heavier punch, so every chain ends.
function Boxers.canCancel(from: string, to: string): boolean
	local a, b = CANCEL_RANK[from], CANCEL_RANK[to]
	return a ~= nil and b ~= nil and b > a
end

-- True when cancelling into the next punch lands before the first one's hitstun ends.
function Boxers.links(boxer: Boxer, from: string, to: string): boolean
	local a, b = boxer.moves[from], boxer.moves[to]
	return a ~= nil and b ~= nil and Boxers.canCancel(from, to) and a.active + b.startup + 1 <= a.hitstun
end

-- Readable true combos, longest first, such as "Jab > Cross > Hook".
function Boxers.combos(boxer: Boxer): { string }
	local out = {}
	local jabCross = Boxers.links(boxer, "jab", "cross")
	local crossHook = Boxers.links(boxer, "cross", "hook")
	if jabCross and crossHook then
		table.insert(out, "Jab > Cross > Hook")
	end
	if jabCross then
		table.insert(out, "Jab > Cross")
	end
	if crossHook then
		table.insert(out, "Cross > Hook")
	end
	if Boxers.links(boxer, "jab", "hook") then
		table.insert(out, "Jab > Hook")
	end
	return out
end

-- The wind-up frame a punch is aimed on. It follows any step that started earlier.
function Boxers.aimFrame(m: Move): number
	return math.floor(m.startup * 0.4)
end

-- The direction a step goes on in after moving a little. Keeping its angle to the enemy makes a
-- sidestep go around them, so the dodger ends up in range to answer.
function Boxers.turnStep(dir: Vector3, from: Vector3, to: Vector3, enemy: Vector3): Vector3
	local before = Vector3.new(enemy.X - from.X, 0, enemy.Z - from.Z)
	local after = Vector3.new(enemy.X - to.X, 0, enemy.Z - to.Z)
	if before.Magnitude < 1 or after.Magnitude < 1 then
		return dir
	end
	local turn = math.atan2(before:Cross(after).Y, before:Dot(after))
	return CFrame.Angles(0, turn, 0):VectorToWorldSpace(dir)
end

function Boxers.total(m: Move): number
	return m.startup + m.active + m.recovery
end

function Boxers.phaseFrames(state: string, m: Move?, stunFrames: number): number
	if state == "windup" and m then
		return m.startup
	elseif state == "active" and m then
		return m.active
	elseif state == "recover" and m then
		return m.recovery
	elseif state == "hitstun" or state == "blockstun" then
		return stunFrames
	end
	return 0
end

return Boxers

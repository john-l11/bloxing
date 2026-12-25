--!strict

--[[
	The boxers. Numbers are the whole ruleset.

	Frames are 60fps. A move is startup, then active, then recovery.
	Listed advantage assumes the hit connects on the first active frame:
	    hitstun - ((active - 1) + recovery)
	Negative means the defender can act first. Counter hits add extra stun.

	A clean hit can be cancelled into a heavier punch (jab, then cross, then hook)
	as soon as its active frames end. It is a true combo when the next punch lands
	before the hitstun runs out: see Boxers.links.

	Stamina is the life bar. Punches spend a little of your own, and clean
	hits spend the other fighter's. At 0 you are down and have to beat the count.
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
	getUpStamina: number,
	getUpDuration: number,
	getUpWindow: number,
	getUpChance: number,
	thinkMin: number,
	thinkMax: number,
	aiBlock: number,
	retreat: boolean,
	moves: { [string]: Move },
}

local Boxers = {}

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
	}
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
		getUpStamina = 46,
		getUpDuration = 2.05,
		getUpWindow = 0.08,
		getUpChance = 0.68,
		thinkMin = 0.25,
		thinkMax = 0.52,
		aiBlock = 0.42,
		retreat = false,
		moves = {
			jab = move("jab", "Jab", 8, 3, 10, 8, 1, 2, 1, 14, 8),
			cross = move("cross", "Cross", 9, 3, 14, 12, 2, 3, 1, 15, 8),
			hook = move("hook", "Hook", 13, 4, 15, 14, 2, 4, 0.75, 18, 10),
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
		getUpStamina = 42,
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
		maxStamina = 86,
		defense = 1.1,
		getUpStamina = 52,
		getUpDuration = 2.35,
		getUpWindow = 0.1,
		getUpChance = 0.84,
		thinkMin = 0.08,
		thinkMax = 0.22,
		aiBlock = 0.28,
		retreat = false,
		moves = {
			jab = move("jab", "Jab", 4, 2, 6, 6, 1, 1, 1, 10, 6),
			cross = move("cross", "Cross", 7, 3, 8, 10, 2, 2, 0.96, 13, 7),
			hook = move("hook", "Hook", 9, 3, 11, 12, 2, 3, 0.82, 17, 9),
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
		reach = 6.1,
		walkSpeed = 12,
		stepDistance = 2.6,
		preferred = 0.7,
		maxStamina = 160,
		defense = 0.7,
		getUpStamina = 48,
		getUpDuration = 1.65,
		getUpWindow = 0.055,
		getUpChance = 0.5,
		thinkMin = 0.42,
		thinkMax = 0.85,
		aiBlock = 0.35,
		retreat = false,
		moves = {
			jab = move("jab", "Jab", 13, 4, 16, 11, 2, 3, 0.96, 14, 8),
			cross = move("cross", "Cross", 17, 5, 18, 18, 3, 6, 1, 26, 12),
			hook = move("hook", "Hook", 20, 5, 20, 24, 4, 8, 0.8, 34, 14),
			step = move("step", "Step", 4, 1, 14, 0, 0, 3, 0, 0, 0),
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

function Boxers.advantage(m: Move): number
	local after = (m.active - 1) + m.recovery
	return m.hitstun - after
end

-- Advantage when the punch is blocked on its first active frame.
function Boxers.blockAdvantage(m: Move): number
	return m.blockstun - ((m.active - 1) + m.recovery)
end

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

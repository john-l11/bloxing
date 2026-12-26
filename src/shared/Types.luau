--!strict

export type FighterSnap = {
	userId: number,
	name: string,
	boxerId: string,
	-- Gear ids, or "" for none.
	gloves: string,
	shoes: string,
	stamina: number,
	-- What main stamina can recover to. Drops with every get-up.
	greyStamina: number,
	maxStamina: number,
	hitsLanded: number,
	hitsTaken: number,
	state: string,
	moveId: string,
	frame: number,
	phaseFrames: number,
	serial: number,
	stepX: number,
	stepZ: number,
	knockdowns: number,
	-- In "blockstun": whether the low guard took the punch. The state "block" is always the low guard.
	guardLow: boolean,
}

export type GetUpSnap = {
	userId: number,
	startTime: number,
	duration: number,
	center: number,
	half: number,
}

export type ExchangeSnap = {
	attackerId: number,
	defenderId: number,
	moveId: string,
	damage: number,
	advantage: number,
	-- A clean hit on a punch before it had finished, or on its recovery. Never both.
	counter: boolean,
	punish: boolean,
	blocked: boolean,
}

-- The coins one player was paid. Counters and punishes are how many paid a bonus.
export type RewardSnap = {
	base: number,
	counters: number,
	punishes: number,
	total: number,
}

export type ResultSnap = {
	winnerId: number,
	winnerName: string,
	reason: string,
	draw: boolean,
	yourHits: number,
	oppHits: number,
	yourStamina: number,
	oppStamina: number,
	yourName: string,
	oppName: string,
	-- Nil when the fight paid nothing.
	reward: RewardSnap?,
}

export type ComboSnap = {
	attackerId: number,
	hits: number,
	damage: number,
}

-- One character per frame: i idle, s startup, a active, r recovery, h hitstun, b blockstun, g guard.
export type MeterSnap = {
	you: string,
	opponent: string,
}

export type Snapshot = {
	phase: string,
	-- "queue", "friendly", "cpu" or "training"
	mode: string,
	-- The CPU's difficulty by name, "" outside CPU fights.
	level: string,
	-- Center of the ring this match is in.
	origin: Vector3,
	-- Seconds left to pick a boxer. 0 means no limit.
	selectLeft: number,
	serverTime: number,
	timeLeft: number,
	message: string,
	you: FighterSnap?,
	opponent: FighterSnap?,
	fighters: { FighterSnap },
	picked: string,
	waiting: boolean,
	opponentReady: boolean,
	players: number,
	getUp: GetUpSnap?,
	exchange: ExchangeSnap?,
	result: ResultSnap?,
	combo: ComboSnap?,
	-- Training only
	meter: MeterSnap?,
	dummy: string,
	bestCombo: number,
}

-- What the lobby shows a player who is not in a match.
export type OfferSnap = {
	kind: string,
	otherName: string,
	expires: number,
	accepted: boolean,
	otherAccepted: boolean,
}

export type LobbySnap = {
	queued: boolean,
	queueCount: number,
	offer: OfferSnap?,
}

return {}

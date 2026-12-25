--!strict

export type FighterSnap = {
	userId: number,
	name: string,
	boxerId: string,
	stamina: number,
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
	counter: boolean,
	blocked: boolean,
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
}

export type Snapshot = {
	phase: string,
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
}

return {}

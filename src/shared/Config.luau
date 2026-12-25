--!strict

local Config = {
	FRAME = 1 / 60,
	ROUND_SECONDS = 90,
	INTRO_SECONDS = 1.4,
	RESULT_SECONDS = 7,
	GETUP_PAUSE = 0.55,
	GETUP_FORGIVENESS = 0.04,
	INVULN_SECONDS = 0.75,
	COUNTER_DAMAGE = 1.45,
	COUNTER_BONUS_STUN = 6,
	REACH_PAD = 2,
	BLOCK_SPEED = 0.38,
	RING_LIMIT = 16.6,
	SNAPSHOT_DT = 1 / 20,
	EXCHANGE_TIME = 1.15,
	-- How far into a wind-up the CPU has to be shown before it can counter it.
	AI_REACTION_FRAMES = 12,
}

return Config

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
	-- Main stamina per second, once a boxer has gone this long without punching, stepping or being hit.
	STAMINA_REGEN = 8,
	STAMINA_REST_SECONDS = 1.2,
	-- Holding a guard recovers slower than standing free.
	STAMINA_BLOCK_REGEN = 0.5,
	RING_LIMIT = 16.6,
	SNAPSHOT_DT = 1 / 20,
	EXCHANGE_TIME = 1.15,
	-- How far into a wind-up the CPU has to be shown before it can counter it.
	AI_REACTION_FRAMES = 12,

	SELECT_SECONDS = 25,
	QUEUE_ACCEPT_SECONDS = 12,
	INVITE_SECONDS = 20,
	COMBO_HOLD = 1.6,
	METER_FRAMES = 72,

	DEFAULT_BOXER = "allrounder",
	STARTING_COINS = 100,
	-- Coins paid when a fight ends. Friendlies pay little, so trading wins with a friend is slow.
	REWARDS = {
		queue = { win = 100, loss = 40 },
		cpu = { win = 45, loss = 15 },
		friendly = { win = 20, loss = 20 },
	},
	-- Coins sold for Robux. Each productId is a developer product from Creator Hub, and the Robux
	-- price is set there. A pack with productId 0 shows as "COMING SOON" and can't be bought.
	COIN_PACKS = {
		{ coins = 300, note = "Enough for Longarm", productId = 0 },
		{ coins = 500, note = "Enough for any one boxer", productId = 0 },
		{ coins = 1200, note = "Enough for every boxer", productId = 0 },
	},
}

return Config

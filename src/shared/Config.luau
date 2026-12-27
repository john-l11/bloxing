--!strict

local Config = {
	FRAME = 1 / 60,
	ROUND_SECONDS = 90,
	INTRO_SECONDS = 1.4,
	RESULT_SECONDS = 7,
	GETUP_PAUSE = 0.55,
	GETUP_FORGIVENESS = 0.04,
	INVULN_SECONDS = 0.75,
	-- For a clean hit on someone mid punch: a counter hit in its startup or active frames, a punish in
	-- its recovery. A counter with a normal punch also gets enough stun for a jab: see Combat.resolve.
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

	SELECT_SECONDS = 25,
	QUEUE_ACCEPT_SECONDS = 12,
	INVITE_SECONDS = 20,
	COMBO_HOLD = 1.6,
	METER_FRAMES = 72,

	DEFAULT_BOXER = "allrounder",
	STARTING_COINS = 100,
	-- Coins paid when a fight ends. Friendlies pay little, so trading wins with a friend is slow.
	-- hitBonus is whether HIT_BONUS is paid on top.
	REWARDS = {
		queue = { win = 100, loss = 40, hitBonus = true },
		cpu = { win = 45, loss = 15, hitBonus = true },
		friendly = { win = 20, loss = 20, hitBonus = false },
	},
	-- Multiplies the CPU reward above by difficulty, to the nearest coin. Not the hit bonus.
	LEVEL_REWARDS = { easy = 0.75, medium = 1, hard = 2 } :: { [string]: number },
	-- Coins for each counter hit and punish landed, win or lose. Only the first few in a fight pay.
	HIT_BONUS = {
		counter = { coins = 10, max = 3 },
		punish = { coins = 5, max = 3 },
	},
	-- Coins sold for Robux. Each productId is a developer product from Creator Hub, and the Robux
	-- price is set there. A pack with productId 0 shows as "COMING SOON" and can't be bought.
	COIN_PACKS = {
		{ coins = 300, note = "Enough for Longarm", productId = 0 },
		{ coins = 500, note = "Enough for any one boxer", productId = 0 },
		{ coins = 1200, note = "Enough for any two boxers", productId = 0 },
	},
}

return Config

--!strict
-- How the CPU plays at each level. Chosen on the boxer select screen, for CPU fights only.
-- Levels never change damage, stamina, speed or anything else about a boxer.
-- What each level pays is in Config.LEVEL_REWARDS.

local Difficulty = {}

export type Level = {
	id: string,
	name: string,
	-- Frames it needs to see something before acting on it. 12 is 0.2 seconds, about the best a
	-- person can do, so no level may go below that.
	reaction: number,
	-- Scales the boxer's own aiBlock: how often it answers a low it saw coming with the low guard.
	guard: number,
	-- How often it picks the wrong height when it does.
	wrongHeight: number,
	-- How often it holds the low guard for a moment on a guess, instead of attacking.
	-- That stops quick lows, and leaves it open to normal punches.
	guess: number,
	-- How often it punishes a punch it could answer.
	punish: number,
	-- How often it takes a jab that is guaranteed, as after a counter hit.
	followUp: number,
	-- How often an attack is a low.
	low: number,
	-- Scales the boxer's own wait between attacks.
	wait: number,
}

local LEVELS: { Level } = {
	{
		id = "easy",
		name = "Easy",
		reaction = 24,
		guard = 0.4,
		wrongHeight = 0.45,
		guess = 0.45,
		punish = 0.2,
		followUp = 0.1,
		low = 0.1,
		wait = 2.5,
	},
	{
		id = "medium",
		name = "Medium",
		reaction = 16,
		guard = 0.9,
		wrongHeight = 0.25,
		guess = 0.2,
		punish = 0.6,
		followUp = 0.4,
		low = 0.3,
		wait = 1,
	},
	{
		id = "hard",
		name = "Hard",
		reaction = 12,
		guard = 1.5,
		wrongHeight = 0.1,
		guess = 0.05,
		punish = 1,
		followUp = 0.95,
		low = 0.4,
		wait = 0.8,
	},
}

Difficulty.DEFAULT = "medium"

-- Easiest first.
function Difficulty.list(): { Level }
	return LEVELS
end

-- Takes anything a client may send. Whatever isn't a level is Medium.
function Difficulty.get(id: any): Level
	local default = LEVELS[1]
	for _, level in LEVELS do
		if level.id == id then
			return level
		elseif level.id == Difficulty.DEFAULT then
			default = level
		end
	end
	return default
end

return Difficulty

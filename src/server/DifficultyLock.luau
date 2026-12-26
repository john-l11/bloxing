--!strict
-- The one place that decides a match's CPU level. The CPU, the label and the coins all read it here.
-- Make one per match. A closed lock never opens again, so a rematch needs a new one.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Difficulty = require(Shared:WaitForChild("Difficulty"))

local DifficultyLock = {}
DifficultyLock.__index = DifficultyLock

type LockData = {
	mode: string,
	current: Difficulty.Level,
	closed: boolean,
}

export type DifficultyLock = typeof(setmetatable({} :: LockData, DifficultyLock))

function DifficultyLock.new(mode: string): DifficultyLock
	return setmetatable({
		mode = mode,
		current = Difficulty.get(Difficulty.DEFAULT),
		closed = false,
	}, DifficultyLock)
end

-- Takes anything a client may send. Returns whether it was accepted. A rejected choice changes nothing.
function DifficultyLock.choose(self: DifficultyLock, level: any): boolean
	if self.closed or self.mode ~= "cpu" or type(level) ~= "string" then
		return false
	end
	-- Difficulty.get would turn an unknown id into the default, so look for the id itself.
	for _, known in Difficulty.list() do
		if known.id == level then
			self.current = known
			return true
		end
	end
	return false
end

-- Call when the fight begins. Nothing can change the level after this.
function DifficultyLock.close(self: DifficultyLock): Difficulty.Level
	self.closed = true
	return self.current
end

function DifficultyLock.level(self: DifficultyLock): Difficulty.Level
	return self.current
end

return DifficultyLock

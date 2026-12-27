--!strict

-- Takes changed controls from the menu, checks them and hands them to Profiles.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Controls = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Controls"))
local Profiles = require(script.Parent:WaitForChild("Profiles"))

local ControlSaves = {}

-- A player can send this many changes at once, then one a second. Nobody picks buttons faster than that.
local BURST = 10

function ControlSaves.start(remote: RemoteEvent)
	local limits: { [Player]: { left: number, at: number } } = {}
	-- The newest change of a player whose profile is still loading.
	local waiting: { [Player]: Controls.Layout } = {}

	local function allowed(player: Player): boolean
		local now = os.clock()
		local limit = limits[player] or { left = BURST, at = now }
		limits[player] = limit
		limit.left = math.min(BURST, limit.left + now - limit.at)
		limit.at = now
		if limit.left < 1 then
			return false
		end
		limit.left = limit.left - 1
		return true
	end

	remote.OnServerEvent:Connect(function(player, given)
		if not player.Parent or not allowed(player) then
			return
		end
		local layout, good = Controls.check(given)
		if not good then
			return
		end
		local alreadyWaiting = waiting[player] ~= nil
		waiting[player] = layout
		if alreadyWaiting then
			return
		end
		while waiting[player] and not Profiles.setControls(player, waiting[player]) do
			task.wait(0.2)
		end
		waiting[player] = nil
	end)
	Players.PlayerRemoving:Connect(function(player)
		limits[player] = nil
		waiting[player] = nil
	end)
end

return ControlSaves

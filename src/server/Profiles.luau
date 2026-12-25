--!strict

-- Coins and owned boxers. Clients read them from player attributes: Coins and Owns_<boxerId>.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boxers = require(Shared:WaitForChild("Boxers"))
local Config = require(Shared:WaitForChild("Config"))

type Profile = {
	coins: number,
	owned: { [string]: boolean },
	-- False when loading failed. Saving then would overwrite real progress with defaults.
	canSave: boolean,
	dirty: boolean,
}

local AUTOSAVE_SECONDS = 120

local Profiles = {}

local profiles: { [Player]: Profile } = {}

-- Errors in a place that has not been published. Progress then lasts only for the session.
local storeOk, store = pcall(function()
	return DataStoreService:GetDataStore("Bloxing_Profiles_v1")
end)

local function keyFor(player: Player): string
	return "User_" .. player.UserId
end

local function publish(player: Player, profile: Profile)
	player:SetAttribute("Coins", profile.coins)
	for _, boxer in Boxers.list() do
		player:SetAttribute("Owns_" .. boxer.id, boxer.price == 0 or profile.owned[boxer.id] == true)
	end
end

local function save(player: Player)
	local profile = profiles[player]
	if not profile or not profile.canSave or not profile.dirty then
		return
	end
	profile.dirty = false
	local coins, owned = profile.coins, table.clone(profile.owned)
	local ok, err = pcall(function()
		store:UpdateAsync(keyFor(player), function()
			return { coins = coins, owned = owned }, { player.UserId }
		end)
	end)
	if not ok then
		profile.dirty = true
		warn("[Bloxing] Could not save " .. player.Name .. ": " .. tostring(err))
	end
end

local function load(player: Player)
	local profile: Profile = { coins = Config.STARTING_COINS, owned = {}, canSave = false, dirty = false }
	if storeOk then
		local ok, data
		for attempt = 1, 3 do
			ok, data = pcall(function()
				return store:GetAsync(keyFor(player))
			end)
			if ok or not player.Parent then
				break
			end
			task.wait(attempt)
		end
		profile.canSave = ok
		if ok and type(data) == "table" then
			if type(data.coins) == "number" then
				profile.coins = data.coins
			end
			if type(data.owned) == "table" then
				profile.owned = data.owned
			end
		elseif not ok then
			warn("[Bloxing] Could not load " .. player.Name .. ", so this session will not be saved: " .. tostring(data))
		end
	end
	if player.Parent then
		profiles[player] = profile
		publish(player, profile)
	end
end

function Profiles.owns(player: Player, boxerId: string): boolean
	local boxer = Boxers.get(boxerId)
	local profile = profiles[player]
	if not boxer then
		return false
	end
	return boxer.price == 0 or (profile ~= nil and profile.owned[boxerId] == true)
end

function Profiles.addCoins(player: Player, amount: number)
	local profile = profiles[player]
	if profile then
		profile.coins = profile.coins + amount
		profile.dirty = true
		publish(player, profile)
	end
end

function Profiles.buy(player: Player, boxerId: string): (boolean, string)
	local boxer = Boxers.get(boxerId)
	local profile = profiles[player]
	if not boxer or not profile then
		return false, "That boxer isn't available right now."
	elseif Profiles.owns(player, boxerId) then
		return false, "You already have " .. boxer.name .. "."
	elseif profile.coins < boxer.price then
		return false, "You need " .. (boxer.price - profile.coins) .. " more coins for " .. boxer.name .. "."
	end
	profile.coins = profile.coins - boxer.price
	profile.owned[boxerId] = true
	profile.dirty = true
	publish(player, profile)
	task.spawn(save, player)
	return true, boxer.name .. " is yours."
end

function Profiles.start()
	if not storeOk then
		warn("[Bloxing] Data stores are off, so coins and boxers reset each session. Publish the place to save them.")
	end
	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		save(player)
		profiles[player] = nil
	end)
	game:BindToClose(function()
		local waiting = 0
		for player in profiles do
			waiting = waiting + 1
			task.spawn(function()
				save(player)
				waiting = waiting - 1
			end)
		end
		local deadline = os.clock() + 20
		while waiting > 0 and os.clock() < deadline do
			task.wait()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_SECONDS)
			for player in table.clone(profiles) do
				save(player)
			end
		end
	end)
end

return Profiles

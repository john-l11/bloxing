--!strict

-- Coins and owned boxers. Clients read them from player attributes: Coins and Owns_<boxerId>.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boxers = require(Shared:WaitForChild("Boxers"))
local Config = require(Shared:WaitForChild("Config"))

type Profile = {
	coins: number,
	owned: { [string]: boolean },
	-- Coins earned or spent since the last save. Saves add this to the stored total instead of
	-- replacing it, so two servers saving the same player can't wipe out each other's changes.
	delta: number,
	-- False until the stored data has been read. Boxers can't be bought before then.
	loaded: boolean,
	dirty: boolean,
	saving: boolean,
}

type Saved = {
	coins: number,
	owned: { [string]: boolean },
	-- Ids of the latest Robux purchases already paid out, oldest first.
	receipts: { string },
}

local AUTOSAVE_SECONDS = 120
local SAVE_ATTEMPTS = 3
local RECEIPTS_KEPT = 200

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

local function readSaved(data: any): Saved
	local saved: Saved = { coins = Config.STARTING_COINS, owned = {}, receipts = {} }
	if type(data) == "table" then
		if type(data.coins) == "number" then
			saved.coins = data.coins
		end
		if type(data.owned) == "table" then
			saved.owned = table.clone(data.owned)
		end
		if type(data.receipts) == "table" then
			saved.receipts = table.clone(data.receipts)
		end
	end
	return saved
end

-- Writes this session's changes. A purchase goes into the same write as its receipt id, so its
-- coins are paid exactly once however often Roblox sends the receipt.
-- Returns whether the write worked, and whether the purchase was new.
local function commit(player: Player, profile: Profile, purchase: { id: string, coins: number }?): (boolean, boolean)
	while profile.saving do
		task.wait()
	end
	if not storeOk then
		return false, false
	end
	profile.saving = true
	profile.dirty = false
	local delta = profile.delta
	profile.delta = 0
	local owned = table.clone(profile.owned)

	local ok, result
	local fresh = false
	for attempt = 1, SAVE_ATTEMPTS do
		ok, result = pcall(function()
			local written: Saved
			store:UpdateAsync(keyFor(player), function(data)
				-- Can run more than once per call, so it starts over from the stored data each time.
				written = readSaved(data)
				written.coins = math.max(0, written.coins + delta)
				for id in owned do
					written.owned[id] = true
				end
				fresh = purchase ~= nil and table.find(written.receipts, purchase.id) == nil
				if purchase and fresh then
					written.coins = written.coins + purchase.coins
					table.insert(written.receipts, purchase.id)
					while #written.receipts > RECEIPTS_KEPT do
						table.remove(written.receipts, 1)
					end
				end
				return written, { player.UserId }
			end)
			return written
		end)
		if ok then
			break
		end
		task.wait(attempt)
	end

	if ok then
		local written = result :: Saved
		profile.coins = math.max(0, written.coins + profile.delta)
		for id in written.owned do
			profile.owned[id] = true
		end
		profile.loaded = true
		if player.Parent then
			publish(player, profile)
		end
	else
		profile.delta = profile.delta + delta
		profile.dirty = true
		warn("[Bloxing] Could not save " .. player.Name .. ": " .. tostring(result))
	end
	profile.saving = false
	return ok, ok and fresh
end

local function save(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	-- Wait out a save already running, so a server that is closing doesn't cut it off.
	while profile.saving do
		task.wait()
	end
	if profile.dirty then
		commit(player, profile)
	end
end

local function load(player: Player)
	local profile: Profile = {
		coins = Config.STARTING_COINS,
		owned = {},
		delta = 0,
		loaded = not storeOk,
		dirty = false,
		saving = false,
	}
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
		if ok then
			local saved = readSaved(data)
			profile.coins = saved.coins
			profile.owned = saved.owned
			profile.loaded = true
		else
			-- The next save that works also reads the stored data, so keep trying in autosave.
			profile.dirty = true
			-- Studio can't read data stores unless API access is on. Keep the shop testable there.
			profile.loaded = RunService:IsStudio()
			warn("[Bloxing] Could not load " .. player.Name .. ": " .. tostring(data))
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
		profile.delta = profile.delta + amount
		profile.dirty = true
		publish(player, profile)
	end
end

function Profiles.buy(player: Player, boxerId: string): (boolean, string)
	local boxer = Boxers.get(boxerId)
	local profile = profiles[player]
	if not boxer or not profile then
		return false, "That boxer isn't available right now."
	elseif not profile.loaded then
		return false, "Your saved coins haven't loaded yet. Try again in a minute."
	elseif Profiles.owns(player, boxerId) then
		return false, "You already have " .. boxer.name .. "."
	elseif profile.coins < boxer.price then
		return false, "You need " .. (boxer.price - profile.coins) .. " more coins for " .. boxer.name .. "."
	end
	profile.coins = profile.coins - boxer.price
	profile.delta = profile.delta - boxer.price
	profile.owned[boxerId] = true
	profile.dirty = true
	publish(player, profile)
	task.spawn(save, player)
	return true, boxer.name .. " is yours."
end

-- Pays out a Robux purchase. Only returns true once the coins are safely stored, because Roblox
-- never sends a receipt again after it is accepted. The second value is false for a repeat.
function Profiles.grantPurchase(player: Player, purchaseId: string, coins: number): (boolean, boolean)
	-- Receipts can arrive before the profile does.
	while player.Parent and not profiles[player] do
		task.wait()
	end
	local profile = profiles[player]
	if not profile then
		return false, false
	end
	return commit(player, profile, { id = purchaseId, coins = coins })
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

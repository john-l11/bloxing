--!strict

-- Coins, owned boxers and gear, what is equipped, and changed controls. Clients read them from player
-- attributes: Coins, Owns_<id>, Equipped_<slot> and Controls.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boxers = require(Shared:WaitForChild("Boxers"))
local Config = require(Shared:WaitForChild("Config"))
local Controls = require(Shared:WaitForChild("Controls"))
local Gear = require(Shared:WaitForChild("Gear"))

type Profile = {
	coins: number,
	-- Boxers and gear, by id.
	owned: { [string]: boolean },
	-- What was worn last, by slot.
	equipped: { [string]: string },
	equippedChanged: boolean,
	-- Only the tabs that aren't the defaults. See Controls.
	controls: Controls.Layout,
	controlsChanged: boolean,
	-- Coins earned or spent since the last save. Saves add this to the stored total instead of
	-- replacing it, so two servers saving the same player can't wipe out each other's changes.
	delta: number,
	-- False until the stored data has been read. Nothing can be bought before then.
	loaded: boolean,
	dirty: boolean,
	saving: boolean,
}

type Saved = {
	coins: number,
	owned: { [string]: boolean },
	equipped: { [string]: string },
	controls: Controls.Layout,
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
	for _, item in Gear.list() do
		player:SetAttribute("Owns_" .. item.id, profile.owned[item.id] == true)
	end
	for _, slot in Gear.SLOTS do
		player:SetAttribute("Equipped_" .. slot, profile.equipped[slot] or "")
	end
	player:SetAttribute("Controls", HttpService:JSONEncode(profile.controls))
end

local function readSaved(data: any): Saved
	local saved: Saved = { coins = Config.STARTING_COINS, owned = {}, equipped = {}, controls = {}, receipts = {} }
	if type(data) == "table" then
		if type(data.coins) == "number" then
			saved.coins = data.coins
		end
		if type(data.owned) == "table" then
			saved.owned = table.clone(data.owned)
		end
		if type(data.equipped) == "table" then
			saved.equipped = table.clone(data.equipped)
		end
		saved.controls = Controls.check(data.controls)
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
	local equipped = if profile.equippedChanged then table.clone(profile.equipped) else nil
	profile.equippedChanged = false
	local controls = if profile.controlsChanged then profile.controls else nil
	profile.controlsChanged = false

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
				if equipped then
					written.equipped = equipped
				end
				if controls then
					written.controls = controls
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
		if not profile.equippedChanged then
			profile.equipped = written.equipped
		end
		if not profile.controlsChanged then
			profile.controls = written.controls
		end
		profile.loaded = true
		if player.Parent then
			publish(player, profile)
		end
	else
		profile.delta = profile.delta + delta
		profile.equippedChanged = profile.equippedChanged or equipped ~= nil
		profile.controlsChanged = profile.controlsChanged or controls ~= nil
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
		equipped = {},
		equippedChanged = false,
		controls = {},
		controlsChanged = false,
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
			profile.equipped = saved.equipped
			profile.controls = saved.controls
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

-- Anything the shop sells.
local function product(id: string): { name: string, price: number }?
	return (Boxers.get(id) or Gear.get(id)) :: any
end

function Profiles.owns(player: Player, id: string): boolean
	local item = product(id)
	local profile = profiles[player]
	if not item then
		return false
	end
	return item.price == 0 or (profile ~= nil and profile.owned[id] == true)
end

function Profiles.equipped(player: Player): { [string]: string }
	local out = {}
	local profile = profiles[player]
	if profile then
		for _, slot in Gear.SLOTS do
			local item = Gear.get(profile.equipped[slot])
			if item and item.slot == slot and Profiles.owns(player, item.id) then
				out[slot] = item.id
			end
		end
	end
	return out
end

function Profiles.equip(player: Player, gear: { [string]: string })
	local profile = profiles[player]
	if profile and (profile.equipped.gloves ~= gear.gloves or profile.equipped.shoes ~= gear.shoes) then
		profile.equipped = table.clone(gear)
		profile.equippedChanged = true
		profile.dirty = true
		publish(player, profile)
	end
end

-- Takes a layout that passed Controls.check. Returns false while the profile is still loading.
function Profiles.setControls(player: Player, layout: Controls.Layout): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	-- Always a new table, so a save that is running keeps what it started with.
	profile.controls = Controls.changes(layout)
	profile.controlsChanged = true
	profile.dirty = true
	publish(player, profile)
	return true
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

function Profiles.buy(player: Player, id: string): (boolean, string)
	local item = product(id)
	local profile = profiles[player]
	if not item or not profile then
		return false, "That isn't available right now."
	elseif not profile.loaded then
		return false, "Your saved coins haven't loaded yet. Try again in a minute."
	elseif Profiles.owns(player, id) then
		return false, "You already have " .. item.name .. "."
	elseif profile.coins < item.price then
		return false, "You need " .. (item.price - profile.coins) .. " more coins for " .. item.name .. "."
	end
	profile.coins = profile.coins - item.price
	profile.delta = profile.delta - item.price
	profile.owned[id] = true
	profile.dirty = true
	publish(player, profile)
	task.spawn(save, player)
	return true, "Unlocked " .. item.name .. "."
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

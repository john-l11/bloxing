--!strict

-- Runs the lobby: the queue, friendly invites, the shop, and which match each player is in.
-- Every match gets its own ring, so any number of fights and training sessions can overlap.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local Arena = require(script.Parent:WaitForChild("Arena"))
local Lobby = require(script.Parent:WaitForChild("Lobby"))
local MatchService = require(script.Parent:WaitForChild("MatchService"))
local Profiles = require(script.Parent:WaitForChild("Profiles"))
local Ring = require(script.Parent:WaitForChild("Ring"))

type Remotes = {
	CombatInput: RemoteEvent,
	SelectBoxer: RemoteEvent,
	GetUpPress: RemoteEvent,
	Snapshot: RemoteEvent,
	Hit: RemoteEvent,
	LobbyAction: RemoteEvent,
	LobbyState: RemoteEvent,
	OpenPanel: RemoteEvent,
	Notice: RemoteEvent,
}

type Slot = {
	kind: string,
	origin: Vector3,
	aiId: number,
	busy: boolean,
}

-- Two players who both have to say yes. Used by the queue and by friendly invites.
type Offer = {
	kind: string,
	players: { Player },
	accepted: { [Player]: boolean },
	expires: number,
}

local Director = {}

local SLOT_SPACING = 300
local SLOT_ROW = { arena = -1200, gym = -1700 }
local INVITE_COOLDOWN = 4

local remotes: Remotes
local lobby: Lobby.Built
local slots: { Slot } = {}
local matches: { [Player]: any } = {}
local running: { [any]: boolean } = {}
local offers: { [Player]: Offer } = {}
-- In the order they stepped in.
local queue: { Player } = {}
-- Turned down a fight. They have to step out of the queue area before they are matched again.
local sittingOut: { [Player]: boolean } = {}
local inviteAfter: { [Player]: number } = {}

local function acquire(kind: string): Slot
	local count = 0
	for _, slot in slots do
		if slot.kind == kind then
			if not slot.busy then
				slot.busy = true
				return slot
			end
			count = count + 1
		end
	end
	local slot: Slot = {
		kind = kind,
		origin = Vector3.new(count * SLOT_SPACING, 0, SLOT_ROW[kind]),
		-- Studio test players use small negative ids, so stay well clear of them.
		aiId = -1000 - #slots,
		busy = true,
	}
	table.insert(slots, slot)
	for _, model in { if kind == "gym" then Arena.buildGym() else Arena.build(), Ring.build() } do
		model:TranslateBy(slot.origin)
		model.Parent = workspace
	end
	return slot
end

local function notify(player: Player, message: string)
	if player.Parent then
		remotes.Notice:FireClient(player, message)
	end
end

local function free(player: Player): boolean
	return player.Parent ~= nil and matches[player] == nil and offers[player] == nil
end

local function refresh()
	for _, player in Players:GetPlayers() do
		player:SetAttribute("Status", if matches[player] then "fighting" elseif offers[player] then "deciding" else "free")
		local offer = offers[player]
		local offerSnap: Types.OfferSnap? = nil
		if offer then
			local other = if offer.players[1] == player then offer.players[2] else offer.players[1]
			offerSnap = {
				kind = offer.kind,
				otherName = other.DisplayName,
				expires = offer.expires,
				accepted = offer.accepted[player] == true,
				otherAccepted = offer.accepted[other] == true,
			}
		end
		local state: Types.LobbySnap = {
			queued = table.find(queue, player) ~= nil and matches[player] == nil,
			queueCount = #queue,
			offer = offerSnap,
		}
		remotes.LobbyState:FireClient(player, state)
	end
	lobby.setQueueText(
		if #queue == 0 then "Step in to find a fight" elseif #queue == 1 then "1 boxer waiting" else #queue .. " boxers waiting"
	)
end

local function leaveQueue(player: Player)
	local index = table.find(queue, player)
	if index then
		table.remove(queue, index)
	end
end

local function sendHome(player: Player)
	if not player.Parent then
		return
	end
	-- No snapshot means no match: the client goes back to its lobby screens.
	remotes.Snapshot:FireClient(player, nil)
	pcall(function()
		player:LoadCharacterAsync()
	end)
end

-- Whoever quits earns nothing at all, so resetting is never a quick way to coins.
local function pay(match: any, winnerId: number, draw: boolean, quitterId: number?): { [number]: Types.RewardSnap }
	local paid: { [number]: Types.RewardSnap } = {}
	local rates = Config.REWARDS[match.mode]
	if rates then
		local multiplier = if match.mode == "cpu" then Config.LEVEL_REWARDS[match.lock:level().id] else 1
		local bonus = Config.HIT_BONUS
		for _, player in match.players do
			if player.UserId == quitterId then
				paid[player.UserId] = { base = 0, counters = 0, punishes = 0, total = 0 }
			elseif player.Parent then
				local amount = if not draw and winnerId == player.UserId then rates.win else rates.loss
				local base = math.floor(amount * multiplier + 0.5)
				local counters, punishes = 0, 0
				local fighter = match:fighterById(player.UserId)
				if rates.hitBonus and fighter then
					counters = math.min(fighter.counters, bonus.counter.max)
					punishes = math.min(fighter.punishes, bonus.punish.max)
				end
				local total = base + counters * bonus.counter.coins + punishes * bonus.punish.coins
				Profiles.addCoins(player, total)
				paid[player.UserId] = { base = base, counters = counters, punishes = punishes, total = total }
			end
		end
	end
	return paid
end

local function startMatch(mode: string, players: { Player })
	local slot = acquire(if mode == "training" then "gym" else "arena")
	local match
	match = MatchService.new({ Snapshot = remotes.Snapshot, Hit = remotes.Hit }, {
		mode = mode,
		players = players,
		origin = slot.origin,
		aiId = slot.aiId,
		-- Training is where players try boxers and gear before buying them.
		canUse = function(player: Player, id: string): boolean
			return mode == "training" or Profiles.owns(player, id)
		end,
		equipped = Profiles.equipped,
		equip = Profiles.equip,
		onResult = function(winnerId: number, draw: boolean, quitterId: number?)
			return pay(match, winnerId, draw, quitterId)
		end,
		onClosed = function(notice: string?)
			running[match] = nil
			slot.busy = false
			for _, player in players do
				if matches[player] == match then
					matches[player] = nil
					task.spawn(sendHome, player)
					if notice then
						notify(player, notice)
					end
				end
			end
			refresh()
		end,
	})
	running[match] = true
	for _, player in players do
		matches[player] = match
		leaveQueue(player)
	end
	match:broadcast()
	refresh()
end

local function cancelOffer(offer: Offer, notice: (Player) -> string?)
	for _, player in offer.players do
		if offers[player] == offer then
			offers[player] = nil
			local message = notice(player)
			if message then
				notify(player, message)
			end
		end
	end
	refresh()
end

local function makeOffer(kind: string, a: Player, b: Player, seconds: number, accepted: { [Player]: boolean })
	local offer: Offer = {
		kind = kind,
		players = { a, b },
		accepted = accepted,
		expires = workspace:GetServerTimeNow() + seconds,
	}
	offers[a] = offer
	offers[b] = offer
	refresh()
end

local function decline(player: Player)
	local offer = offers[player]
	if not offer then
		return
	end
	if offer.kind == "queue" then
		sittingOut[player] = true
		leaveQueue(player)
	end
	cancelOffer(offer, function(other)
		if other == player then
			return nil
		elseif offer.kind == "queue" then
			return player.DisplayName .. " passed. You're still in the queue."
		end
		return player.DisplayName .. " can't fight right now."
	end)
end

local function accept(player: Player)
	local offer = offers[player]
	if not offer then
		return
	end
	offer.accepted[player] = true
	for _, other in offer.players do
		if not offer.accepted[other] then
			refresh()
			return
		end
	end
	for _, other in offer.players do
		offers[other] = nil
	end
	startMatch(offer.kind, offer.players)
end

local function invite(player: Player, userId: any)
	if type(userId) ~= "number" or not free(player) then
		return
	end
	local target = Players:GetPlayerByUserId(userId)
	if not target or target == player then
		return
	end
	local now = os.clock()
	if now < (inviteAfter[player] or 0) then
		notify(player, "Wait a moment before sending another invite.")
		return
	end
	if not free(target) then
		notify(player, target.DisplayName .. " is busy.")
		return
	end
	inviteAfter[player] = now + INVITE_COOLDOWN
	makeOffer("friendly", player, target, Config.INVITE_SECONDS, { [player] = true })
end

local function insideQueue(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local offset = root.Position - lobby.queueCenter
	return Vector3.new(offset.X, 0, offset.Z).Magnitude <= lobby.queueRadius and math.abs(offset.Y) < 20
end

local function pollQueue()
	local changed = false
	for _, player in Players:GetPlayers() do
		local inside = matches[player] == nil and insideQueue(player)
		local index = table.find(queue, player)
		if not inside then
			sittingOut[player] = nil
			if index then
				table.remove(queue, index)
				changed = true
				local offer = offers[player]
				if offer and offer.kind == "queue" then
					decline(player)
				end
			end
		elseif not index and not sittingOut[player] then
			table.insert(queue, player)
			changed = true
		end
	end

	local ready: { Player } = {}
	for _, player in queue do
		if free(player) then
			table.insert(ready, player)
		end
	end
	for index = 1, #ready - 1, 2 do
		makeOffer("queue", ready[index], ready[index + 1], Config.QUEUE_ACCEPT_SECONDS, {})
	end

	local now = workspace:GetServerTimeNow()
	local expired: { [Offer]: boolean } = {}
	for _, offer in offers do
		if now > offer.expires then
			expired[offer] = true
		end
	end
	for offer in expired do
		for _, player in offer.players do
			if offer.kind == "queue" and not offer.accepted[player] then
				sittingOut[player] = true
				leaveQueue(player)
			end
		end
		cancelOffer(offer, function(player)
			if offer.accepted[player] then
				return "No answer from the other player."
			end
			return if offer.kind == "queue" then "You missed the fight. Step out and back in to queue again." else nil
		end)
	end
	if changed then
		refresh()
	end
end

local function onLobbyAction(player: Player, action: any, value: any)
	local match = matches[player]
	if match then
		if action == "leave" then
			match:onLeave()
		elseif action == "dummy" or action == "reset" or action == "boxer" then
			match:onTraining(action, value)
		end
		return
	end
	if action == "invite" then
		invite(player, value)
	elseif action == "accept" then
		accept(player)
	elseif action == "decline" then
		decline(player)
	elseif action == "buy" and type(value) == "string" then
		local _, message = Profiles.buy(player, value)
		notify(player, message)
	end
end

function Director.start(given: Remotes)
	remotes = given
	lobby = Lobby.build()
	-- Build the first of each now, so nobody waits on it later.
	acquire("arena").busy = false
	acquire("gym").busy = false

	for name, prompt in lobby.prompts do
		prompt.Triggered:Connect(function(player)
			if not free(player) then
				return
			end
			if name == "cpu" or name == "training" then
				startMatch(name, { player })
			else
				remotes.OpenPanel:FireClient(player, name)
			end
		end)
	end

	remotes.LobbyAction.OnServerEvent:Connect(onLobbyAction)
	remotes.SelectBoxer.OnServerEvent:Connect(function(player, boxerId, gloves, shoes, level)
		local match = matches[player]
		if match and type(boxerId) == "string" then
			match:onSelect(player, boxerId, { gloves = gloves, shoes = shoes }, level)
		end
	end)
	remotes.CombatInput.OnServerEvent:Connect(function(player, payload)
		local match = matches[player]
		if match then
			match:onInput(player, payload)
		end
	end)
	remotes.GetUpPress.OnServerEvent:Connect(function(player)
		local match = matches[player]
		if match then
			match:onGetUp(player)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		leaveQueue(player)
		sittingOut[player] = nil
		inviteAfter[player] = nil
		local offer = offers[player]
		if offer then
			cancelOffer(offer, function(other)
				return if other == player then nil else player.DisplayName .. " left."
			end)
		end
		local match = matches[player]
		if match then
			matches[player] = nil
			match:playerRemoving(player)
		end
		refresh()
	end)
	Players.PlayerAdded:Connect(refresh)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		for match in table.clone(running) do
			match:heartbeat(dt)
		end
		acc = acc + dt
		if acc >= 0.25 then
			acc = 0
			pollQueue()
		end
	end)
	refresh()
	print("[Bloxing] Lobby is open")
end

return Director

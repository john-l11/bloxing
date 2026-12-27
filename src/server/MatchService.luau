--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boxers = require(Shared:WaitForChild("Boxers"))
local Config = require(Shared:WaitForChild("Config"))
local Gear = require(Shared:WaitForChild("Gear"))
local Types = require(Shared:WaitForChild("Types"))

local Combat = require(script.Parent:WaitForChild("Combat"))
local DifficultyLock = require(script.Parent:WaitForChild("DifficultyLock"))
local FighterAI = require(script.Parent:WaitForChild("FighterAI"))
local MoveCheck = require(script.Parent:WaitForChild("MoveCheck"))
local Ring = require(script.Parent:WaitForChild("Ring"))

type FighterSnap = Types.FighterSnap
type Snapshot = Types.Snapshot
type Input = Combat.Input
type AnimSet = {
	idle: AnimationTrack,
	walk: AnimationTrack,
}

type GetUp = {
	userId: number,
	startTime: number,
	duration: number,
	center: number,
	half: number,
	isAI: boolean,
	chance: number,
	resolved: boolean,
}

type Result = {
	winner: Combat.Fighter?,
	reason: string,
	draw: boolean,
}

type Remotes = {
	Snapshot: RemoteEvent,
	Hit: RemoteEvent,
}

-- One match in one ring. The Director creates it, feeds it input and heartbeats, and is told when it ends.
export type Options = {
	mode: string, -- "queue", "friendly", "cpu" or "training"
	players: { Player },
	origin: Vector3,
	aiId: number, -- Unique per ring. Clients find fighters by id.
	-- Takes a boxer id or a gear id.
	canUse: (Player, string) -> boolean,
	-- Gear ids by slot: what the player wore last, and a new choice to remember.
	equipped: (Player) -> { [string]: string },
	equip: (Player, { [string]: string }) -> (),
	-- Pays out and returns what each player earned. quitterId is whoever gave the fight up, if anyone did.
	onResult: (winnerId: number, draw: boolean, quitterId: number?) -> { [number]: Types.RewardSnap },
	onClosed: (notice: string?) -> (),
}

local DUMMY_MODES = { stand = true, guard = true, guardlow = true, afterhit = true, jab = true, cpu = true }

-- What a client may ask for.
local ATTACKS = { jab = true, cross = true, hook = true, lowJab = true, lowCross = true, step = true }

-- Frame meter letters. See Types.MeterSnap.
local METER_CODE = {
	idle = "i",
	windup = "s",
	active = "a",
	recover = "r",
	hitstun = "h",
	blockstun = "b",
	block = "g",
}

-- Frames a press is remembered while it can't come out yet, so the next punch can be pressed early.
-- The longest wait a player can use is the free jab after countering with Ironjaw's or Matchstick's hook:
-- pressed the moment the hook lands, it comes out 25 frames later. Combos wait 21 at most.
local PRESS_MEMORY = 25

local EMPTY_INPUT: Input = {
	attack = nil,
	block = false,
	stepDir = Vector3.zero,
}

local MatchService = {}
MatchService.__index = MatchService

local function flatLook(pos: Vector3, target: Vector3): CFrame
	local flat = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
	if flat.Magnitude < 0.05 then
		return CFrame.new(pos)
	end
	return CFrame.lookAt(pos, pos + flat)
end

-- Removes everything prepare() adds. The AI is cloned from a prepared fighter, so it needs this too.
local function strip(model: Model)
	for _, descendant in model:GetDescendants() do
		local name = descendant.Name
		if name == "BoxerTint" or name == "BoxerName" then
			descendant:Destroy()
		end
	end
	Gear.undress(model)
	model:SetAttribute("BoxerUserId", nil)
	model:SetAttribute("BoxerId", nil)
end

local function prepare(model: Model, boxer: Boxers.Boxer, userId: number)
	strip(model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:WaitForChild("HumanoidRootPart") :: BasePart
	if humanoid then
		humanoid.AutoRotate = false
		humanoid.WalkSpeed = boxer.walkSpeed
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
		humanoid.PlatformStand = false
		humanoid.BreakJointsOnDeath = false
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	end
	model:SetAttribute("BoxerUserId", userId)
	model:SetAttribute("BoxerId", boxer.id)

	Gear.dress(model, boxer)

	local highlight = Instance.new("Highlight")
	highlight.Name = "BoxerTint"
	highlight.FillColor = boxer.color
	highlight.OutlineColor = boxer.color
	highlight.FillTransparency = 0.85
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.OutlineTransparency = 0.15
	highlight.Parent = model

	local bill = Instance.new("BillboardGui")
	bill.Name = "BoxerName"
	bill.Size = UDim2.fromOffset(160, 24)
	bill.StudsOffset = Vector3.new(0, 3.4, 0)
	bill.AlwaysOnTop = true
	bill.Parent = root
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 16
	label.TextColor3 = Color3.fromRGB(245, 240, 230)
	label.TextStrokeTransparency = 0.45
	label.Text = boxer.name
	label.Parent = bill
end

local function loadAnims(humanoid: Humanoid): AnimSet?
	local ok, result = pcall(function()
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if not animator then
			animator = Instance.new("Animator")
			animator.Parent = humanoid
		end
		local function track(id: string): AnimationTrack
			local anim = Instance.new("Animation")
			anim.AnimationId = id
			return (animator :: Animator):LoadAnimation(anim)
		end
		local idle = track("rbxassetid://507766666")
		local walk = track("rbxassetid://507777826")
		idle.Looped = true
		walk.Looped = true
		idle.Priority = Enum.AnimationPriority.Idle
		walk.Priority = Enum.AnimationPriority.Movement
		idle:Play()
		return { idle = idle, walk = walk }
	end)
	if ok then
		return result
	end
	return nil
end

local function waitForCharacter(player: Player): Model?
	local found: Model? = nil
	local conn = player.CharacterAdded:Connect(function(model)
		found = model
	end)
	-- Errors if the player leaves while loading.
	local loaded = pcall(function()
		player:LoadCharacterAsync()
	end)
	if not loaded or not player.Parent then
		conn:Disconnect()
		return nil
	end
	local waited = 0
	while not found and waited < 8 do
		waited = waited + task.wait(0.1)
	end
	conn:Disconnect()
	if not found then
		return nil
	end
	found:WaitForChild("HumanoidRootPart", 5)
	return found
end

function MatchService.new(remotes: Remotes, options: Options)
	local self = setmetatable({}, MatchService)
	self.remotes = remotes
	self.options = options
	self.mode = options.mode
	self.players = table.clone(options.players)
	self.origin = options.origin
	self.closed = false
	self.phase = "select"
	self.selectUntil = if #options.players > 1 then os.clock() + Config.SELECT_SECONDS else math.huge
	self.fighters = {} :: { Combat.Fighter }
	self.picks = {} :: { [number]: string }
	self.gear = {} :: { [number]: { [string]: string } }
	-- The CPU's difficulty. Can't change once the fight begins.
	self.lock = DifficultyLock.new(options.mode)
	self.inputs = {} :: { [number]: Input }
	-- Where each player's boxer really is. Empty in training, where there is nobody to cheat.
	self.tracks = {} :: { [number]: MoveCheck.Track }
	-- Frames until each player's saved press is forgotten.
	self.pressLeft = {} :: { [number]: number }
	self.anims = {} :: { [number]: AnimSet }
	self.timeLeft = Config.ROUND_SECONDS
	self.intro = 0
	self.frameAccum = 0
	self.snapshotAccum = 0
	self.result = nil :: Result?
	self.rewards = {} :: { [number]: Types.RewardSnap }
	self.resultUntil = 0
	self.getUp = nil :: GetUp?
	self.exchange = nil :: Combat.HitEvent?
	self.exchangeUntil = 0
	self.message = ""
	self.messageUntil = 0
	self.lastAttackerId = 0
	self.combo = nil :: Types.ComboSnap?
	self.comboUntil = 0
	self.bestCombo = 0
	self.dummy = "stand"
	self.dummyHitAt = -math.huge
	self.meter = {} :: { [number]: { string } }
	self.meterQuiet = 0
	return self
end

function MatchService:spawnCFrame(index: number): CFrame
	return CFrame.new(self.origin) * Ring.spawnCFrame(index)
end

function MatchService:fighterById(userId: number): Combat.Fighter?
	for _, fighter in self.fighters do
		if fighter.userId == userId then
			return fighter
		end
	end
	return nil
end

function MatchService:other(fighter: Combat.Fighter): Combat.Fighter?
	for _, other in self.fighters do
		if other ~= fighter then
			return other
		end
	end
	return nil
end

function MatchService:broadcast()
	for _, player in self.players do
		if player.Parent then
			self.remotes.Snapshot:FireClient(player, self:build(player))
		end
	end
end

function MatchService:snapFighter(fighter: Combat.Fighter): FighterSnap
	local move = fighter.move
	return {
		userId = fighter.userId,
		name = fighter.displayName,
		boxerId = fighter.boxer.id,
		gloves = fighter.boxer.gloves or "",
		shoes = fighter.boxer.shoes or "",
		stamina = fighter.stamina,
		greyStamina = fighter.greyStamina,
		maxStamina = fighter.boxer.maxStamina,
		hitsLanded = fighter.hitsLanded,
		hitsTaken = fighter.hitsTaken,
		state = fighter.state,
		moveId = fighter.moveId,
		frame = fighter.frame,
		phaseFrames = Boxers.phaseFrames(fighter.state, move, fighter.stunFrames),
		serial = fighter.serial,
		stepX = fighter.stepDir.X,
		stepZ = fighter.stepDir.Z,
		knockdowns = fighter.knockdowns,
		guardLow = fighter.guardLow,
	}
end

function MatchService:build(player: Player): Snapshot
	local you: Combat.Fighter? = nil
	local opponent: Combat.Fighter? = nil
	for _, fighter in self.fighters do
		if fighter.userId == player.UserId then
			you = fighter
		else
			opponent = fighter
		end
	end

	local getUp = nil
	if self.getUp and not self.getUp.resolved then
		getUp = {
			userId = self.getUp.userId,
			startTime = self.getUp.startTime,
			duration = self.getUp.duration,
			center = self.getUp.center,
			half = self.getUp.half,
		}
	end

	local exchange = nil
	if self.exchange and os.clock() < self.exchangeUntil then
		exchange = self.exchange
	end

	local result = nil
	if self.phase == "end" and self.result then
		local winner = self.result.winner
		result = {
			winnerId = if winner then winner.userId else 0,
			winnerName = if winner then winner.displayName else "Draw",
			reason = self.result.reason,
			draw = self.result.draw,
			yourHits = if you then you.hitsLanded else 0,
			oppHits = if opponent then opponent.hitsLanded else 0,
			yourStamina = if you then you.stamina else 0,
			oppStamina = if opponent then opponent.stamina else 0,
			yourName = if you then you.displayName else player.DisplayName,
			oppName = if opponent then opponent.displayName else "Opponent",
			reward = self.rewards[player.UserId],
		}
	end

	local fighters: { FighterSnap } = {}
	for _, fighter in self.fighters do
		table.insert(fighters, self:snapFighter(fighter))
	end

	local opponentReady = false
	for _, other in self.players do
		if other ~= player and self.picks[other.UserId] ~= nil then
			opponentReady = true
		end
	end

	local meter = nil
	if self.mode == "training" and you and opponent then
		meter = {
			you = table.concat(self.meter[you.userId] or {}),
			opponent = table.concat(self.meter[opponent.userId] or {}),
		}
	end

	return {
		phase = self.phase,
		mode = self.mode,
		level = if self.mode == "cpu" then self.lock:level().name else "",
		origin = self.origin,
		selectLeft = if self.phase == "select" and self.selectUntil < math.huge
			then math.max(0, self.selectUntil - os.clock())
			else 0,
		serverTime = workspace:GetServerTimeNow(),
		timeLeft = math.max(0, self.timeLeft),
		message = if os.clock() <= self.messageUntil then self.message else "",
		you = if you then self:snapFighter(you) else nil,
		opponent = if opponent then self:snapFighter(opponent) else nil,
		fighters = fighters,
		picked = self.picks[player.UserId] or "",
		waiting = self.phase == "select" and self.picks[player.UserId] ~= nil,
		opponentReady = opponentReady,
		players = #self.players,
		getUp = getUp,
		exchange = exchange,
		result = result,
		combo = if self.combo and os.clock() < self.comboUntil then self.combo else nil,
		meter = meter,
		dummy = self.dummy,
		bestCombo = self.bestCombo,
	}
end

function MatchService:finish(winner: Combat.Fighter?, reason: string, draw: boolean, quitterId: number?)
	if self.phase == "end" then
		return
	end
	self.phase = "end"
	self.getUp = nil
	self.message = ""
	self.result = {
		winner = winner,
		reason = reason,
		draw = draw,
	}
	self.rewards = self.options.onResult(if winner then winner.userId else 0, draw, quitterId)
	self.resultUntil = os.clock() + Config.RESULT_SECONDS
	for _, fighter in self.fighters do
		if fighter.humanoid.Parent then
			-- A knocked out fighter stays on the canvas.
			fighter.humanoid.PlatformStand = fighter.state == "down"
			fighter.humanoid.WalkSpeed = 0
		end
	end
	local winnerName = if winner then winner.displayName else "nobody"
	print("[Bloxing] " .. reason .. " — " .. winnerName)
	self:broadcast()
end

function MatchService:removeAI()
	for _, fighter in self.fighters do
		if fighter.isAI and fighter.model.Parent then
			fighter.model:Destroy()
		end
	end
end

-- Ends the match for good. The Director sends the players back to the lobby.
function MatchService:close(notice: string?)
	if self.closed then
		return
	end
	self.closed = true
	self:removeAI()
	self.fighters = {}
	self.options.onClosed(notice)
end

function MatchService:makeAI(template: Model, boxer: Boxers.Boxer): Combat.Fighter?
	template.Archivable = true
	local model = template:Clone()
	model.Name = boxer.name
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Script") or descendant:IsA("LocalScript") then
			descendant:Destroy()
		end
	end
	model.Parent = workspace
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		model:Destroy()
		return nil
	end
	pcall(function()
		root:SetNetworkOwner(nil)
	end)
	local aiId = self.options.aiId
	prepare(model, boxer, aiId)
	model:PivotTo(self:spawnCFrame(2))
	local anims = loadAnims(humanoid)
	if anims then
		self.anims[aiId] = anims
	end
	local fighter = Combat.newFighter(model, boxer, aiId, if self.mode == "training" then "Dummy" else boxer.name, true)
	fighter.level = self.lock:level()
	return fighter
end

function MatchService:rivalFor(boxerId: string): Boxers.Boxer
	if self.mode == "training" then
		-- Grey gloves, so the dummy never looks like your own boxer.
		local dummy = table.clone(Boxers.get(Config.DEFAULT_BOXER) :: Boxers.Boxer)
		dummy.color = Color3.fromRGB(120, 122, 130)
		return dummy
	end
	local rivals = {}
	for _, boxer in Boxers.list() do
		if boxer.id ~= boxerId then
			table.insert(rivals, boxer)
		end
	end
	return rivals[math.random(#rivals)]
end

function MatchService:start()
	if self.phase ~= "select" or self.closed then
		return
	end
	self.phase = "starting"
	self.lock:close()
	self.message = "Walking out"
	self.messageUntil = os.clock() + 6
	self:broadcast()

	-- Fresh characters every time, so nothing carries over from the lobby or the last round.
	local spawned: { Combat.Fighter } = {}
	for index, player in self.players do
		local gear = self.gear[player.UserId] or {}
		local boxer = Gear.build(self.picks[player.UserId] or "", gear.gloves, gear.shoes)
		local character = waitForCharacter(player)
		if self.closed then
			return
		end
		if not boxer or not character then
			self:close("The match was called off.")
			return
		end
		prepare(character, boxer, player.UserId)
		character:PivotTo(self:spawnCFrame(index))
		table.insert(spawned, Combat.newFighter(character, boxer, player.UserId, player.DisplayName, false))
	end

	if #self.players == 1 then
		local ai = self:makeAI(spawned[1].model, self:rivalFor(spawned[1].boxer.id))
		if ai then
			table.insert(spawned, ai)
		end
	end
	self.fighters = spawned

	-- Loading yields, so someone may have left since they were spawned.
	local everyoneHere = #spawned == 2
	for _, player in self.players do
		if not player.Parent then
			everyoneHere = false
		end
	end
	if not everyoneHere then
		self:close("The other player left.")
		return
	end
	for index, fighter in spawned do
		self:clearAttack(fighter)
		if self.mode ~= "training" and not fighter.isAI then
			self.tracks[fighter.userId] = MoveCheck.new(self:spawnCFrame(index).Position)
		end
	end

	self.timeLeft = Config.ROUND_SECONDS
	self.frameAccum = 0
	self.intro = Config.INTRO_SECONDS
	self.phase = "intro"
	self.message = if self.mode == "training" then "TRAINING" else "FIGHT"
	self.messageUntil = os.clock() + Config.INTRO_SECONDS
	self.exchange = nil
	self.getUp = nil
	self.combo = nil
	self.meter = {}
	print("[Bloxing] " .. self.mode .. ": " .. spawned[1].displayName .. " vs " .. spawned[2].displayName)
	self:broadcast()
end

function MatchService:clearAttack(fighter: Combat.Fighter)
	local input = self.inputs[fighter.userId]
	if input then
		input.attack = nil
	end
end

-- Call on every frame of the fight. started is whether a move came out on it.
function MatchService:agePress(fighter: Combat.Fighter, started: boolean)
	local left = (self.pressLeft[fighter.userId] or 0) - 1
	self.pressLeft[fighter.userId] = left
	if started or left <= 0 then
		self:clearAttack(fighter)
	end
end

function MatchService:onSelect(player: Player, boxerId: string, wanted: { [string]: any }, level: any)
	if self.phase ~= "select" or not Boxers.get(boxerId) or not self.options.canUse(player, boxerId) then
		return
	end
	local gear: { [string]: string } = {}
	for _, slot in Gear.SLOTS do
		local id = wanted[slot]
		local item = if type(id) == "string" then Gear.get(id) else nil
		if item and item.slot == slot and self.options.canUse(player, item.id) then
			gear[slot] = item.id
		end
	end
	self.picks[player.UserId] = boxerId
	self.gear[player.UserId] = gear
	self.lock:choose(level)
	-- Training can be borrowed gear, so it isn't remembered.
	if self.mode ~= "training" then
		self.options.equip(player, gear)
	end
	for _, other in self.players do
		if not self.picks[other.UserId] then
			self:broadcast()
			return
		end
	end
	self:start()
end

-- Leaving is only free when nobody else is in the match.
function MatchService:onLeave()
	if #self.players == 1 and (self.phase == "select" or self.mode == "training") then
		self:close(nil)
	end
end

function MatchService:onTraining(action: string, value: any)
	if self.mode ~= "training" or self.phase ~= "fight" then
		return
	end
	if action == "dummy" and type(value) == "string" and DUMMY_MODES[value] then
		self.dummy = value
	elseif action == "reset" then
		for index, fighter in self.fighters do
			fighter.model:PivotTo(self:spawnCFrame(index))
			fighter.stamina = fighter.boxer.maxStamina
			Combat.forceIdle(fighter)
			self:clearAttack(fighter)
		end
		self.combo = nil
		self.meter = {}
	elseif action == "boxer" then
		self:removeAI()
		self.fighters = {}
		self.picks = {}
		self.combo = nil
		self.bestCombo = 0
		self.meter = {}
		self.phase = "select"
	end
	self:broadcast()
end

function MatchService:onInput(player: Player, payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	local input = self.inputs[player.UserId]
	if not input then
		input = {
			attack = nil,
			block = false,
			stepDir = Vector3.zero,
		}
		self.inputs[player.UserId] = input
	end
	input.block = payload.block == true
	if type(payload.stepX) == "number" and type(payload.stepZ) == "number" then
		local dir = Vector3.new(payload.stepX, 0, payload.stepZ)
		-- NaN and infinity both fail this check.
		if dir.Magnitude < 10 then
			input.stepDir = dir
		end
	end
	-- The guard above counts in every phase, so it can be held through the bell. Attacks don't.
	local attack = payload.attack
	if self.phase == "fight" and type(attack) == "string" and ATTACKS[attack] then
		input.attack = attack
		self.pressLeft[player.UserId] = PRESS_MEMORY
	end
end

function MatchService:onGetUp(player: Player)
	local getUp = self.getUp
	if not getUp or getUp.resolved or getUp.userId ~= player.UserId then
		return
	end
	-- Judge the press by when it was made: the message took about half a round trip to get here.
	local delay = math.clamp(player:GetNetworkPing() / 2, 0, 0.2)
	local now = workspace:GetServerTimeNow() - delay
	if now < getUp.startTime then
		return
	end
	local alpha = (now - getUp.startTime) / getUp.duration
	getUp.resolved = true
	if alpha <= 1 and math.abs(alpha - getUp.center) <= getUp.half + Config.GETUP_FORGIVENESS then
		self:rise()
	else
		self:knockout()
	end
end

function MatchService:rise()
	local getUp = self.getUp
	if not getUp then
		return
	end
	local fighter = self:fighterById(getUp.userId)
	self.getUp = nil
	if fighter then
		Combat.getUp(fighter)
	end
	self.phase = "fight"
	self.message = "UP"
	self.messageUntil = os.clock() + 0.7
	self:broadcast()
end

function MatchService:knockout()
	local getUp = self.getUp
	if not getUp then
		self:finish(nil, "Knockout", true)
		return
	end
	local downed = self:fighterById(getUp.userId)
	local winner = if downed then self:other(downed) else nil
	self:finish(winner, "Knockout — missed the count", false)
end

function MatchService:decide()
	local a = self.fighters[1]
	local b = self.fighters[2]
	if not a or not b then
		self:finish(nil, "Match ended", true)
		return
	end
	if a.hitsLanded > b.hitsLanded then
		self:finish(a, "Time's up — more hits landed", false)
	elseif b.hitsLanded > a.hitsLanded then
		self:finish(b, "Time's up — more hits landed", false)
	elseif a.greyStamina ~= b.greyStamina then
		self:finish(if a.greyStamina > b.greyStamina then a else b, "Time's up — even hits, more grey stamina left", false)
	elseif a.stamina > b.stamina then
		self:finish(a, "Time's up — even hits, more stamina left", false)
	elseif b.stamina > a.stamina then
		self:finish(b, "Time's up — even hits, more stamina left", false)
	else
		self:finish(nil, "Time's up — even hits and stamina", true)
	end
end

function MatchService:beginDown(fighter: Combat.Fighter)
	for _, other in self.fighters do
		self:clearAttack(other)
		if other ~= fighter then
			Combat.forceIdle(other)
			if other.humanoid.Parent then
				other.humanoid.PlatformStand = false
			end
		end
	end
	Combat.drop(fighter)
	if not Combat.canGetUp(fighter) then
		fighter.greyStamina = 0
		fighter.knockdowns = fighter.knockdowns + 1
		self:finish(self:other(fighter), "Knockout — nothing left to get up with", false)
		return
	end
	local half = fighter.boxer.getUpWindow
	local span = math.max(0.05, 1 - (half + 0.08) * 2)
	local center = (half + 0.08) + math.random() * span
	self.phase = "getup"
	self.getUp = {
		userId = fighter.userId,
		startTime = workspace:GetServerTimeNow() + Config.GETUP_PAUSE,
		duration = fighter.boxer.getUpDuration,
		center = center,
		half = half,
		isAI = fighter.isAI,
		chance = fighter.boxer.getUpChance,
		resolved = false,
	}
	self.message = "DOWN"
	self.messageUntil = os.clock() + Config.GETUP_PAUSE
	print("[Bloxing] " .. fighter.displayName .. " is down")
	self:broadcast()
end

function MatchService:dummyInput(fighter: Combat.Fighter, other: Combat.Fighter): Input
	local input: Input = { attack = nil, block = false, stepDir = Vector3.zero }
	-- The high guard is automatic, so "guard" needs nothing here.
	fighter.open = self.dummy == "stand"
	if self.dummy == "cpu" then
		return FighterAI.decide(fighter, other, self.origin, Config.FRAME)
	elseif self.dummy == "guardlow" then
		input.block = true
	elseif self.dummy == "afterhit" then
		-- Guards at the right height the moment it can, so anything that still lands was a true combo.
		fighter.open = os.clock() - self.dummyHitAt >= 1.2
		input.block = not fighter.open and other.move ~= nil and other.move.low
	elseif self.dummy == "jab" and fighter.state == "idle" then
		fighter.nextThink = fighter.nextThink - Config.FRAME
		if fighter.nextThink <= 0 then
			fighter.nextThink = 0.9
			input.attack = "jab"
		end
	end
	return input
end

function MatchService:inputFor(fighter: Combat.Fighter, other: Combat.Fighter): Input
	if fighter.isAI then
		if self.mode == "training" then
			return self:dummyInput(fighter, other)
		end
		return FighterAI.decide(fighter, other, self.origin, Config.FRAME)
	end
	return self.inputs[fighter.userId] or EMPTY_INPUT
end

function MatchService:countCombo(event: Combat.HitEvent, wasStunned: boolean)
	if event.blocked then
		return
	end
	local combo = self.combo
	if wasStunned and combo and combo.attackerId == event.attackerId then
		combo.hits = combo.hits + 1
		combo.damage = combo.damage + event.damage
	else
		combo = { attackerId = event.attackerId, hits = 1, damage = event.damage }
		self.combo = combo
	end
	self.comboUntil = os.clock() + Config.COMBO_HOLD
	if combo.hits >= 2 and event.attackerId ~= self.options.aiId then
		self.bestCombo = math.max(self.bestCombo, combo.damage)
	end
end

-- Nobody runs out of stamina in training. The dummy's bar refills once it is out of a combo.
function MatchService:restoreTraining()
	for _, fighter in self.fighters do
		if not fighter.isAI or fighter.state == "idle" or fighter.state == "block" then
			if not fighter.isAI or os.clock() > self.comboUntil then
				fighter.stamina = fighter.boxer.maxStamina
			end
		end
		fighter.stamina = math.max(1, fighter.stamina)
		fighter.floored = false
	end
end

function MatchService:recordMeter(a: Combat.Fighter, b: Combat.Fighter)
	local codeA = METER_CODE[a.state] or "i"
	local codeB = METER_CODE[b.state] or "i"
	-- A guard alone is not worth recording, only what it runs into.
	local quiet = (codeA == "i" or codeA == "g") and (codeB == "i" or codeB == "g")
	if quiet then
		self.meterQuiet = self.meterQuiet + 1
		if self.meterQuiet > 12 then
			return
		end
	else
		-- After a pause the next exchange starts a fresh meter.
		if self.meterQuiet > 12 then
			self.meter = {}
		end
		self.meterQuiet = 0
	end
	for fighter, code in { [a] = codeA, [b] = codeB } do
		local row = self.meter[fighter.userId]
		if not row then
			row = {}
			self.meter[fighter.userId] = row
		end
		table.insert(row, code)
		if #row > Config.METER_FRAMES then
			table.remove(row, 1)
		end
	end
end

-- About how long a player's inputs take to get here. Combat limits what this can forgive.
function MatchService:lagFrames(fighter: Combat.Fighter): number
	for _, player in self.players do
		if player.UserId == fighter.userId then
			return math.floor(player:GetNetworkPing() / 2 / Config.FRAME + 0.5)
		end
	end
	return 0
end

function MatchService:stepFrame(): boolean
	if self.phase ~= "fight" then
		return false
	end
	local a = self.fighters[1]
	local b = self.fighters[2]
	if not a or not b then
		return false
	end
	if not a.root.Parent or not b.root.Parent then
		return false
	end

	local inputA = self:inputFor(a, b)
	local inputB = self:inputFor(b, a)
	local serialA = a.serial
	local serialB = b.serial
	local wantsA = Combat.advance(a, inputA)
	local wantsB = Combat.advance(b, inputB)
	self:agePress(a, a.serial ~= serialA)
	self:agePress(b, b.serial ~= serialB)

	-- Judged by the server's own clock and positions, never by where a client says it is facing.
	if a.serial ~= serialA then
		a.lagFrames = self:lagFrames(a)
		Combat.sidestep(a, b)
	end
	if b.serial ~= serialB then
		b.lagFrames = self:lagFrames(b)
		Combat.sidestep(b, a)
	end

	local stunnedA = a.state == "hitstun"
	local stunnedB = b.state == "hitstun"
	local events: { Combat.HitEvent } = {}
	local aHit = wantsA and Combat.canConnect(a, b)
	local bHit = wantsB and Combat.canConnect(b, a)
	if aHit then
		local event = Combat.resolve(a, b, bHit)
		table.insert(events, event)
		self.lastAttackerId = a.userId
		self:countCombo(event, stunnedB)
		if b.isAI then
			self.dummyHitAt = os.clock()
		end
	end
	if bHit then
		local event = Combat.resolve(b, a, aHit)
		table.insert(events, event)
		self.lastAttackerId = b.userId
		self:countCombo(event, stunnedA)
	end
	if #events == 2 then
		local stunA = a.pendingStun
		local stunB = b.pendingStun
		if stunA and stunB then
			events[1].advantage = stunB.frames - stunA.frames
			events[2].advantage = stunA.frames - stunB.frames
		end
	end
	Combat.applyStuns(self.fighters)

	if #events > 0 then
		self.exchange = events[#events]
		self.exchangeUntil = os.clock() + Config.EXCHANGE_TIME
		for _, event in events do
			for _, player in self.players do
				if player.Parent then
					self.remotes.Hit:FireClient(player, event)
				end
			end
		end
	end

	if self.mode == "training" then
		self:recordMeter(a, b)
		self:restoreTraining()
		return true
	end

	local dropping: { Combat.Fighter } = {}
	for _, fighter in self.fighters do
		if Combat.shouldDrop(fighter) then
			table.insert(dropping, fighter)
		end
	end
	if #dropping >= 2 then
		local kept = false
		for _, fighter in dropping do
			if fighter.userId == self.lastAttackerId then
				fighter.floored = false
				kept = true
			end
		end
		if not kept then
			dropping[1].floored = false
		end
	end
	for _, fighter in self.fighters do
		if Combat.shouldDrop(fighter) then
			self:beginDown(fighter)
			return false
		end
	end
	return true
end

function MatchService:applyAI(fighter: Combat.Fighter, other: Combat.Fighter, dt: number)
	if fighter.state == "down" or fighter.state == "getup" then
		fighter.humanoid.WalkSpeed = 0
		fighter.humanoid:Move(Vector3.zero, false)
		return
	end
	local pos = fighter.root.Position
	-- A sidestepped punch keeps going where it was aimed.
	local missed = fighter.moveId ~= "step" and Combat.busy(fighter) and fighter.stepDir.Magnitude > 0.5
	fighter.root.CFrame = flatLook(pos, if missed then pos + fighter.stepDir else other.root.Position)
	local speed = Combat.walkSpeed(fighter, self.phase)
	fighter.humanoid.WalkSpeed = speed
	local direction = Vector3.zero
	if self.phase == "fight" and (self.mode ~= "training" or self.dummy == "cpu") then
		direction = FighterAI.moveDirection(fighter, other, self.origin)
	end
	fighter.humanoid:Move(direction, false)

	if fighter.dashLeft > 0 and fighter.moveId == "step" then
		local stepMove = fighter.boxer.moves.step
		local duration = math.max(Config.FRAME, Boxers.total(stepMove) * Config.FRAME)
		local step = math.min(fighter.dashLeft, (fighter.boxer.stepDistance / duration) * dt)
		local nextPos = fighter.root.Position + fighter.stepDir * step
		nextPos = Vector3.new(
			math.clamp(nextPos.X, self.origin.X - Config.RING_LIMIT, self.origin.X + Config.RING_LIMIT),
			nextPos.Y,
			math.clamp(nextPos.Z, self.origin.Z - Config.RING_LIMIT, self.origin.Z + Config.RING_LIMIT)
		)
		fighter.stepDir = Boxers.turnStep(fighter.stepDir, fighter.root.Position, nextPos, other.root.Position)
		fighter.root.CFrame = flatLook(nextPos, other.root.Position)
		fighter.dashLeft = fighter.dashLeft - step
	else
		fighter.dashLeft = 0
	end

	local anims = self.anims[fighter.userId]
	if anims then
		local moving = direction.Magnitude > 0.1
		if moving then
			if not anims.walk.IsPlaying then
				anims.walk:Play(0.15)
			end
			if anims.idle.IsPlaying then
				anims.idle:Stop(0.15)
			end
		else
			if not anims.idle.IsPlaying then
				anims.idle:Play(0.15)
			end
			if anims.walk.IsPlaying then
				anims.walk:Stop(0.15)
			end
		end
	end
end

function MatchService:heartbeat(dt: number)
	if self.closed then
		return
	end
	if self.phase == "end" then
		if os.clock() >= self.resultUntil then
			self:close(nil)
			return
		end
		self.snapshotAccum = self.snapshotAccum + dt
		if self.snapshotAccum >= Config.SNAPSHOT_DT then
			self.snapshotAccum = 0
			self:broadcast()
		end
		return
	end

	-- Resetting or losing your character forfeits, instead of freezing the fight until time runs out.
	if self.phase == "intro" or self.phase == "fight" or self.phase == "getup" then
		for _, fighter in self.fighters do
			if not fighter.root:IsDescendantOf(workspace) or fighter.humanoid.Health <= 0 then
				if self.mode == "training" then
					self:close(nil)
				else
					self:finish(self:other(fighter), "Walkover", false, fighter.userId)
				end
				return
			end
		end
	end

	if self.phase == "select" and os.clock() >= self.selectUntil then
		for _, player in self.players do
			if not self.picks[player.UserId] then
				self.picks[player.UserId] = Config.DEFAULT_BOXER
				self.gear[player.UserId] = self.options.equipped(player)
			end
		end
		task.spawn(function()
			self:start()
		end)
		return
	end

	if self.phase == "intro" then
		self.intro = self.intro - dt
		if self.intro <= 0 then
			self.phase = "fight"
			self.message = ""
		end
	end

	if self.phase == "getup" and self.getUp and not self.getUp.resolved then
		local getUp = self.getUp
		local now = workspace:GetServerTimeNow()
		if getUp.isAI and now >= getUp.startTime + getUp.duration * getUp.center then
			getUp.resolved = true
			if math.random() < getUp.chance then
				self:rise()
			else
				self:knockout()
			end
			return
		end
		if now >= getUp.startTime + getUp.duration then
			getUp.resolved = true
			self:knockout()
			return
		end
	end

	-- Before the frames, so no punch is judged from a false position.
	if self.phase == "fight" or self.phase == "getup" then
		for _, fighter in self.fighters do
			local track = self.tracks[fighter.userId]
			if track then
				MoveCheck.update(track, fighter, dt)
			end
		end
	end

	if self.phase == "fight" then
		self.frameAccum = self.frameAccum + math.min(dt, 0.1)
		local guard = 0
		while self.frameAccum >= Config.FRAME and guard < 5 do
			self.frameAccum = self.frameAccum - Config.FRAME
			guard = guard + 1
			if not self:stepFrame() then
				break
			end
		end
	end

	-- After the frames, so a knockdown on the last one still counts. The clock stands still while someone is down.
	if self.mode ~= "training" and self.phase == "fight" then
		self.timeLeft = math.max(0, self.timeLeft - dt)
		if self.timeLeft <= 0 then
			self:decide()
			return
		end
	end

	local a = self.fighters[1]
	local b = self.fighters[2]
	if a and b and a.root.Parent and b.root.Parent then
		for _, fighter in self.fighters do
			local other = if fighter == a then b else a
			if fighter.isAI then
				self:applyAI(fighter, other, dt)
			else
				fighter.humanoid.WalkSpeed = Combat.walkSpeed(fighter, self.phase)
			end
			if fighter.root.Position.Y < 1 then
				local p = fighter.root.Position
				fighter.root.CFrame = CFrame.new(p.X, 6, p.Z) * fighter.root.CFrame.Rotation
			end
		end
	end

	self.snapshotAccum = self.snapshotAccum + dt
	if self.snapshotAccum >= Config.SNAPSHOT_DT then
		self.snapshotAccum = 0
		self:broadcast()
	end
end

function MatchService:playerRemoving(player: Player)
	local index = table.find(self.players, player)
	if index then
		table.remove(self.players, index)
	end
	if self.phase == "end" then
		if #self.players == 0 then
			self:close(nil)
		end
		return
	end
	-- Nobody left, or the fight had not begun.
	if #self.players == 0 or #self.fighters < 2 then
		self:close("The other player left.")
		return
	end
	local leaver = self:fighterById(player.UserId)
	self:finish(if leaver then self:other(leaver) else nil, "Walkover", false, player.UserId)
end

return MatchService

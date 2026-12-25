--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boxers = require(Shared:WaitForChild("Boxers"))
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local Combat = require(script.Parent:WaitForChild("Combat"))
local FighterAI = require(script.Parent:WaitForChild("FighterAI"))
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
	CombatInput: RemoteEvent,
	SelectBoxer: RemoteEvent,
	GetUpPress: RemoteEvent,
	Snapshot: RemoteEvent,
	Hit: RemoteEvent,
}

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

local function addGloves(model: Model, color: Color3)
	for _, handName in { "LeftHand", "RightHand" } do
		local hand = model:FindFirstChild(handName)
		if hand and hand:IsA("BasePart") then
			local glove = Instance.new("Part")
			glove.Name = "BoxerGlove"
			glove.Shape = Enum.PartType.Ball
			glove.Size = Vector3.one * 1.15
			glove.Color = color
			glove.Material = Enum.Material.SmoothPlastic
			glove.CanCollide = false
			glove.CanTouch = false
			glove.CanQuery = false
			glove.Massless = true
			glove.CFrame = hand.CFrame
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = hand
			weld.Part1 = glove
			weld.Parent = glove
			glove.Parent = model
		end
	end
end

-- Removes everything prepare() adds. The AI is cloned from a prepared fighter, so it needs this too.
local function strip(model: Model)
	for _, descendant in model:GetDescendants() do
		local name = descendant.Name
		if name == "BoxerTint" or name == "BoxerName" or name == "BoxerGlove" then
			descendant:Destroy()
		end
	end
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

	addGloves(model, boxer.color)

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

function MatchService.new(remotes: Remotes)
	local self = setmetatable({}, MatchService)
	self.remotes = remotes
	self.phase = "select"
	self.fighters = {} :: { Combat.Fighter }
	self.picks = {} :: { [number]: string }
	self.inputs = {} :: { [number]: Input }
	self.anims = {} :: { [number]: AnimSet }
	self.timeLeft = Config.ROUND_SECONDS
	self.intro = 0
	self.frameAccum = 0
	self.snapshotAccum = 0
	self.result = nil :: Result?
	self.resultUntil = 0
	self.getUp = nil :: GetUp?
	self.exchange = nil :: Combat.HitEvent?
	self.exchangeUntil = 0
	self.message = ""
	self.messageUntil = 0
	self.lastAttackerId = 0
	return self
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

function MatchService:isFighting(player: Player): boolean
	return self:fighterById(player.UserId) ~= nil and self.phase ~= "select" and self.phase ~= "end"
end

function MatchService:placeLobby(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local index = 1
	for i, other in Players:GetPlayers() do
		if other == player then
			index = i
		end
	end
	character:PivotTo(Ring.lobbyCFrame(((index - 1) % 2) + 1))
end

function MatchService:broadcast()
	for _, player in Players:GetPlayers() do
		self.remotes.Snapshot:FireClient(player, self:build(player))
	end
end

function MatchService:snapFighter(fighter: Combat.Fighter): FighterSnap
	local move = fighter.move
	return {
		userId = fighter.userId,
		name = fighter.displayName,
		boxerId = fighter.boxer.id,
		stamina = fighter.stamina,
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
		}
	end

	local fighters: { FighterSnap } = {}
	for _, fighter in self.fighters do
		table.insert(fighters, self:snapFighter(fighter))
	end

	local opponentReady = false
	for _, other in Players:GetPlayers() do
		if other ~= player and self.picks[other.UserId] ~= nil then
			opponentReady = true
		end
	end

	return {
		phase = self.phase,
		serverTime = workspace:GetServerTimeNow(),
		timeLeft = math.max(0, self.timeLeft),
		message = if os.clock() <= self.messageUntil then self.message else "",
		you = if you then self:snapFighter(you) else nil,
		opponent = if opponent then self:snapFighter(opponent) else nil,
		fighters = fighters,
		picked = self.picks[player.UserId] or "",
		waiting = self.phase == "select" and self.picks[player.UserId] ~= nil,
		opponentReady = opponentReady,
		players = #Players:GetPlayers(),
		getUp = getUp,
		exchange = exchange,
		result = result,
	}
end

function MatchService:finish(winner: Combat.Fighter?, reason: string, draw: boolean)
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

function MatchService:cleanup()
	for _, fighter in self.fighters do
		if fighter.isAI and fighter.model.Parent then
			fighter.model:Destroy()
		end
	end
	self.fighters = {}
	self.anims = {}
	self.picks = {}
	self.result = nil
	self.exchange = nil
	self.getUp = nil
	self.phase = "select"
	self.message = ""
	for _, player in Players:GetPlayers() do
		self:placeLobby(player)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if character then
			strip(character)
		end
		if humanoid then
			humanoid.WalkSpeed = 16
			humanoid.PlatformStand = false
		end
	end
	self:broadcast()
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
	prepare(model, boxer, -1)
	model:PivotTo(Ring.spawnCFrame(2))
	local anims = loadAnims(humanoid)
	if anims then
		self.anims[-1] = anims
	end
	local fighter = Combat.newFighter(model, boxer, -1, boxer.name, true)
	return fighter
end

function MatchService:start(humans: { Player }, solo: boolean)
	if self.phase ~= "select" then
		return
	end
	self.phase = "starting"
	self.message = "Walking out"
	self.messageUntil = os.clock() + 6
	self:broadcast()

	local spawned: { Combat.Fighter } = {}
	for index, player in humans do
		local boxer = Boxers.get(self.picks[player.UserId] or "")
		local character = waitForCharacter(player)
		if not boxer or not character then
			self.phase = "select"
			self.message = ""
			for _, other in Players:GetPlayers() do
				self:placeLobby(other)
			end
			self:broadcast()
			return
		end
		prepare(character, boxer, player.UserId)
		character:PivotTo(Ring.spawnCFrame(index))
		table.insert(spawned, Combat.newFighter(character, boxer, player.UserId, player.DisplayName, false))
	end

	if solo then
		local rivalId = "swarmer"
		local playerBoxer = spawned[1].boxer.id
		if playerBoxer == "swarmer" then
			rivalId = "outboxer"
		elseif playerBoxer == "slugger" then
			rivalId = "swarmer"
		end
		local rival = Boxers.get(rivalId)
		if rival then
			local ai = self:makeAI(spawned[1].model, rival)
			if ai then
				table.insert(spawned, ai)
			end
		end
	end

	-- Loading yields, so someone may have left since they were spawned.
	local everyoneHere = true
	for _, player in humans do
		if not player.Parent then
			everyoneHere = false
		end
	end
	if #spawned < 2 or not everyoneHere then
		self.fighters = spawned
		self:cleanup()
		return
	end
	for _, fighter in spawned do
		self:clearAttack(fighter)
	end

	self.fighters = spawned
	self.timeLeft = Config.ROUND_SECONDS
	self.frameAccum = 0
	self.intro = Config.INTRO_SECONDS
	self.phase = "intro"
	self.message = "FIGHT"
	self.messageUntil = os.clock() + Config.INTRO_SECONDS
	self.exchange = nil
	self.getUp = nil
	local names = spawned[1].displayName .. " vs " .. spawned[2].displayName
	print("[Bloxing] " .. names)
	self:broadcast()
end

function MatchService:clearAttack(fighter: Combat.Fighter)
	local input = self.inputs[fighter.userId]
	if input then
		input.attack = nil
	end
end

function MatchService:onSelect(player: Player, boxerId: string, mode: string)
	if self.phase ~= "select" then
		return
	end
	if not Boxers.get(boxerId) then
		return
	end
	self.picks[player.UserId] = boxerId
	if not self.inputs[player.UserId] then
		self.inputs[player.UserId] = {
			attack = nil,
			block = false,
			stepDir = Vector3.zero,
		}
	end

	if mode == "solo" or #Players:GetPlayers() < 2 then
		self:start({ player }, true)
		return
	end

	local ready: { Player } = {}
	for _, other in Players:GetPlayers() do
		if self.picks[other.UserId] then
			table.insert(ready, other)
		end
	end
	if #ready >= 2 then
		self:start({ ready[1], ready[2] }, false)
	else
		self:broadcast()
	end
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
	local attack = payload.attack
	if attack == "jab" or attack == "cross" or attack == "hook" or attack == "step" then
		input.attack = attack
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

function MatchService:inputFor(fighter: Combat.Fighter, other: Combat.Fighter): Input
	if fighter.isAI then
		return FighterAI.decide(fighter, other, Config.FRAME)
	end
	return self.inputs[fighter.userId] or EMPTY_INPUT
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
	if a.serial ~= serialA and self.inputs[a.userId] then
		self.inputs[a.userId].attack = nil
	end
	if b.serial ~= serialB and self.inputs[b.userId] then
		self.inputs[b.userId].attack = nil
	end

	local events: { Combat.HitEvent } = {}
	local aHit = wantsA and Combat.canConnect(a, b)
	local bHit = wantsB and Combat.canConnect(b, a)
	if aHit then
		local event = Combat.resolve(a, b)
		table.insert(events, event)
		self.lastAttackerId = a.userId
	end
	if bHit then
		local event = Combat.resolve(b, a)
		table.insert(events, event)
		self.lastAttackerId = b.userId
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
			self.remotes.Hit:FireAllClients(event)
		end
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
				fighter.stamina = 1
				fighter.gassedSelf = false
				kept = true
			end
		end
		if not kept then
			dropping[1].stamina = 1
			dropping[1].gassedSelf = false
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
	fighter.root.CFrame = flatLook(pos, other.root.Position)
	local speed = Combat.walkSpeed(fighter, self.phase)
	fighter.humanoid.WalkSpeed = speed
	local direction = Vector3.zero
	if self.phase == "fight" then
		direction = FighterAI.moveDirection(fighter, other)
	end
	fighter.humanoid:Move(direction, false)

	if fighter.dashLeft > 0 and fighter.moveId == "step" then
		local stepMove = fighter.boxer.moves.step
		local duration = math.max(Config.FRAME, Boxers.total(stepMove) * Config.FRAME)
		local step = math.min(fighter.dashLeft, (fighter.boxer.stepDistance / duration) * dt)
		local nextPos = fighter.root.Position + fighter.stepDir * step
		nextPos = Vector3.new(
			math.clamp(nextPos.X, -Config.RING_LIMIT, Config.RING_LIMIT),
			nextPos.Y,
			math.clamp(nextPos.Z, -Config.RING_LIMIT, Config.RING_LIMIT)
		)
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

function MatchService:containSpectators()
	for _, player in Players:GetPlayers() do
		if self:fighterById(player.UserId) then
			continue
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and self.phase ~= "select" then
			humanoid.WalkSpeed = 0
		end
		if root and root:IsA("BasePart") and self.phase ~= "select" then
			local p = root.Position
			if math.abs(p.X) < 20 and math.abs(p.Z) < 20 then
				self:placeLobby(player)
			end
		end
	end
end

function MatchService:heartbeat(dt: number)
	if self.phase == "end" then
		if os.clock() >= self.resultUntil then
			self:cleanup()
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
				self:finish(self:other(fighter), "Walkover", false)
				return
			end
		end
	end

	if self.phase == "intro" then
		self.intro = self.intro - dt
		if self.intro <= 0 then
			self.phase = "fight"
			self.message = ""
		end
	end

	if self.phase == "fight" or self.phase == "getup" then
		self.timeLeft = self.timeLeft - dt
		if self.timeLeft <= 0 then
			self:decide()
			return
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

	self:containSpectators()

	self.snapshotAccum = self.snapshotAccum + dt
	if self.snapshotAccum >= Config.SNAPSHOT_DT then
		self.snapshotAccum = 0
		self:broadcast()
	end
end

function MatchService:playerRemoving(player: Player)
	self.picks[player.UserId] = nil
	self.inputs[player.UserId] = nil
	if self.phase == "select" or self.phase == "end" or self.phase == "starting" then
		return
	end
	local leaver = self:fighterById(player.UserId)
	if not leaver then
		return
	end
	local winner = self:other(leaver)
	self:finish(winner, "Walkover", false)
end

function MatchService:run()
	local remotes = self.remotes
	remotes.SelectBoxer.OnServerEvent:Connect(function(player, boxerId, mode)
		if type(boxerId) ~= "string" then
			return
		end
		local pickMode = if mode == "solo" then "solo" else "queue"
		self:onSelect(player, boxerId, pickMode)
	end)
	remotes.CombatInput.OnServerEvent:Connect(function(player, payload)
		self:onInput(player, payload)
	end)
	remotes.GetUpPress.OnServerEvent:Connect(function(player)
		self:onGetUp(player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		self:playerRemoving(player)
	end)

	local function hook(player: Player)
		player.CharacterAdded:Connect(function()
			task.defer(function()
				if self.phase == "select" then
					self:placeLobby(player)
				end
			end)
		end)
		if player.Character and self.phase == "select" then
			self:placeLobby(player)
		end
	end

	Players.PlayerAdded:Connect(hook)
	for _, player in Players:GetPlayers() do
		hook(player)
	end

	RunService.Heartbeat:Connect(function(dt)
		self:heartbeat(dt)
	end)

	self:broadcast()
	print("[Bloxing] Ring is up")
end

return MatchService

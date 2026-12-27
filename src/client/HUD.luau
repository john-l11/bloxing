--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boxers = require(Shared:WaitForChild("Boxers"))
local Config = require(Shared:WaitForChild("Config"))
local Gear = require(Shared:WaitForChild("Gear"))
local Types = require(Shared:WaitForChild("Types"))

local TrainingHUD = require(script.Parent:WaitForChild("TrainingHUD"))
local Input = require(script.Parent:WaitForChild("Input"))
local UI = require(script.Parent:WaitForChild("UI"))

type Side = {
	frame: Frame,
	name: TextLabel,
	detail: TextLabel,
	advice: TextLabel,
	fill: Frame,
	grey: Frame,
	ghost: Frame,
	ghostValue: number,
	flip: boolean,
}

local HUD = {}

local player = Players.LocalPlayer

local METER_W = 460
-- How long COUNTER HIT and PUNISH stay up.
local CALLOUT_TIME = 1
local PUNISH_COLOR = Color3.fromRGB(110, 206, 255)

-- Nil for an ordinary hit or a block.
local function labelColor(event: Types.ExchangeSnap): Color3?
	return if event.counter then UI.GOLD elseif event.punish then PUNISH_COLOR else nil
end

-- "Win +90, Counters 2 x 10, Punishes 3 x 5 (max)"
local function rewardParts(info: Types.ResultSnap, reward: Types.RewardSnap): string
	-- Only quitting pays nothing.
	if reward.total == 0 then
		return "Leaving a fight early pays nothing"
	end
	local outcome = if info.draw then "Draw" elseif info.winnerId == player.UserId then "Win" else "Loss"
	local parts = { outcome .. " +" .. reward.base }
	local function add(name: string, count: number, bonus: { coins: number, max: number })
		if count > 0 then
			local full = if count >= bonus.max then " (max)" else ""
			table.insert(parts, name .. " " .. count .. " x " .. bonus.coins .. full)
		end
	end
	add("Counters", reward.counters, Config.HIT_BONUS.counter)
	add("Punishes", reward.punishes, Config.HIT_BONUS.punish)
	return table.concat(parts, ",  ")
end

local function buildSide(parent: Instance, flip: boolean): Side
	local anchor = if flip then 1 else 0
	local align = if flip then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
	local frame = UI.new("Frame", {
		Parent = parent,
		AnchorPoint = Vector2.new(anchor, 0),
		Position = UDim2.new(anchor, if flip then -40 else 40, 0, 26),
		Size = UDim2.fromOffset(500, 76),
		BackgroundTransparency = 1,
	})
	local name = UI.label({
		Parent = frame,
		Size = UDim2.new(1, 0, 0, 30),
		Font = UI.HEAD,
		TextSize = 26,
		TextXAlignment = align,
		TextStrokeTransparency = 0.6,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local bar = UI.new("Frame", {
		Parent = frame,
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundColor3 = UI.INK,
		BackgroundTransparency = 0.2,
	}, { UI.corner(5) })
	local function layer(color: Color3): Frame
		return UI.new("Frame", {
			Parent = bar,
			AnchorPoint = Vector2.new(anchor, 0),
			Position = UDim2.fromScale(anchor, 0),
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = color,
		}, { UI.corner(5) })
	end
	local grey = layer(Color3.fromRGB(126, 124, 132))
	local ghost = layer(UI.CREAM)
	local fill = layer(UI.RED)
	local detail = UI.label({
		Parent = frame,
		Position = UDim2.fromOffset(0, 55),
		Size = UDim2.new(1, 0, 0, 20),
		TextSize = 14,
		TextXAlignment = align,
		TextStrokeTransparency = 0.7,
	})
	local advice = UI.label({
		Name = "Advice",
		Parent = frame,
		Position = UDim2.fromOffset(0, 76),
		Size = UDim2.new(1, 0, 0, 24),
		Font = UI.BOLD,
		TextSize = 20,
		TextColor3 = UI.GOLD,
		TextXAlignment = align,
		TextStrokeTransparency = 0.5,
		Text = "Back away to recover",
		Visible = false,
	})
	return { frame = frame, name = name, detail = detail, advice = advice, fill = fill, grey = grey, ghost = ghost, ghostValue = 1, flip = flip }
end

local function updateSide(side: Side, fighter: Types.FighterSnap?, dt: number, level: string, mine: boolean)
	side.frame.Visible = fighter ~= nil
	if not fighter then
		side.ghostValue = 1
		return
	end
	local boxer = Boxers.get(fighter.boxerId)
	local ratio = math.clamp(fighter.stamina / fighter.maxStamina, 0, 1)
	-- The pale bar trails behind to show what the last hit cost.
	side.ghostValue = if side.ghostValue < ratio then ratio else math.max(ratio, side.ghostValue - dt * 0.45)
	side.fill.Size = UDim2.fromScale(ratio, 1)
	-- Grey shows how far the main bar can recover.
	side.grey.Size = UDim2.fromScale(math.clamp(fighter.greyStamina / fighter.maxStamina, 0, 1), 1)
	side.ghost.Size = UDim2.fromScale(side.ghostValue, 1)
	if boxer then
		side.fill.BackgroundColor3 = boxer.color:Lerp(Color3.new(1, 1, 1), 0.28)
	end
	-- Only a CPU has a level, so a player's name is never read as rich text.
	side.name.RichText = level ~= ""
	side.name.Text = if level ~= ""
		then `<font size="15">{string.upper(level)}</font>  {string.upper(fighter.name)}`
		else string.upper(fighter.name)
	local parts = { if boxer then boxer.style else "" }
	for _, id in { fighter.gloves, fighter.shoes } do
		local item = Gear.get(id)
		if item then
			table.insert(parts, item.name)
		end
	end
	local detail = table.concat(parts, ", ") .. "   Hits " .. fighter.hitsLanded
	if fighter.knockdowns > 0 then
		detail = detail .. "   Times down " .. fighter.knockdowns
	end
	local empty = fighter.stamina <= 0 and fighter.state ~= "down"
	side.detail.Text = if empty then "EMPTY   A clean jab, cross or hook is a knockdown" else detail
	side.advice.Visible = empty and mine
	side.detail.TextColor3 = if empty then UI.RED:Lerp(UI.CREAM, 0.35) else UI.CREAM
end

function HUD.new(parent: Instance, act: (string, any) -> ())
	local gui = UI.new("ScreenGui", {
		Name = "FightHUD",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = parent,
	})
	local top = UI.new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(1280, 120),
		BackgroundTransparency = 1,
	})
	UI.autoScale(gui, top)
	local left = buildSide(top, false)
	local right = buildSide(top, true)
	local timer = UI.label({
		Parent = top,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 24),
		Size = UDim2.fromOffset(120, 60),
		Font = UI.HEAD,
		TextSize = 54,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.6,
	})

	local middle = UI.new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(1280, 720),
		BackgroundTransparency = 1,
	})
	UI.autoScale(gui, middle)
	local message = UI.label({
		Parent = middle,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.33),
		Size = UDim2.fromOffset(1000, 110),
		Font = UI.HEAD,
		TextSize = 96,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.4,
	})
	local exchange = UI.label({
		Parent = middle,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.2),
		Size = UDim2.fromOffset(700, 26),
		Font = UI.BOLD,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.6,
	})
	local hints = UI.label({
		Parent = middle,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -18),
		Size = UDim2.fromOffset(1000, 22),
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.6,
	})

	local combo = UI.label({
		Parent = middle,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.35),
		Size = UDim2.fromOffset(600, 48),
		Font = UI.HEAD,
		TextSize = 40,
		TextColor3 = UI.GOLD,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.4,
		Visible = false,
	})
	-- Big enough to read mid fight. Beside the boxers, on the side of whoever landed it.
	local callout = UI.label({
		Name = "Callout",
		Parent = middle,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(260, 54),
		Font = UI.HEAD,
		TextSize = 48,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.2,
		Visible = false,
	})
	local calloutUntil = 0
	local training = TrainingHUD.new(middle, act)

	-- Get-up meter
	local meter = UI.new("Frame", {
		Parent = middle,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.84),
		Size = UDim2.fromOffset(METER_W + 40, 104),
		BackgroundColor3 = UI.PANEL,
		BackgroundTransparency = 0.1,
		Visible = false,
	}, { UI.corner(10) })
	local meterText = UI.label({
		Parent = meter,
		Position = UDim2.fromOffset(20, 12),
		Size = UDim2.new(1, -40, 0, 28),
		Font = UI.BOLD,
		TextSize = 19,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local track = UI.new("Frame", {
		Parent = meter,
		Position = UDim2.fromOffset(20, 54),
		Size = UDim2.fromOffset(METER_W, 28),
		BackgroundColor3 = UI.INK,
	}, { UI.corner(5) })
	local zone = UI.new("Frame", { Parent = track, AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = UI.GREEN })
	local marker = UI.new("Frame", {
		Parent = track,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(0, 6, 1, 14),
		BackgroundColor3 = UI.CREAM,
		ZIndex = 3,
	}, { UI.corner(3) })

	-- Result card
	local result = UI.new("Frame", {
		Parent = middle,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.78),
		Size = UDim2.fromOffset(560, 264),
		BackgroundColor3 = UI.PANEL,
		BackgroundTransparency = 0.05,
		Visible = false,
	}, { UI.corner(12), UI.stroke(UI.GOLD, 2) })
	local resultTitle = UI.label({
		Parent = result,
		Position = UDim2.fromOffset(20, 14),
		Size = UDim2.new(1, -40, 0, 54),
		Font = UI.HEAD,
		TextSize = 46,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local resultReason = UI.label({
		Parent = result,
		Position = UDim2.fromOffset(20, 70),
		Size = UDim2.new(1, -40, 0, 22),
		TextColor3 = UI.MUTED,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local function resultRow(y: number): { TextLabel }
		local cells = {}
		for index, align in { Enum.TextXAlignment.Left, Enum.TextXAlignment.Center, Enum.TextXAlignment.Right } do
			cells[index] = UI.label({
				Parent = result,
				Position = UDim2.fromOffset(30, y),
				Size = UDim2.new(1, -60, 0, 24),
				Font = if index == 2 then UI.BODY else UI.BOLD,
				TextColor3 = if index == 2 then UI.MUTED else UI.CREAM,
				TextSize = 18,
				TextXAlignment = align,
			})
		end
		return cells
	end
	local nameRow = resultRow(108)
	local hitsRow = resultRow(138)
	local staminaRow = resultRow(168)
	local rewardRow = resultRow(202)
	local breakdownRow = resultRow(228)
	for _, row in { rewardRow, breakdownRow } do
		row[1].Text = ""
		row[3].Text = ""
	end
	local rewardLabel = rewardRow[2]
	rewardLabel.TextColor3 = UI.GOLD
	rewardLabel.Font = UI.BOLD
	rewardLabel.TextSize = 20
	-- What the coins are made of, under the total.
	local breakdown = breakdownRow[2]
	breakdown.TextSize = 16
	breakdown.TextColor3 = UI.CREAM

	-- Touch buttons keep a fixed size: scaling them down makes them too small for thumbs.
	local touch = UI.new("Frame", {
		Parent = gui,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -20, 1, -16),
		Size = UDim2.fromOffset(310, 170),
		BackgroundTransparency = 1,
		Visible = false,
	})
	local function touchButton(holder: Instance, text: string, x: number, y: number, size: number, color: Color3): TextButton
		return UI.new("TextButton", {
			Name = text,
			Parent = holder,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = color,
			BackgroundTransparency = 0.25,
			TextColor3 = UI.CREAM,
			Font = UI.BOLD,
			TextSize = 14,
			TextWrapped = true,
			Text = text,
		}, { UI.corner(size) })
	end
	local buttons: { [string]: GuiButton } = {
		jab = touchButton(touch, "JAB", 226, 86, 84, UI.RED),
		cross = touchButton(touch, "CROSS", 142, 96, 74, UI.RED),
		hook = touchButton(touch, "HOOK", 232, 2, 74, UI.RED),
		lowJab = touchButton(touch, "LOW JAB", 76, 16, 66, UI.RED),
		lowCross = touchButton(touch, "LOW CROSS", 0, 16, 66, UI.RED),
		step = touchButton(touch, "STEP", 152, 16, 66, UI.LINE),
		block = touchButton(touch, "LOW BLOCK", 60, 96, 74, UI.LINE),
	}
	local getUpButton = UI.new("TextButton", {
		Name = "GetUp",
		Parent = gui,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.8, 0, 1, -24),
		Size = UDim2.fromOffset(170, 76),
		BackgroundColor3 = UI.GREEN,
		TextColor3 = UI.INK,
		Font = UI.HEAD,
		TextSize = 28,
		Text = "GET UP",
		Visible = false,
	}, { UI.corner(10) })
	buttons.getUp = getUpButton

	local hud = { buttons = buttons, training = training.run }

	local function showResult(snap: Types.Snapshot)
		local info = snap.result
		result.Visible = info ~= nil
		if not info then
			return
		end
		if info.draw then
			resultTitle.Text = "DRAW"
			resultTitle.TextColor3 = UI.CREAM
		elseif snap.you then
			local won = info.winnerId == player.UserId
			resultTitle.Text = if won then "YOU WIN" else "YOU LOSE"
			resultTitle.TextColor3 = if won then UI.GOLD else UI.RED
		else
			resultTitle.Text = string.upper(info.winnerName) .. " WINS"
			resultTitle.TextColor3 = UI.GOLD
		end
		resultReason.Text = info.reason
		local reward = info.reward
		rewardLabel.Text = if reward then "Total +" .. reward.total .. " coins" else ""
		breakdown.Text = if reward then rewardParts(info, reward) else ""
		-- Spectators have no "you", so read both corners from the fighter list.
		local a = snap.you or snap.fighters[1]
		local b = if snap.you then snap.opponent else snap.fighters[2]
		local function fill(row: { TextLabel }, leftText: string, label: string, rightText: string)
			row[1].Text, row[2].Text, row[3].Text = leftText, label, rightText
		end
		local function stamina(fighter: Types.FighterSnap?): string
			return if fighter then math.floor(fighter.stamina) .. " / " .. math.floor(fighter.greyStamina) else ""
		end
		fill(nameRow, if a then a.name else "", "vs", if b then b.name else "")
		fill(hitsRow, if a then tostring(a.hitsLanded) else "", "Hits landed", if b then tostring(b.hitsLanded) else "")
		fill(
			staminaRow,
			stamina(a),
			"Stamina / grey left",
			stamina(b)
		)
	end

	local function showMeter(snap: Types.Snapshot, input: Enum.PreferredInput)
		local info = snap.getUp
		meter.Visible = info ~= nil
		getUpButton.Visible = info ~= nil and info.userId == player.UserId and input == Enum.PreferredInput.Touch
		if not info then
			return
		end
		local alpha = (workspace:GetServerTimeNow() - info.startTime) / info.duration
		local mine = info.userId == player.UserId
		zone.Position = UDim2.fromScale(info.center, 0)
		zone.Size = UDim2.fromScale(info.half * 2, 1)
		marker.Position = UDim2.fromScale(math.clamp(alpha, 0, 1), 0.5)
		if mine then
			local key = if input == Enum.PreferredInput.Touch
				then "GET UP"
				else string.upper(Input.getUpHint(input == Enum.PreferredInput.Gamepad))
			meterText.Text = if alpha < 0 then "You're down. Get ready." else "Press " .. key .. " in the green to beat the count"
		else
			local name = "They"
			for _, fighter in snap.fighters do
				if fighter.userId == info.userId then
					name = fighter.name
				end
			end
			meterText.Text = name .. " is trying to beat the count"
		end
	end

	function hud.update(snap: Types.Snapshot?, dt: number)
		local active = snap ~= nil and snap.phase ~= "select"
		gui.Enabled = active
		if not snap or not active then
			left.ghostValue, right.ghostValue = 1, 1
			return
		end
		local input = UserInputService.PreferredInput
		local you = snap.you
		updateSide(left, you or snap.fighters[1], dt, "", you ~= nil)
		updateSide(right, if you then snap.opponent else snap.fighters[2], dt, snap.level, false)

		local hasFight = #snap.fighters > 0
		timer.Visible = hasFight
		timer.Text = if snap.mode == "training" then "" else tostring(math.ceil(snap.timeLeft))
		timer.TextColor3 = if snap.timeLeft <= 10 then UI.RED else UI.CREAM
		message.Text = string.upper(snap.message)

		local streak = snap.combo
		combo.Visible = streak ~= nil and streak.hits >= 2 and snap.message == ""
		if streak then
			combo.Text = streak.hits .. " HIT COMBO   " .. streak.damage .. " DAMAGE"
		end
		training.update(snap)

		local event = snap.exchange
		exchange.Position = UDim2.fromScale(0.5, if snap.mode == "training" then 0.27 else 0.2)
		exchange.Visible = event ~= nil and snap.phase == "fight"
		if event then
			local parts = { string.upper(Boxers.moveName(event.moveId)) }
			if event.blocked then
				table.insert(parts, "BLOCKED")
			elseif event.counter then
				table.insert(parts, "COUNTER")
			elseif event.punish then
				table.insert(parts, "PUNISH")
			end
			table.insert(parts, event.damage .. " damage")
			-- Frame advantage from the viewer's side: positive means you can act first.
			local advantage = event.advantage
			if you and event.defenderId == player.UserId then
				-- Subtracted, because negating 0 gives -0, which shows as "+-0".
				advantage = 0 - advantage
			end
			table.insert(parts, (if advantage >= 0 then "+" else "") .. advantage .. " frames")
			exchange.Text = table.concat(parts, "   ")
			exchange.TextColor3 = labelColor(event) or UI.CREAM
		end

		callout.Visible = snap.phase == "fight" and os.clock() < calloutUntil
		showMeter(snap, input)
		showResult(snap)

		touch.Visible = input == Enum.PreferredInput.Touch and you ~= nil and snap.phase == "fight"
		if not you then
			hints.Text = ""
		elseif input == Enum.PreferredInput.Touch or (snap.phase ~= "fight" and snap.phase ~= "intro") then
			hints.Text = ""
		else
			hints.Text = Input.fightHint(input == Enum.PreferredInput.Gamepad)
		end
	end

	local function showCallout(event: Types.ExchangeSnap, color: Color3)
		callout.Text = if event.counter then "COUNTER HIT" else "PUNISH"
		callout.TextColor3 = color
		callout.Position = UDim2.fromScale(if event.attackerId == player.UserId then 0.36 else 0.64, 0.42)
		callout.TextSize = 60
		TweenService:Create(callout, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextSize = 48 }):Play()
		calloutUntil = os.clock() + CALLOUT_TIME
	end

	-- Floating damage number over whoever was hit.
	function hud.hit(event: Types.ExchangeSnap)
		local special = labelColor(event)
		if special then
			showCallout(event, special)
		end
		local target: BasePart? = nil
		for _, child in workspace:GetChildren() do
			if child:IsA("Model") and child:GetAttribute("BoxerUserId") == event.defenderId then
				local head = child:FindFirstChild("Head")
				if head and head:IsA("BasePart") then
					target = head
				end
			end
		end
		if not target then
			return
		end
		local bill = UI.new("BillboardGui", {
			Name = "HitNumber",
			Adornee = target,
			Size = UDim2.fromOffset(160, 50),
			StudsOffset = Vector3.new(math.random() * 2 - 1, 0.6, 0),
			AlwaysOnTop = true,
			ResetOnSpawn = false,
			Parent = parent,
		})
		local label = UI.label({
			Parent = bill,
			Size = UDim2.fromScale(1, 1),
			Font = UI.HEAD,
			TextSize = if special then 42 elseif event.blocked then 22 else 32,
			TextColor3 = if special then special elseif event.blocked then UI.MUTED else UI.CREAM,
			TextStrokeTransparency = 0.3,
			TextXAlignment = Enum.TextXAlignment.Center,
			Text = if event.blocked and event.damage == 0 then "BLOCK" else tostring(event.damage),
		})
		local info = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(bill, info, { StudsOffset = bill.StudsOffset + Vector3.new(0, 2.2, 0) }):Play()
		TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.delay(0.75, function()
			bill:Destroy()
		end)
	end

	return hud
end

return HUD

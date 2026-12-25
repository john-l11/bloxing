--!strict

-- Training extras: frame data for your boxer, a frame-by-frame meter of the last exchange,
-- and the dummy controls.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boxers = require(Shared:WaitForChild("Boxers"))
local Config = require(Shared:WaitForChild("Config"))
local Gear = require(Shared:WaitForChild("Gear"))
local Types = require(Shared:WaitForChild("Types"))

local UI = require(script.Parent:WaitForChild("UI"))

local TrainingHUD = {}

local CELL = 10
local PHASES = {
	{ "s", "Startup", Color3.fromRGB(88, 180, 120) },
	{ "a", "Active", Color3.fromRGB(226, 66, 66) },
	{ "r", "Recovery", Color3.fromRGB(70, 126, 210) },
	{ "h", "Hitstun", Color3.fromRGB(244, 196, 72) },
	{ "b", "Blockstun", Color3.fromRGB(166, 116, 210) },
}
local COLORS: { [string]: Color3 } = { i = Color3.fromRGB(44, 42, 50), g = Color3.fromRGB(104, 100, 112) }
for _, phase in PHASES do
	COLORS[phase[1] :: string] = phase[3] :: Color3
end

local DUMMY_ORDER = { "stand", "guard", "afterhit", "jab", "cpu" }
local DUMMY_NAMES = {
	stand = "Stands still",
	guard = "Always guards",
	afterhit = "Guards after a hit",
	jab = "Throws jabs",
	cpu = "Fights back",
}

local function signed(value: number): string
	return if value >= 0 then "+" .. value else tostring(value)
end

function TrainingHUD.new(parent: Instance, act: (string, any) -> ())
	local root = UI.new("Frame", {
		Name = "Training",
		Parent = parent,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
	})

	-- Frame meter
	local meter = UI.new("Frame", {
		Name = "Meter",
		Parent = root,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 108),
		Size = UDim2.fromOffset(Config.METER_FRAMES * CELL + 68, 62),
		BackgroundColor3 = UI.INK,
		BackgroundTransparency = 0.15,
	}, { UI.corner(6) })
	local rows: { { Frame } } = {}
	for row = 1, 2 do
		UI.label({
			Parent = meter,
			Position = UDim2.fromOffset(8, 5 + (row - 1) * 18),
			Size = UDim2.fromOffset(50, 15),
			TextSize = 12,
			Text = if row == 1 then "You" else "Dummy",
		})
		rows[row] = {}
		for column = 1, Config.METER_FRAMES do
			rows[row][column] = UI.new("Frame", {
				Parent = meter,
				Position = UDim2.fromOffset(60 + (column - 1) * CELL, 5 + (row - 1) * 18),
				Size = UDim2.fromOffset(CELL - 1, 15),
				BackgroundColor3 = COLORS.i,
			})
		end
	end
	for index, phase in PHASES do
		local x = 60 + (index - 1) * 104
		UI.new("Frame", {
			Parent = meter,
			Position = UDim2.fromOffset(x, 45),
			Size = UDim2.fromOffset(10, 10),
			BackgroundColor3 = phase[3],
		})
		UI.label({
			Parent = meter,
			Position = UDim2.fromOffset(x + 15, 42),
			Size = UDim2.fromOffset(86, 16),
			TextSize = 12,
			TextColor3 = UI.MUTED,
			Text = phase[2],
		})
	end

	-- Frame data
	local columns = { { 14, 54 }, { 66, 42 }, { 110, 42 }, { 154, 42 }, { 198, 42 }, { 242, 42 }, { 286, 48 } }
	local data = UI.new("Frame", {
		Name = "FrameData",
		Parent = root,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 182),
		Size = UDim2.fromOffset(348, 172),
		BackgroundColor3 = UI.INK,
		BackgroundTransparency = 0.15,
	}, { UI.corner(8) })
	local function row(y: number, color: Color3, font: Enum.Font): { TextLabel }
		local cells = {}
		for index, column in columns do
			cells[index] = UI.label({
				Parent = data,
				Position = UDim2.fromOffset(column[1], y),
				Size = UDim2.fromOffset(column[2], 18),
				TextSize = 13,
				Font = font,
				TextColor3 = color,
				TextXAlignment = if index == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right,
			})
		end
		return cells
	end
	local header = row(10, UI.MUTED, UI.BODY)
	for index, title in { "", "Start", "Active", "Rec", "Dmg", "Hit", "Block" } do
		header[index].Text = title
	end
	local moveRows = {}
	for index, id in { "jab", "cross", "hook" } do
		moveRows[id] = row(12 + index * 22, UI.CREAM, UI.BOLD)
	end
	local combos = UI.label({
		Parent = data,
		Position = UDim2.fromOffset(14, 106),
		Size = UDim2.new(1, -28, 0, 36),
		TextSize = 14,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	local best = UI.label({
		Parent = data,
		Position = UDim2.fromOffset(14, 144),
		Size = UDim2.new(1, -28, 0, 18),
		TextSize = 14,
		TextColor3 = UI.GOLD,
	})

	-- Dummy controls
	local current = "stand"
	local function run(action: string)
		if action == "dummy" then
			local index = table.find(DUMMY_ORDER, current) or 1
			act("dummy", DUMMY_ORDER[index % #DUMMY_ORDER + 1])
		else
			act(action, nil)
		end
	end
	local controls: { [string]: { title: string, key: string, pad: string, button: TextButton } } = {}
	for index, info in {
		{ "dummy", "Dummy", "1", "Up" },
		{ "reset", "Reset positions", "2", "Down" },
		{ "boxer", "Change boxer", "3", "Right" },
		{ "leave", "Leave training", "4", "Left" },
	} do
		local object = UI.new("TextButton", {
			Name = info[1],
			Parent = root,
			Position = UDim2.fromOffset(24, 182 + (index - 1) * 56),
			Size = UDim2.fromOffset(250, 48),
			BackgroundColor3 = UI.INK,
			BackgroundTransparency = 0.15,
			TextColor3 = UI.CREAM,
			Font = UI.BOLD,
			TextSize = 14,
			TextWrapped = true,
		}, { UI.corner(8) })
		object.Activated:Connect(function()
			run(info[1])
		end)
		controls[info[1]] = { title = info[2], key = info[3], pad = info[4], button = object }
	end

	local screen = { run = run }
	local shownBoxer: Boxers.Boxer? = nil

	function screen.update(snap: Types.Snapshot)
		local active = snap.mode == "training" and snap.you ~= nil and (snap.phase == "fight" or snap.phase == "intro")
		root.Visible = active
		local you = snap.you
		if not active or not you then
			return
		end
		current = snap.dummy

		local boxer = Gear.build(you.boxerId, you.gloves, you.shoes)
		if boxer ~= shownBoxer then
			shownBoxer = boxer
			if boxer then
				for id, cells in moveRows do
					local move = boxer.moves[id]
					for index, value in {
						move.name,
						tostring(move.startup),
						tostring(move.active),
						tostring(move.recovery),
						tostring(move.damage),
						signed(Boxers.advantage(move)),
						signed(Boxers.blockAdvantage(move)),
					} do
						cells[index].Text = value
					end
				end
				local names = Boxers.combos(boxer)
				combos.Text = if #names > 0
					then "Combos: " .. table.concat(names, ",  ")
					else "No basic combos. Try after a counter hit."
			end
		end
		best.Text = if snap.bestCombo > 0 then "Best combo: " .. snap.bestCombo .. " damage" else "Land a combo to set a best"

		local input = UserInputService.PreferredInput
		for id, control in controls do
			local label = control.title
			if id == "dummy" then
				label = "Dummy: " .. (DUMMY_NAMES[snap.dummy] or snap.dummy)
			end
			if input == Enum.PreferredInput.Gamepad then
				label = label .. "  (" .. UI.padName(Enum.KeyCode.ButtonL2) .. " + D-pad " .. string.lower(control.pad) .. ")"
			elseif input ~= Enum.PreferredInput.Touch then
				label = "[" .. control.key .. "]  " .. label
			end
			control.button.Text = label
		end

		local info = snap.meter
		for index, text in { if info then info.you else "", if info then info.opponent else "" } do
			for column = 1, Config.METER_FRAMES do
				local code = string.sub(text, column, column)
				rows[index][column].BackgroundColor3 = COLORS[code] or COLORS.i
			end
		end
	end

	return screen
end

return TrainingHUD

--!strict

-- Which button does which move, and the rules for changing them. The client and the server both use
-- this, so the server accepts exactly what the menu can make.
-- Buttons are written by KeyCode name, because that is how they are saved.

local Controls = {}

-- Move id to its buttons. A move always keeps the number of buttons it has in DEFAULTS.
export type Tab = { [string]: { string } }
-- Tabs by device, "keyboard" and "pad".
export type Layout = { [string]: Tab }

Controls.DEVICES = { "keyboard", "pad" }

-- In the order they are shown.
Controls.MOVES = {
	{ id = "jab", name = "Jab" },
	{ id = "cross", name = "Cross" },
	{ id = "hook", name = "Hook" },
	{ id = "lowJab", name = "Low jab" },
	{ id = "lowCross", name = "Low cross" },
	{ id = "step", name = "Step" },
	{ id = "block", name = "Low block" },
	{ id = "getUp", name = "Get up" },
}

-- The default controls. Change them here.
local DEFAULTS: Layout = {
	keyboard = {
		jab = { "J", "MouseLeftButton" },
		cross = { "K", "MouseRightButton" },
		hook = { "F" },
		lowJab = { "U" },
		lowCross = { "I" },
		step = { "Q" },
		block = { "LeftShift", "C" },
		getUp = { "Space" },
	},
	pad = {
		jab = { "ButtonR2" },
		cross = { "ButtonR1" },
		hook = { "ButtonX" },
		lowJab = { "ButtonY" },
		lowCross = { "ButtonA" },
		step = { "ButtonB" },
		block = { "ButtonL1", "ButtonL2" },
		getUp = { "ButtonA" },
	},
}

-- The left and right one count as the same key. Layouts only ever hold the left one.
Controls.TWINS = { LeftShift = "RightShift", LeftControl = "RightControl" } :: { [string]: string }

local ALLOWED: { [string]: { [string]: boolean } } = { keyboard = {}, pad = {} }
for _, name in string.split("B C E F G H I J K L M N O P Q R T U V X Y Z", " ") do
	ALLOWED.keyboard[name] = true
end
for _, name in {
	"Zero", "Five", "Six", "Seven", "Eight", "Nine",
	"Minus", "Equals", "LeftBracket", "RightBracket", "Semicolon", "Quote", "Comma", "Period",
	"KeypadZero", "KeypadOne", "KeypadTwo", "KeypadThree", "KeypadFour",
	"KeypadFive", "KeypadSix", "KeypadSeven", "KeypadEight", "KeypadNine",
	"KeypadPeriod", "KeypadDivide", "KeypadMultiply", "KeypadMinus", "KeypadPlus",
	"Space", "LeftShift", "LeftControl",
	"MouseLeftButton", "MouseRightButton", "MouseMiddleButton",
} do
	ALLOWED.keyboard[name] = true
end
for _, name in string.split("A B X Y L1 R1 L2 R2 L3 R3", " ") do
	ALLOWED.pad["Button" .. name] = true
end

local WALKING = "for walking"
local TRAINING = "for training shortcuts"
local ROBLOX = "used by Roblox"
-- Why a button can't be picked. Anything else that isn't allowed has no special reason.
local TAKEN: { [string]: string } = {
	W = WALKING, A = WALKING, S = WALKING, D = WALKING,
	Up = WALKING, Down = WALKING, Left = WALKING, Right = WALKING,
	DPadUp = WALKING, DPadDown = WALKING, DPadLeft = WALKING, DPadRight = WALKING,
	Thumbstick1 = WALKING,
	Thumbstick2 = "for the camera",
	One = TRAINING, Two = TRAINING, Three = TRAINING, Four = TRAINING,
	Escape = ROBLOX, Slash = ROBLOX, BackSlash = ROBLOX, Tab = ROBLOX, Backquote = ROBLOX,
	Print = ROBLOX, F9 = ROBLOX, F11 = ROBLOX, F12 = ROBLOX,
	ButtonStart = ROBLOX, ButtonSelect = ROBLOX,
	Return = "for menus",
}

-- Turns the right Shift into the left one, and so on.
function Controls.same(key: string): string
	for left, right in Controls.TWINS do
		if key == right then
			return left
		end
	end
	return key
end

function Controls.isPad(key: string): boolean
	return string.find(key, "^Button") ~= nil
		or string.find(key, "^DPad") ~= nil
		or string.find(key, "^Thumbstick") ~= nil
end

function Controls.allowed(device: string, key: string): boolean
	return ALLOWED[device][Controls.same(key)] == true
end

-- Ends a sentence that starts with the button's name.
function Controls.refusal(key: string): string
	return if TAKEN[key] then "is " .. TAKEN[key] else "can't be used"
end

local function copyTab(tab: Tab): Tab
	local copy: Tab = {}
	for move, keys in tab do
		copy[move] = table.clone(keys)
	end
	return copy
end

function Controls.copy(layout: Layout): Layout
	local copy: Layout = {}
	for device, tab in layout do
		copy[device] = copyTab(tab)
	end
	return copy
end

function Controls.defaults(): Layout
	return Controls.copy(DEFAULTS)
end

-- Gives a move a new button. If another move has it, the two trade. Get up is only used on the canvas,
-- so it can share a button with a fight move and never trades.
-- Returns the move it traded with, and whether anything changed.
function Controls.assign(tab: Tab, move: string, slot: number, pressed: string): (string?, boolean)
	local key = Controls.same(pressed)
	local old = tab[move][slot]
	if old == key then
		return nil, false
	end
	local traded: string? = nil
	for other, keys in tab do
		local shares = other ~= move and (move == "getUp" or other == "getUp")
		local index = if shares then nil else table.find(keys, key)
		if index then
			keys[index] = old
			traded = other
		end
	end
	tab[move][slot] = key
	return traded, true
end

local function checkTab(device: string, given: any): Tab?
	if type(given) ~= "table" then
		return nil
	end
	for move in given do
		if type(move) ~= "string" or not DEFAULTS[device][move] then
			return nil
		end
	end
	local tab: Tab = {}
	local used: { [string]: boolean } = {}
	for move, normal in DEFAULTS[device] do
		local keys = given[move]
		if type(keys) ~= "table" then
			return nil
		end
		for index in keys do
			if type(index) ~= "number" or not normal[index] then
				return nil
			end
		end
		tab[move] = {}
		for index in normal do
			local key = keys[index]
			-- Only the left key of a pair is ever stored.
			if type(key) ~= "string" or not ALLOWED[device][key] then
				return nil
			end
			if move ~= "getUp" then
				if used[key] then
					return nil
				end
				used[key] = true
			end
			tab[move][index] = key
		end
	end
	return tab
end

-- Reads a layout from a save or a client, which can hold anything. Tabs that are missing or wrong are
-- left out, and mean the defaults. The second value is false if anything in it was wrong.
function Controls.check(given: any): (Layout, boolean)
	local layout: Layout = {}
	if type(given) ~= "table" then
		return layout, false
	end
	local good = true
	for device in given do
		if type(device) ~= "string" or not DEFAULTS[device] then
			good = false
			break
		end
	end
	for _, device in Controls.DEVICES do
		if given[device] ~= nil then
			local tab = checkTab(device, given[device])
			if tab then
				layout[device] = tab
			else
				good = false
			end
		end
	end
	return layout, good
end

-- Fills in the defaults for every tab that is left out.
function Controls.fill(layout: Layout): Layout
	local full = Controls.defaults()
	for device, tab in layout do
		full[device] = copyTab(tab)
	end
	return full
end

function Controls.isDefault(device: string, tab: Tab): boolean
	for move, keys in DEFAULTS[device] do
		if table.concat(tab[move], " ") ~= table.concat(keys, " ") then
			return false
		end
	end
	return true
end

-- Only the tabs that aren't the defaults, so new defaults still reach players who never changed theirs.
function Controls.changes(layout: Layout): Layout
	local out: Layout = {}
	for device, tab in layout do
		if not Controls.isDefault(device, tab) then
			out[device] = copyTab(tab)
		end
	end
	return out
end

return Controls

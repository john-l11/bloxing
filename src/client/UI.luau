--!strict

-- Small helpers and the palette shared by every screen.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Boxers = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Boxers"))

local UI = {}

UI.INK = Color3.fromRGB(16, 15, 19)
UI.PANEL = Color3.fromRGB(28, 26, 32)
UI.LINE = Color3.fromRGB(74, 70, 80)
UI.CREAM = Color3.fromRGB(245, 240, 230)
UI.MUTED = Color3.fromRGB(176, 170, 164)
UI.RED = Color3.fromRGB(206, 48, 54)
UI.GOLD = Color3.fromRGB(255, 204, 112)
UI.GREEN = Color3.fromRGB(98, 196, 122)

UI.HEAD = Enum.Font.Oswald
UI.BODY = Enum.Font.GothamMedium
UI.BOLD = Enum.Font.GothamBold

function UI.new(className: string, props: { [string]: any }, children: { Instance }?): any
	local object = Instance.new(className) :: any
	if object:IsA("GuiObject") then
		object.BorderSizePixel = 0
	end
	local parent = props.Parent
	for key, value in props do
		if key ~= "Parent" then
			object[key] = value
		end
	end
	if children then
		for _, child in children do
			child.Parent = object
		end
	end
	object.Parent = parent
	return object
end

function UI.label(props: { [string]: any }): TextLabel
	local label = UI.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = UI.BODY,
		TextColor3 = UI.CREAM,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local parent = props.Parent
	for key, value in props do
		if key ~= "Parent" then
			label[key] = value
		end
	end
	label.Parent = parent
	return label
end

function UI.corner(radius: number): UICorner
	return UI.new("UICorner", { CornerRadius = UDim.new(0, radius) })
end

function UI.stroke(color: Color3, thickness: number): UIStroke
	return UI.new("UIStroke", {
		Color = color,
		Thickness = thickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

local function statBar(parent: Instance, y: number, name: string, value: number, color: Color3)
	UI.label({
		Parent = parent,
		Position = UDim2.fromOffset(18, y),
		Size = UDim2.fromOffset(60, 16),
		Text = name,
		TextSize = 13,
		TextColor3 = UI.MUTED,
	})
	UI.new("Frame", {
		Parent = parent,
		Position = UDim2.fromOffset(80, y + 4),
		Size = UDim2.new(1, -98, 0, 8),
		BackgroundColor3 = UI.PANEL:Lerp(UI.LINE, 0.5),
	}, {
		UI.corner(4),
		UI.new("Frame", {
			Size = UDim2.fromScale(math.clamp(value, 0.06, 1), 1),
			BackgroundColor3 = color,
		}, { UI.corner(4) }),
	})
end

-- Five bars, each relative to the best boxer in that stat.
function UI.statBars(parent: Instance, y: number, gap: number, boxer: Boxers.Boxer, color: Color3)
	local reach, speed, power, chin, fastest = 0, 0, 0, 0, math.huge
	for _, other in Boxers.list() do
		reach = math.max(reach, other.reach)
		speed = math.max(speed, other.walkSpeed)
		power = math.max(power, other.moves.hook.damage)
		-- Defense scales damage taken, so effective stamina is what matters.
		chin = math.max(chin, other.maxStamina / other.defense)
		fastest = math.min(fastest, other.moves.jab.startup)
	end
	statBar(parent, y, "Reach", boxer.reach / reach, color)
	statBar(parent, y + gap, "Feet", boxer.walkSpeed / speed, color)
	statBar(parent, y + gap * 2, "Hands", fastest / boxer.moves.jab.startup, color)
	statBar(parent, y + gap * 3, "Power", boxer.moves.hook.damage / power, color)
	statBar(parent, y + gap * 4, "Chin", (boxer.maxStamina / boxer.defense) / chin, color)
end

-- Gamepad players move between buttons, so every menu has to start with one selected.
-- The target must already be on screen, or Roblox ignores it.
function UI.focus(target: GuiObject?)
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = target
	end
end

-- Keeps the gamepad selection inside a menu instead of wandering to whatever is behind it.
function UI.trapFocus(frame: GuiObject)
	frame.SelectionGroup = true
	frame.SelectionBehaviorUp = Enum.SelectionBehavior.Stop
	frame.SelectionBehaviorDown = Enum.SelectionBehavior.Stop
	frame.SelectionBehaviorLeft = Enum.SelectionBehavior.Stop
	frame.SelectionBehaviorRight = Enum.SelectionBehavior.Stop
end

-- The B button (circle on PlayStation) backs out of a menu. Turn the context on while the menu is open.
function UI.backButton(name: string, onBack: () -> ()): InputContext
	local context = UI.new("InputContext", { Name = name, Priority = 3000, Sink = true, Enabled = false })
	local action = UI.new("InputAction", { Name = "back", Type = Enum.InputActionType.Bool, Parent = context })
	UI.new("InputBinding", { KeyCode = Enum.KeyCode.ButtonB, Parent = action })
	action.Pressed:Connect(onBack)
	context.Parent = ReplicatedStorage
	return context
end

local KEY_NAMES: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.MouseLeftButton] = "Left click",
	[Enum.KeyCode.MouseRightButton] = "Right click",
	[Enum.KeyCode.MouseMiddleButton] = "Middle click",
	[Enum.KeyCode.LeftShift] = "Shift",
	[Enum.KeyCode.RightShift] = "Shift",
	[Enum.KeyCode.LeftControl] = "Ctrl",
	[Enum.KeyCode.RightControl] = "Ctrl",
	[Enum.KeyCode.LeftAlt] = "Alt",
	[Enum.KeyCode.RightAlt] = "Alt",
	[Enum.KeyCode.Space] = "Space",
	[Enum.KeyCode.DPadUp] = "D-pad up",
	[Enum.KeyCode.DPadDown] = "D-pad down",
	[Enum.KeyCode.DPadLeft] = "D-pad left",
	[Enum.KeyCode.DPadRight] = "D-pad right",
}
for name, short in {
	Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
	Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9",
	Period = ".", Divide = "/", Multiply = "*", Minus = "-", Plus = "+",
} do
	KEY_NAMES[(Enum.KeyCode :: any)["Keypad" .. name]] = "Num " .. short
end

-- What a player calls a key. Controller buttons follow the one connected: RT on Xbox, R2 on PlayStation.
function UI.keyName(key: Enum.KeyCode): string
	local known = KEY_NAMES[key]
	if known then
		return known
	end
	local name = string.gsub(UserInputService:GetStringForKeyCode(key), "^Button", "")
	return if name ~= "" then name else key.Name
end

-- Layouts are drawn for 1280x720 and scaled to fit the real screen.
function UI.autoScale(gui: ScreenGui, target: GuiObject)
	local scale = UI.new("UIScale", { Parent = target })
	local function fit()
		local size = gui.AbsoluteSize
		if size.X > 0 and size.Y > 0 then
			scale.Scale = math.clamp(math.min(size.X / 1280, size.Y / 720), 0.4, 1.6)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
end

return UI

--!strict

-- Small helpers and the palette shared by every screen.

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

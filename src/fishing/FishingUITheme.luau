--!nonstrict
--[[
	FishingUITheme - TEMPEST TIDE fishing design tokens and small UI helpers.

	Matches MenuTheme (parchment / dark wood / aged brass, Garamond serif).
	Contains only data + pure/layout helpers; never creates the fishing panel itself.
	Used by FishingClient.client.luau (server does not require UI).
]]

local FishingUITheme = {}

FishingUITheme.Version = "1.0.0"

FishingUITheme.Hex = {
	Midnight = "#071A20",
	DeepTeal = "#102B31",
	DarkWood = "#241B18",
	SecondaryWood = "#493329",
	WoodMid = "#3A2A20",
	ParchmentShadow = "#8F7C5B",
	ParchmentBase = "#D8C8A4",
	ParchmentHighlight = "#E7D9B9",
	ParchmentDark = "#B9A77F",
	MainInk = "#29221B",
	MutedInk = "#5B4C38",
	AgedGold = "#9A702F",
	LightAntiqueGold = "#D6B36C",
	WarmAmber = "#C8783E",
	CoolMoonTeal = "#668B95",
	DangerRed = "#8E2F24",
	DangerRedBright = "#B5442F",
	SafeGreen = "#5B6B3A",
	Brass = "#B08A45",
	BrassDark = "#6E5528",
	Rope = "#C9B27C",
}

local function hexToColor3(hex: string): Color3
	local clean = string.gsub(hex, "#", "")
	local ok, color = pcall(function()
		return Color3.fromHex("#" .. clean)
	end)
	if ok and typeof(color) == "Color3" then
		return color
	end
	local r = tonumber(string.sub(clean, 1, 2), 16) or 0
	local g = tonumber(string.sub(clean, 3, 4), 16) or 0
	local b = tonumber(string.sub(clean, 5, 6), 16) or 0
	return Color3.new(r / 255, g / 255, b / 255)
end

FishingUITheme.Palette = {}
for name, hex in pairs(FishingUITheme.Hex) do
	FishingUITheme.Palette[name] = hexToColor3(hex)
end

-- Typography (built-in Garamond serif; never upload a custom font).
do
	local okFace, face = pcall(function()
		return Font.fromEnum(Enum.Font.Garamond)
	end)
	FishingUITheme.FontFace = (okFace and face ~= nil) and face or nil

	local okGaramond, garamond = pcall(function()
		return Enum.Font.Garamond
	end)
	if okGaramond and garamond ~= nil then
		FishingUITheme.FallbackFont = garamond
	else
		local okBodoni, bodoni = pcall(function()
			return Enum.Font.Bodoni
		end)
		FishingUITheme.FallbackFont = (okBodoni and bodoni ~= nil) and bodoni or Enum.Font.SourceSans
	end
end

function FishingUITheme.applyFont(instance: Instance, textSize: number?): Instance
	if textSize ~= nil then
		pcall(function()
			(instance :: any).TextSize = textSize
		end)
	end
	if FishingUITheme.FontFace ~= nil then
		local ok = pcall(function()
			(instance :: any).FontFace = FishingUITheme.FontFace
		end)
		if ok then
			return instance
		end
	end
	pcall(function()
		(instance :: any).Font = FishingUITheme.FallbackFont
	end)
	return instance
end

-- Logical pixel sizes at the reference board; client applies UIScale.
FishingUITheme.Typography = {
	title = { size = 24, token = "MainInk" },
	heading = { size = 19, token = "MainInk" },
	body = { size = 16, token = "MutedInk" },
	small = { size = 13, token = "MutedInk" },
	label = { size = 14, token = "LightAntiqueGold" },
	number = { size = 20, token = "LightAntiqueGold" },
	button = { size = 18, token = "MainInk" },
}

FishingUITheme.Layout = {
	PanelWidth = 360,
	PanelHeight = 236,
	PanelCorner = 10,
	BorderThickness = 3,
	Padding = 14,
	LaneHeight = 26,
	SafeBandMin = 0.32, -- visual only; authoritative band comes from server/FishingMath
	SafeBandMax = 0.78,
	ToastLifetime = 2.8,
	CatchAnimationMin = 1.5,
	CatchAnimationMax = 2.5,
	BobberRadius = 0.28,
	RopeSegments = 14,
}

FishingUITheme.TensionColors = {
	Safe = FishingUITheme.Palette.SafeGreen,
	Pressure = FishingUITheme.Palette.WarmAmber,
	Danger = FishingUITheme.Palette.DangerRedBright,
	Backdrop = FishingUITheme.Palette.DarkWood,
	Needle = FishingUITheme.Palette.LightAntiqueGold,
}

FishingUITheme.RarityColors = {
	Common = FishingUITheme.Palette.CoolMoonTeal,
	Uncommon = FishingUITheme.Palette.SafeGreen,
	Rare = FishingUITheme.Palette.AgedGold,
	Epic = FishingUITheme.Palette.WarmAmber,
	Legendary = FishingUITheme.Palette.DangerRedBright,
}

-- Resolve a tension needle state from a normalized tension value and band.
-- Mirrors the visual zones only; gameplay checks stay server-side.
function FishingUITheme.tensionState(tension: number, safeMin: number?, safeMax: number?): string
	local t = if type(tension) == "number" and tension == tension then tension else 0
	if t < 0 then t = 0 elseif t > 1 then t = 1 end
	local lo = safeMin or FishingUITheme.Layout.SafeBandMin
	local hi = safeMax or FishingUITheme.Layout.SafeBandMax
	if t >= lo and t <= hi then
		return "Safe"
	elseif t > hi then
		return "Danger"
	end
	return "Pressure"
end

-- Style a frame as a parchment card with a brass/dark-wood border.
function FishingUITheme.styleParchmentFrame(frame: GuiObject, cornerRadius: number?): GuiObject
	frame.BackgroundColor3 = FishingUITheme.Palette.ParchmentBase
	frame.BorderSizePixel = 0
	local corner = frame:FindFirstChildOfClass("UICorner")
	if corner == nil then
		corner = Instance.new("UICorner")
		corner.Parent = frame
	end
	corner.CornerRadius = UDim.new(0, cornerRadius or FishingUITheme.Layout.PanelCorner)
	local stroke = frame:FindFirstChildOfClass("UIStroke")
	if stroke == nil then
		stroke = Instance.new("UIStroke")
		stroke.Parent = frame
	end
	stroke.Color = FishingUITheme.Palette.Brass
	stroke.Thickness = FishingUITheme.Layout.BorderThickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	return frame
end

-- Style a frame as dark wood with brass trim.
function FishingUITheme.styleWoodFrame(frame: GuiObject, cornerRadius: number?): GuiObject
	frame.BackgroundColor3 = FishingUITheme.Palette.DarkWood
	frame.BorderSizePixel = 0
	local corner = frame:FindFirstChildOfClass("UICorner")
	if corner == nil then
		corner = Instance.new("UICorner")
		corner.Parent = frame
	end
	corner.CornerRadius = UDim.new(0, cornerRadius or FishingUITheme.Layout.PanelCorner)
	local stroke = frame:FindFirstChildOfClass("UIStroke")
	if stroke == nil then
		stroke = Instance.new("UIStroke")
		stroke.Parent = frame
	end
	stroke.Color = FishingUITheme.Palette.Brass
	stroke.Thickness = FishingUITheme.Layout.BorderThickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	return frame
end

-- Reduced-motion aware TweenInfo factory (matches MenuTheme.tweenInfo shape).
function FishingUITheme.tweenInfo(baseDuration: number, reducedMotion: boolean?, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): TweenInfo
	local duration = if reducedMotion == true then 0 else baseDuration
	return TweenInfo.new(
		duration,
		style or Enum.EasingStyle.Quad,
		direction or Enum.EasingDirection.Out
	)
end

return FishingUITheme

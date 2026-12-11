-- The flat look of the windows: warm-dark panels with thin light borders, quiet white text and
-- one accent color, in the style of EllesmereUI. The widgets are stock Blizzard templates; the
-- functions here hide a template's art and draw the flat one instead. With EllesmereUI installed
-- its accent color and font are used, so the windows match it. Nothing here runs for the
-- Blizzard look. Calls into EllesmereUI are wrapped in pcall: a change there must not break the
-- settings.

local _, ns = ...

local Skin = {}
ns.Skin = Skin

local FLAT = "Interface\\Buttons\\WHITE8X8"
local FALLBACK_FONT = "Fonts\\FRIZQT__.TTF"

-- Colors are { r, g, b, a }.
local STYLE = {
	window = { 0.069, 0.058, 0.047, 0.96 },
	windowBorder = { 1, 1, 1, 0.08 },
	popup = { 0.069, 0.058, 0.047, 0.99 },
	popupBorder = { 1, 1, 1, 0.2 },
	panel = { 0, 0, 0, 0.2 },
	panelBorder = { 1, 1, 1, 0.06 },
	band = { 0, 0, 0, 0.15 },
	divider = { 1, 1, 1, 0.06 },
	button = { 0.089, 0.080, 0.072, 0.6 },
	buttonHover = { 0.089, 0.080, 0.072, 0.75 },
	buttonBorder = { 1, 1, 1, 0.3 },
	buttonBorderHover = { 1, 1, 1, 0.45 },
	input = { 0.030, 0.023, 0.018, 0.5 },
	inputBorder = { 1, 1, 1, 0.12 },
	dropdown = { 0.103, 0.095, 0.088, 0.9 },
	dropdownHover = { 0.103, 0.095, 0.088, 0.98 },
	dropdownBorder = { 1, 1, 1, 0.2 },
	dropdownBorderHover = { 1, 1, 1, 0.3 },
	check = { 0.112, 0.105, 0.098, 1 },
	checkBorder = { 1, 1, 1, 0.12 },
	track = { 1, 1, 1, 0.1 },
	thumb = { 1, 1, 1, 0.25 },
}

-- Text alpha per button state; the game swaps a button's font object on hover and when it is
-- disabled, so the colors live in font objects.
local TEXT_ALPHA = { normal = 0.7, highlight = 0.95, disabled = 0.3 }

-- The addon's own blue, used without EllesmereUI.
local ACCENT = { 0.2, 0.73, 1 }

-- EllesmereUI's own font has no Cyrillic or CJK letters; EllesmereUI uses the game font for these
-- client languages, and so do the settings.
local GAME_FONT_LOCALES = { ruRU = true, koKR = true, zhCN = true, zhTW = true }

local TEXTURE_GETTERS = { "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }

local fonts = {}

local function Call(object, method, ...)
	local func = object and object[method]
	if type(func) == "function" then
		return (pcall(func, object, ...))
	end
	return false
end

local function EllesmereUI()
	local eui = _G.EllesmereUI
	return type(eui) == "table" and eui or nil
end

function Skin:GetFont()
	local eui = EllesmereUI()
	if eui and type(eui.GetFontPath) == "function" and not GAME_FONT_LOCALES[GetLocale()] then
		local ok, path = pcall(eui.GetFontPath)
		if ok and type(path) == "string" and path ~= "" then
			return path
		end
	end
	return STANDARD_TEXT_FONT or FALLBACK_FONT
end

-- Accent color: selections, check marks, the title.
function Skin:AccentColor()
	local eui = EllesmereUI()
	if eui and type(eui.GetAccentColor) == "function" then
		local ok, r, g, b = pcall(eui.GetAccentColor)
		if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then
			return r, g, b
		end
	end
	return ACCENT[1], ACCENT[2], ACCENT[3]
end

-- SetFont returns false when the font file is missing; then the client font is tried, and at
-- worst the FontString keeps the font object it was created with.
function Skin:FontString(fontString, size)
	if not fontString.SetFont then
		return
	end
	if fontString:SetFont(self:GetFont(), size or 12, "") then
		return
	end
	if STANDARD_TEXT_FONT then
		fontString:SetFont(STANDARD_TEXT_FONT, size or 12, "")
	end
end

------------------------------------------------------------------------
-- Building blocks
------------------------------------------------------------------------

local function SetColor(texture, color)
	texture:SetColorTexture(color[1], color[2], color[3], color[4])
end

local function SetBackdropColors(frame, color, borderColor)
	frame:SetBackdropColor(color[1], color[2], color[3], color[4])
	frame:SetBackdropBorderColor(borderColor[1], borderColor[2], borderColor[3], borderColor[4])
end

-- Background and 1px border through the backdrop API, which any frame can take on.
local function Backdrop(frame, color, borderColor)
	if not frame.SetBackdrop then
		Mixin(frame, BackdropTemplateMixin)
		if frame.OnBackdropSizeChanged then
			frame:HookScript("OnSizeChanged", frame.OnBackdropSizeChanged)
		end
	end
	frame:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
	SetBackdropColors(frame, color, borderColor)
end

-- Hides a template's own art (it keeps setting atlases on these, so alpha, not Hide).
local function Strip(frame, keys)
	for _, key in ipairs(keys or { "Left", "Middle", "Right" }) do
		local region = frame[key]
		if type(region) == "table" and region.SetAlpha then
			region:SetAlpha(0)
		end
	end
	for _, getter in ipairs(TEXTURE_GETTERS) do
		if type(frame[getter]) == "function" then
			local texture = frame[getter](frame)
			if texture then
				texture:SetAlpha(0)
			end
		end
	end
end

local function FadeRegions(frame)
	if not frame.GetRegions then
		return
	end
	for _, region in ipairs({ frame:GetRegions() }) do
		if region.SetAlpha then
			region:SetAlpha(0)
		end
	end
end

local function Enabled(frame)
	return not frame.IsEnabled or frame:IsEnabled()
end

-- Font objects of a button, per size.
local function ButtonFonts(size)
	local set = fonts[size]
	if set then
		return set
	end
	set = {}
	for state, alpha in pairs(TEXT_ALPHA) do
		local font = CreateFont("dOutfitsFont" .. size .. state)
		if not font:SetFont(Skin:GetFont(), size, "") then
			font:SetFont(STANDARD_TEXT_FONT or FALLBACK_FONT, size, "")
		end
		font:SetTextColor(1, 1, 1, alpha)
		set[state] = font
	end
	fonts[size] = set
	return set
end

------------------------------------------------------------------------
-- Frames and widgets
------------------------------------------------------------------------

-- The settings window, with a band under its title.
function Skin:Window(frame, headerHeight)
	Backdrop(frame, STYLE.window, STYLE.windowBorder)
	local band = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
	band:SetPoint("TOPLEFT", 1, -1)
	band:SetPoint("TOPRIGHT", -1, -1)
	band:SetHeight(headerHeight - 1)
	SetColor(band, STYLE.band)
	local line = frame:CreateTexture(nil, "BORDER")
	line:SetPoint("TOPLEFT", 1, -headerHeight)
	line:SetPoint("TOPRIGHT", -1, -headerHeight)
	line:SetHeight(1)
	SetColor(line, STYLE.divider)
end

-- Inner panels: the lists.
function Skin:Panel(frame)
	Backdrop(frame, STYLE.panel, STYLE.panelBorder)
end

-- A list that opens over the page.
function Skin:Popup(frame)
	Backdrop(frame, STYLE.popup, STYLE.popupBorder)
end

function Skin:Button(button)
	Strip(button)
	Backdrop(button, STYLE.button, STYLE.buttonBorder)
	local set = ButtonFonts(12)
	Call(button, "SetNormalFontObject", set.normal)
	Call(button, "SetHighlightFontObject", set.highlight)
	Call(button, "SetDisabledFontObject", set.disabled)
	button:HookScript("OnEnter", function(self)
		if Enabled(self) then
			SetBackdropColors(self, STYLE.buttonHover, STYLE.buttonBorderHover)
		end
	end)
	button:HookScript("OnLeave", function(self)
		SetBackdropColors(self, STYLE.button, STYLE.buttonBorder)
	end)
end

-- Draws lines on a button; they brighten under the mouse. Each line is { point, x, y, point, x, y }.
local function Lines(button, lines)
	if not button.CreateLine then
		return
	end
	local drawn = {}
	for index, ends in ipairs(lines) do
		local line = button:CreateLine(nil, "ARTWORK")
		line:SetThickness(1.5)
		line:SetColorTexture(1, 1, 1, 0.55)
		line:SetStartPoint(ends[1], button, ends[2], ends[3])
		line:SetEndPoint(ends[4], button, ends[5], ends[6])
		drawn[index] = line
	end
	button:HookScript("OnEnter", function(self)
		for _, line in ipairs(drawn) do
			line:SetColorTexture(1, 1, 1, Enabled(self) and 0.95 or 0.55)
		end
	end)
	button:HookScript("OnLeave", function()
		for _, line in ipairs(drawn) do
			line:SetColorTexture(1, 1, 1, 0.55)
		end
	end)
end

-- A thin cross, like EllesmereUI's close icon.
function Skin:CloseButton(button)
	Strip(button)
	Lines(button, { { "TOPLEFT", 9, -9, "BOTTOMRIGHT", -9, 9 }, { "TOPRIGHT", -9, -9, "BOTTOMLEFT", 9, 9 } })
end

-- A chevron in a flat box (the arrows that move a rule up and down).
function Skin:ArrowButton(button)
	Strip(button)
	Backdrop(button, STYLE.button, STYLE.buttonBorder)
	Lines(button, { { "CENTER", -4, 2, "CENTER", 0, -2 }, { "CENTER", 0, -2, "CENTER", 4, 2 } })
end

-- A chevron pointing up or down in a flat box.
function Skin:Chevron(button, up)
	Strip(button)
	Backdrop(button, STYLE.button, STYLE.buttonBorder)
	local s = up and -1 or 1
	Lines(button, { { "CENTER", -4, 2 * s, "CENTER", 0, -2 * s }, { "CENTER", 0, -2 * s, "CENTER", 4, 2 * s } })
end

function Skin:EditBox(editBox)
	Strip(editBox)
	Backdrop(editBox, STYLE.input, STYLE.inputBorder)
	Call(editBox, "SetTextInsets", 6, 6, 0, 0)
	if editBox.SetFont and editBox:SetFont(self:GetFont(), 12, "") then
		editBox:SetTextColor(1, 1, 1, 0.9)
	end
end

-- A square box with an accent square inside when checked, like EllesmereUI's checkbox.
function Skin:CheckBox(check)
	Strip(check)
	local box = check:CreateTexture(nil, "BACKGROUND", nil, 2)
	box:SetSize(16, 16)
	box:SetPoint("CENTER")
	SetColor(box, STYLE.check)
	local edge = check:CreateTexture(nil, "BACKGROUND", nil, 1)
	edge:SetPoint("TOPLEFT", box, "TOPLEFT", -1, 1)
	edge:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 1, -1)
	SetColor(edge, STYLE.checkBorder)
	local r, g, b = self:AccentColor()
	for setter, color in pairs({ SetCheckedTexture = { r, g, b, 1 }, SetDisabledCheckedTexture = { 1, 1, 1, 0.3 } }) do
		if Call(check, setter, FLAT) then
			local getter = setter:gsub("^Set", "Get")
			local mark = check[getter] and check[getter](check)
			if mark then
				mark:ClearAllPoints()
				mark:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3)
				mark:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
				mark:SetVertexColor(color[1], color[2], color[3], color[4])
			end
		end
	end
	if check.Text then
		self:FontString(check.Text, 12)
		check.Text:SetTextColor(1, 1, 1, 0.85)
	end
end

function Skin:Dropdown(dropdown)
	if dropdown.Background then
		dropdown.Background:SetAlpha(0)
	end
	Backdrop(dropdown, STYLE.dropdown, STYLE.dropdownBorder)
	if dropdown.Arrow then
		Call(dropdown.Arrow, "SetDesaturated", true)
		Call(dropdown.Arrow, "SetVertexColor", 1, 1, 1, 0.6)
	end
	if dropdown.Text then
		self:FontString(dropdown.Text, 12)
		dropdown.Text:SetTextColor(1, 1, 1, 0.8)
	end
	dropdown:HookScript("OnEnter", function(self)
		SetBackdropColors(self, STYLE.dropdownHover, STYLE.dropdownBorderHover)
	end)
	dropdown:HookScript("OnLeave", function(self)
		SetBackdropColors(self, STYLE.dropdown, STYLE.dropdownBorder)
	end)
end

-- A thin track with a light thumb; the template's arrows stay, toned down.
function Skin:ScrollBar(scrollBar)
	local track = scrollBar.Track
	if type(track) == "table" and track.CreateTexture then
		FadeRegions(track)
		local line = track:CreateTexture(nil, "BACKGROUND")
		line:SetPoint("TOP")
		line:SetPoint("BOTTOM")
		line:SetWidth(4)
		SetColor(line, STYLE.track)
		local thumb = track.Thumb
		if type(thumb) == "table" and thumb.CreateTexture then
			FadeRegions(thumb)
			local fill = thumb:CreateTexture(nil, "ARTWORK")
			fill:SetPoint("TOP")
			fill:SetPoint("BOTTOM")
			fill:SetWidth(4)
			SetColor(fill, STYLE.thumb)
		end
	end
	for _, key in ipairs({ "Back", "Forward" }) do
		local stepper = scrollBar[key]
		if type(stepper) == "table" and stepper.GetRegions then
			for _, region in ipairs({ stepper:GetRegions() }) do
				if region.SetDesaturated then
					region:SetDesaturated(true)
					region:SetVertexColor(1, 1, 1, 0.5)
				end
			end
		end
	end
end

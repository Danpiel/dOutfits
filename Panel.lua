-- The list of sets: a tab on the character window opens it beside the window, and it opens by
-- itself at the banker. Click a set to put it on, drag it to an action bar, right click for more;
-- at the banker every set has "Put on", "To bank" and "Take". The list follows the look of the
-- settings: flat (EllesmereUI's colors and font when it is installed) or the game's own.

local _, ns = ...
local L = ns.L

local Panel = {}
ns.Panel = Panel

local Inventory = ns.Inventory
local Engine = ns.Engine
local Bank = ns.Bank
local Skin = ns.Skin
local Guard = ns.Guard

local WIDTH, HEADER, ROW, FOOTER, PAD = 300, 34, 38, 40, 8
local BANK_BUTTON = 66
local GREEN, RED, GREY, BLUE = "|cFF33DD33", "|cFFFF4444", "|cFF999999", "|cFF66BBFF"
local QUESTION_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local function Flat()
	return ns.Options:Style() ~= "blizzard"
end

local function Accent()
	if Flat() then
		local r, g, b = Skin:AccentColor()
		return r, g, b
	end
	return 1, 0.82, 0
end

local function Hex(r, g, b)
	return string.format("|cFF%02X%02X%02X", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

------------------------------------------------------------------------
-- Widgets
------------------------------------------------------------------------

local function Text(parent, size, template)
	local text = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
	if Flat() then
		Skin:FontString(text, size or 12)
	end
	text:SetJustifyH("LEFT")
	return text
end

local function Button(parent, label, width, onClick)
	local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	button:SetSize(width, 20)
	button:SetText(label)
	button:SetScript("OnClick", onClick and Guard(onClick))
	if Flat() then
		Skin:Button(button)
	end
	return button
end

local function Tooltip(owner, title, ...)
	local lines = { ... }
	owner:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(title, 1, 1, 1)
		for _, line in ipairs(lines) do
			GameTooltip:AddLine(line, nil, nil, nil, true)
		end
		GameTooltip:Show()
	end)
	owner:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
end

------------------------------------------------------------------------
-- The tab on the character window
------------------------------------------------------------------------

-- The list opens from a tab in the character window's own row of tabs, after the last one shown,
-- other addons' tabs included (GearSetImprover adds its tab the same way). On WoW Forever the row
-- runs down the window's right edge and the tab is the game's own side tab; EllesmereUI can lay
-- the row along the bottom, and there the tab takes its flat look. A client without the row
-- (Retail) gets the tab beside the window.

local TAB_TEMPLATE = "LargeSideTabButtonTemplate"
-- Tabs of other addons that join the row without being its children.
local OTHER_TABS = { "TalentsForeverBookCharacterTab" }
local NATIVE_PARTS = { "Background", "Icon", "Mask", "SelectedTexture", "TabGlow", "HighlightTexture" }
local FLAT_PARTS = { "flatBack", "flatWash", "flatLine", "flatIcon", "flatLabel" }
local FLAT_PAD, FLAT_ICON, FLAT_GAP = 10, 16, 5

local function TabRow()
	local sheet = _G.CharacterFrame
	return sheet and (sheet.ModeTabs or _G.CharacterFrameModeTabs)
end

-- An anchor that hangs one tab after another, across the row or down it.
local function Chained(horizontal, point, relativePoint)
	if horizontal then
		return (point == "LEFT" or point == "TOPLEFT" or point == "BOTTOMLEFT")
			and (relativePoint == "RIGHT" or relativePoint == "TOPRIGHT" or relativePoint == "BOTTOMRIGHT")
	end
	return (point == "TOPLEFT" or point == "TOP" or point == "TOPRIGHT")
		and (relativePoint == "BOTTOMLEFT" or relativePoint == "BOTTOM" or relativePoint == "BOTTOMRIGHT")
end

-- True when the first anchor of frame leads, through other frames, to target: hanging target on
-- frame would make a loop.
local function DependsOn(frame, target)
	for _ = 1, 32 do
		local _, relative = frame:GetPoint(1)
		if relative == target then
			return true
		elseif type(relative) ~= "table" or not relative.GetPoint then
			return false
		end
		frame = relative
	end
	return true
end

-- Whether the row runs across (EllesmereUI's bottom row) or down (the game's side tabs).
local function Horizontal(row, previous, last)
	if previous then
		local point, relative, relativePoint, x, y = last:GetPoint(1)
		if relative == previous then
			if Chained(true, point, relativePoint) then
				return true
			elseif Chained(false, point, relativePoint) then
				return false
			end
		end
		local point2, relative2, relativePoint2, x2, y2 = previous:GetPoint(1)
		if relative and relative == relative2 and point == point2 and relativePoint == relativePoint2 then
			local dx, dy = math.abs((x or 0) - (x2 or 0)), math.abs((y or 0) - (y2 or 0))
			if dx > 5 and dx > dy then
				return true
			elseif dy > 5 and dy > dx then
				return false
			end
		end
		local left, top, left2, top2 = last:GetLeft(), last:GetTop(), previous:GetLeft(), previous:GetTop()
		if left and top and left2 and top2 then
			local dx, dy = math.abs(left - left2), math.abs(top - top2)
			if dx > 5 and dx > dy then
				return true
			elseif dy > 5 then
				return false
			end
		end
	end
	-- One tab shown: the row's own place tells. EllesmereUI hangs it under the window.
	local point, _, relativePoint = row:GetPoint(1)
	return point == "TOPLEFT" and relativePoint == "BOTTOMLEFT"
end

-- The tab to hang ours after and how (point, relative point, x, y), and the row's direction.
-- Nothing when the window has no row of tabs.
local function TabSlot(tab)
	local row = TabRow()
	if not row then
		return nil
	end
	local stock, previous, last = {}, nil, nil
	if type(row.Tabs) == "table" then
		for _, other in ipairs(row.Tabs) do
			stock[other] = true
			if other ~= tab and other:IsShown() then
				previous, last = last, other
			end
		end
	end
	if not last then
		return nil
	end
	local horizontal = Horizontal(row, previous, last)
	local point, relativePoint, x, y = "TOPLEFT", "BOTTOMLEFT", 0, -2
	if horizontal then
		point, relativePoint, x, y = "TOPLEFT", "TOPRIGHT", 1, 0
	end
	-- The gap the row leaves between the game's own tabs.
	if previous then
		local lastPoint, relative, lastRelativePoint, lastX, lastY = last:GetPoint(1)
		local previousPoint, previousRelative, previousRelativePoint, previousX, previousY = previous:GetPoint(1)
		if relative == previous and Chained(horizontal, lastPoint, lastRelativePoint) then
			point, relativePoint, x, y = lastPoint, lastRelativePoint, lastX or 0, lastY or 0
		elseif relative and relative == previousRelative and lastPoint == previousPoint and lastRelativePoint == previousRelativePoint then
			-- Every tab hangs from one place (EllesmereUI): the gap is what the steps leave.
			if horizontal then
				local gap = (lastX or 0) - (previousX or 0) - previous:GetWidth()
				if gap >= 0 and gap <= 20 then
					x = gap
				end
			else
				local gap = (lastY or 0) - (previousY or 0) + previous:GetHeight()
				if gap >= -20 and gap <= 10 then
					y = gap
				end
			end
		end
	end
	-- Tabs other addons have hung after it come first.
	local others = { row:GetChildren() }
	for _, name in ipairs(OTHER_TABS) do
		others[#others + 1] = _G[name]
	end
	local passed, found = {}, true
	while found do
		found = false
		for _, other in ipairs(others) do
			if other ~= tab and not stock[other] and not passed[other] and other:IsShown() then
				local otherPoint, relative, otherRelativePoint = other:GetPoint(1)
				if relative == last and Chained(horizontal, otherPoint, otherRelativePoint) and not DependsOn(other, tab) then
					passed[other] = true
					last, found = other, true
					break
				end
			end
		end
	end
	return last, point, relativePoint, x, y, horizontal
end

-- EllesmereUI's bottom row: low flat tabs with a label.
local function FlatRow(horizontal, last)
	if not horizontal or not last then
		return false
	end
	local height = last:GetHeight() or 0
	return height >= 16 and height <= 38
end

-- The font of a label on the tab before ours, so the flat tab reads like its neighbours.
local function NeighbourFont(last)
	for _, region in ipairs({ last:GetRegions() }) do
		if region.GetObjectType and region:GetObjectType() == "FontString" and region:IsShown() then
			local text = region:GetText()
			local font, size, flags = region:GetFont()
			if text and text ~= "" and font and size and size > 0 then
				return font, size, flags
			end
		end
	end
end

local function HideParts(tab, parts)
	for _, key in ipairs(parts) do
		if tab[key] then
			tab[key]:Hide()
		end
	end
end

-- The right edge of the character window past the tabs that run down its side, in screen units;
-- and the window's own right edge.
local function SheetEdge(sheet)
	local right = sheet:GetRight()
	if not right then
		return nil
	end
	local edge = right * sheet:GetEffectiveScale()
	local tab = Panel.tab
	if tab and not tab.horizontal then
		local frames = { tab }
		local row = TabRow()
		if row and row:IsShown() then
			for _, child in ipairs({ row:GetChildren() }) do
				frames[#frames + 1] = child
			end
			for _, name in ipairs(OTHER_TABS) do
				frames[#frames + 1] = _G[name]
			end
		end
		for _, frame in ipairs(frames) do
			local frameRight = frame:IsVisible() and frame:GetRight()
			if frameRight then
				edge = math.max(edge, frameRight * frame:GetEffectiveScale())
			end
		end
	end
	return edge, right
end

local function HangTab(tab, point, relative, relativePoint, x, y)
	if tab:GetNumPoints() == 1 then
		local p, r, rp, px, py = tab:GetPoint(1)
		if p == point and r == relative and rp == relativePoint
			and math.abs((px or 0) - x) < 0.5 and math.abs((py or 0) - y) < 0.5 then
			return
		end
	end
	tab:ClearAllPoints()
	tab:SetPoint(point, relative, relativePoint, x, y)
end

function Panel:StyleTab(flat, last)
	local tab = self.tab
	tab.flat = flat
	if flat then
		HideParts(tab, NATIVE_PARTS)
		if not tab.flatBack then
			tab.flatBack = tab:CreateTexture(nil, "BACKGROUND", nil, -8)
			tab.flatBack:SetAllPoints()
			tab.flatBack:SetColorTexture(0.068, 0.056, 0.052, 1)
			tab.flatWash = tab:CreateTexture(nil, "ARTWORK", nil, -6)
			tab.flatWash:SetAllPoints()
			tab.flatWash:SetColorTexture(1, 1, 1, 0.04)
			tab.flatWash:SetBlendMode("ADD")
			tab.flatLine = tab:CreateTexture(nil, "OVERLAY", nil, 6)
			tab.flatLine:SetColorTexture(1, 1, 1, 1)
			tab.flatLine:SetHeight(1)
			tab.flatLine:SetPoint("BOTTOMLEFT")
			tab.flatLine:SetPoint("BOTTOMRIGHT")
			tab.flatIcon = tab:CreateTexture(nil, "ARTWORK")
			tab.flatIcon:SetSize(FLAT_ICON, FLAT_ICON)
			tab.flatIcon:SetPoint("LEFT", FLAT_PAD, 0)
			tab.flatIcon:SetTexture(ns.ICON)
			tab.flatIcon:SetTexCoord(0.04, 0.96, 0.04, 0.96)
			tab.flatLabel = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			tab.flatLabel:SetPoint("LEFT", tab.flatIcon, "RIGHT", FLAT_GAP, 0)
		end
		local font, size, flags = NeighbourFont(last)
		if not (font and tab.flatLabel:SetFont(font, size, flags or "")) then
			Skin:FontString(tab.flatLabel, size or 11)
		end
		tab.flatLabel:SetText("dOutfits")
		tab.flatBack:Show()
		tab.flatIcon:Show()
		tab:SetHeight(last:GetHeight())
		return
	end
	HideParts(tab, FLAT_PARTS)
	local width, height
	if tab.native then
		width, height = tab.nativeWidth, tab.nativeHeight
	elseif last then
		width, height = last:GetSize()
	end
	if not (width and height and width > 10 and height > 10) then
		width, height = 43, 55
	end
	tab:SetSize(width, height)
	tab.Background:Show()
	if tab.Mask then
		tab.Mask:Show()
	end
	tab.Icon:SetTexture(ns.ICON)
	tab.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	if tab.native then
		if tab.SetFillToInterior then
			tab:SetFillToInterior(true, 50)
		else
			tab.fillToInterior = true
			tab.Icon:SetSize(50, 50)
		end
	else
		tab.Icon:SetSize(math.min(width, height) - 9, math.min(width, height) - 9)
	end
	tab.Icon:Show()
end

-- In EllesmereUI's bottom row the label goes when the tab would run past the window's edge.
function Panel:FitTab()
	local tab = self.tab
	local wide = math.ceil(FLAT_PAD + FLAT_ICON + FLAT_GAP + (tab.flatLabel:GetStringWidth() or 0) + FLAT_PAD)
	local fits = true
	local row = TabRow()
	local left, right = tab:GetLeft(), row and row:GetRight()
	if left and right then
		local scale = tab:GetEffectiveScale()
		fits = (left + wide) * scale <= right * row:GetEffectiveScale() + 1
	end
	tab.flatLabel:SetShown(fits)
	tab:SetWidth(fits and wide or FLAT_PAD + FLAT_ICON + FLAT_PAD)
end

-- Selected while the list is open.
function Panel:SyncTab()
	local tab = self.tab
	if not tab then
		return
	end
	local open = self.frame and self.frame:IsShown() or false
	if tab.flat then
		local lit = open or tab.hovered or false
		HideParts(tab, NATIVE_PARTS)
		tab.flatLine:SetShown(open)
		tab.flatWash:SetShown(lit)
		tab.flatLabel:SetTextColor(1, 1, 1, lit and 1 or 0.5)
		tab.flatIcon:SetAlpha(lit and 1 or 0.85)
		return
	end
	if tab.SetChecked then
		tab:SetChecked(open)
	end
	if tab.SelectedTexture then
		tab.SelectedTexture:SetShown(open)
	end
	-- The game's side tab may put its own picture back when it is checked.
	tab.Icon:SetTexture(ns.ICON)
	tab.Icon:Show()
end

function Panel:PlaceTab()
	local tab = self.tab
	if not tab then
		return
	end
	local last, point, relativePoint, x, y, horizontal = TabSlot(tab)
	tab.horizontal = horizontal or false
	local flat = FlatRow(horizontal, last)
	self:StyleTab(flat, last)
	if last then
		local scale = last:GetScale()
		if scale and scale > 0 and math.abs(tab:GetScale() - scale) > 0.001 then
			tab:SetScale(scale)
		end
		HangTab(tab, point, last, relativePoint, x, y)
		local level = last:GetFrameLevel()
		if level and tab:GetFrameLevel() ~= level then
			tab:SetFrameLevel(level)
		end
	else
		HangTab(tab, "TOPLEFT", _G.CharacterFrame, "TOPRIGHT", 2, -40)
	end
	tab:Show()
	if flat then
		self:FitTab()
	end
	self:SyncTab()
	-- The list beside the window keeps clear of the tabs.
	if self.frame and self.frame:IsShown() and self.docked then
		self:Place()
	end
end

-- Many changes to the row come in one frame: they are laid out once, after the row's own layout.
function Panel:QueueTab()
	if self.tabQueued then
		return
	end
	self.tabQueued = true
	C_Timer.After(0, Guard(function()
		Panel.tabQueued = false
		Panel:PlaceTab()
	end))
end

local function TabClick(button)
	if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then
		PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
	end
	if button == "RightButton" then
		ns.Options:Open()
	else
		Panel:Toggle()
	end
	Panel:SyncTab()
end

function Panel:CreateTab()
	local sheet = _G.CharacterFrame
	if self.tab or not sheet then
		return
	end
	local row = TabRow()
	local parent = row or sheet
	local tab
	local known = not (C_XMLUtil and C_XMLUtil.GetTemplateInfo) or C_XMLUtil.GetTemplateInfo(TAB_TEMPLATE) ~= nil
	if known then
		local ok, made = pcall(CreateFrame, "Frame", "dOutfitsSheetTab", parent, TAB_TEMPLATE)
		if ok and made and made.Icon and made.Background and made.SetChecked then
			tab = made
			tab.native = true
			tab.nativeWidth, tab.nativeHeight = tab:GetSize()
		elseif ok and made then
			made:Hide()
		end
	end
	if not tab then
		tab = CreateFrame("CheckButton", "dOutfitsSheetTab", parent)
		tab.Background = tab:CreateTexture(nil, "BACKGROUND")
		tab.Background:SetAllPoints()
		tab.Background:SetColorTexture(0, 0, 0, 0.6)
		tab.Icon = tab:CreateTexture(nil, "ARTWORK")
		tab.Icon:SetPoint("CENTER")
		tab.SelectedTexture = tab:CreateTexture(nil, "OVERLAY")
		tab.SelectedTexture:SetAllPoints(tab.Icon)
		tab.SelectedTexture:SetColorTexture(1, 0.82, 0, 0.25)
		tab.SelectedTexture:Hide()
		tab.HighlightTexture = tab:CreateTexture(nil, "OVERLAY", nil, 1)
		tab.HighlightTexture:SetAllPoints(tab.Icon)
		tab.HighlightTexture:SetColorTexture(1, 1, 1, 0.15)
		tab.HighlightTexture:Hide()
	end
	self.tab = tab

	-- The game's side tab answers the left button through its own handler; the right button
	-- (and every button of the plain tab) comes here directly.
	if tab.native and tab.SetCustomOnMouseUpHandler then
		tab:SetCustomOnMouseUpHandler(Guard(function(_, button, upInside)
			if button == "LeftButton" and upInside then
				TabClick(button)
			end
		end))
		tab:HookScript("OnMouseUp", Guard(function(self, button)
			if button == "RightButton" and self:IsMouseOver() then
				TabClick(button)
			end
		end))
	elseif tab.RegisterForClicks then
		tab:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		tab:SetScript("OnClick", Guard(function(_, button)
			TabClick(button)
		end))
	else
		tab:EnableMouse(true)
		tab:HookScript("OnMouseUp", Guard(function(self, button)
			if self:IsMouseOver() then
				TabClick(button)
			end
		end))
	end
	tab:HookScript("OnEnter", Guard(function(self)
		self.hovered = true
		if not self.flat and self.HighlightTexture then
			self.HighlightTexture:Show()
		end
		Panel:SyncTab()
		GameTooltip:SetOwner(self, self.horizontal and "ANCHOR_TOP" or "ANCHOR_RIGHT")
		GameTooltip:SetText("dOutfits", 1, 1, 1)
		GameTooltip:AddLine(L["Click: the list of sets"], nil, nil, nil, true)
		GameTooltip:AddLine(L["Right click: rules"], nil, nil, nil, true)
		GameTooltip:Show()
	end))
	tab:HookScript("OnLeave", Guard(function(self)
		self.hovered = false
		if self.HighlightTexture then
			self.HighlightTexture:Hide()
		end
		Panel:SyncTab()
		GameTooltip:Hide()
	end))

	-- The row is laid out again when the window opens, when a tab shows or hides, and when a
	-- skin (EllesmereUI) rebuilds it.
	if type(sheet.UpdateTabLayout) == "function" then
		hooksecurefunc(sheet, "UpdateTabLayout", function()
			Panel:QueueTab()
		end)
	end
	sheet:HookScript("OnShow", Guard(function()
		Panel:PlaceTab()
		Panel:QueueTab()
	end))
	sheet:HookScript("OnSizeChanged", function()
		Panel:QueueTab()
	end)
	if row then
		row:HookScript("OnShow", function()
			Panel:QueueTab()
		end)
		row:HookScript("OnSizeChanged", function()
			Panel:QueueTab()
		end)
	end
	-- Some addons add their tab a moment after the login.
	C_Timer.After(1.1, Guard(function()
		Panel:PlaceTab()
	end))
	self:PlaceTab()
end

------------------------------------------------------------------------
-- The window
------------------------------------------------------------------------

function Panel:CreateFrame()
	if self.frame then
		return self.frame
	end
	local flat = Flat()
	local frame = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
	frame:SetWidth(WIDTH)
	frame:SetFrameStrata("HIGH")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:Hide()
	if flat then
		Skin:Window(frame, HEADER)
	else
		frame:SetBackdrop({
			bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true, tileSize = 16, edgeSize = 16,
			insets = { left = 4, right = 4, top = 4, bottom = 4 },
		})
		frame:SetBackdropColor(0.05, 0.05, 0.05, 0.94)
		frame:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
	end
	frame:SetScript("OnDragStart", function(self)
		self:StartMoving()
	end)
	frame:SetScript("OnDragStop", Guard(function(self)
		self:StopMovingOrSizing()
		if self.SetUserPlaced then
			self:SetUserPlaced(false)
		end
		local point, _, _, x, y = self:GetPoint(1)
		ns.char.panel = { point = point or "CENTER", x = math.floor((x or 0) + 0.5), y = math.floor((y or 0) + 0.5) }
		Panel.docked = false
	end))
	frame:SetScript("OnShow", Guard(function()
		Panel:Refresh()
		Panel:SyncTab()
	end))
	frame:SetScript("OnHide", Guard(function()
		Panel:SyncTab()
	end))

	local title = Text(frame, 14, "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 12, -10)
	title:SetText("dOutfits")
	if flat then
		title:SetTextColor(1, 1, 1, 0.95)
	end

	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetSize(26, 26)
	close:SetPoint("TOPRIGHT", -4, -4)
	close:SetScript("OnClick", function()
		frame:Hide()
	end)
	if flat then
		Skin:CloseButton(close)
	end

	local rules = Button(frame, L["Rules"], 76, function()
		ns.Options:Open()
	end)
	rules:SetPoint("RIGHT", close, "LEFT", -4, 0)
	Tooltip(rules, L["Rules"], L["When to put which set on by itself."])

	local auto = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
	auto:SetSize(22, 22)
	auto:SetPoint("RIGHT", rules, "LEFT", -48, 0)
	auto.Text:SetText(L["Auto"])
	auto:SetScript("OnClick", Guard(function(self)
		Engine:SetEnabled(self:GetChecked() and true or false)
	end))
	if flat then
		Skin:CheckBox(auto)
	end
	Tooltip(auto, L["Automatic changes"], L["Rules put sets on and take them off by themselves."])
	frame.auto = auto

	local empty = Text(frame, 12, "GameFontDisable")
	empty:SetPoint("TOPLEFT", PAD + 4, -HEADER - 10)
	empty:SetPoint("RIGHT", -PAD - 4, 0)
	empty:SetText(L["No equipment sets yet. Make them in the game's equipment manager (on the character sheet) or with another addon."])
	empty:SetWordWrap(true)
	frame.empty = empty

	local hint = Text(frame, 11, "GameFontHighlightSmall")
	hint:SetPoint("BOTTOMLEFT", PAD + 4, 8)
	hint:SetPoint("RIGHT", -PAD - 4, 0)
	hint:SetWordWrap(true)
	hint:SetTextColor(1, 1, 1, 0.55)
	frame.hint = hint

	frame.rows = {}
	self.frame = frame
	-- Escape closes it. The name always points at the window in use (it is built again when the
	-- look changes).
	_G.dOutfitsPanel = frame
	if UISpecialFrames and not self.escape then
		self.escape = true
		tinsert(UISpecialFrames, "dOutfitsPanel")
	end
	return frame
end

-- Drops the window, to be built again in the look the player chose.
function Panel:Rebuild()
	local shown = self.frame and self.frame:IsShown()
	if self.frame then
		self.frame:Hide()
		self.frame = nil
	end
	if shown then
		self:Show()
	end
end

------------------------------------------------------------------------
-- Rows
------------------------------------------------------------------------

local function RulesOfSet(setID)
	local list, active = {}, false
	local matching = {}
	for _, rule in ipairs(Engine.matching or {}) do
		matching[rule.id] = true
	end
	for _, rule in ipairs(Engine:Rules()) do
		if rule.enabled and Engine:RuleSetID(rule) == setID then
			list[#list + 1] = rule
			active = active or matching[rule.id] or false
		end
	end
	return list, active
end

local function StatusText(set)
	local counts = Inventory.SetCounts(set.id)
	local parts = {}
	if set.equipped then
		parts[#parts + 1] = GREEN .. L["worn"] .. "|r"
	elseif counts.bank > 0 then
		parts[#parts + 1] = BLUE .. string.format(L["in the bank: %d of %d"], counts.bank, counts.total) .. "|r"
	elseif Bank:IsBanked(set.name) then
		parts[#parts + 1] = BLUE .. L["in the bank"] .. "|r"
	elseif counts.missing > 0 then
		parts[#parts + 1] = RED .. string.format(L["missing: %d"], counts.missing) .. "|r"
	elseif counts.equip > 0 then
		parts[#parts + 1] = GREY .. string.format(L["%d of %d worn"], counts.equip, counts.total) .. "|r"
	else
		parts[#parts + 1] = GREY .. L["in the bags"] .. "|r"
	end
	local rules, active = RulesOfSet(set.id)
	if active then
		parts[#parts + 1] = Hex(Accent()) .. L["on by a rule"] .. "|r"
	elseif #rules > 0 then
		parts[#parts + 1] = GREY .. string.format(L["rules: %d"], #rules) .. "|r"
	end
	return table.concat(parts, GREY .. "  ·  |r"), counts
end

local function ShowRowTooltip(row)
	local set = row.set
	if not set then
		return
	end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	local ok = pcall(GameTooltip.SetEquipmentSet, GameTooltip, set.id)
	if not ok then
		GameTooltip:SetText(set.name, 1, 1, 1)
	end
	local counts = Inventory.SetCounts(set.id)
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(string.format(L["Worn %d, in the bags %d, in the bank %d, missing %d."],
		counts.equip, counts.bag, counts.bank, counts.missing), 0.8, 0.8, 0.8, true)
	local rules = RulesOfSet(set.id)
	for _, rule in ipairs(rules) do
		GameTooltip:AddLine(L["Rule:"] .. " " .. Engine:Describe(rule), 0.6, 0.8, 1, true)
	end
	GameTooltip:AddLine(L["Click: put on. Drag: to an action bar. Right click: more."], 0.6, 0.6, 0.6, true)
	GameTooltip:Show()
end

local function OpenMenu(row)
	local set = row.set
	if not set or not (MenuUtil and MenuUtil.CreateContextMenu) then
		return
	end
	MenuUtil.CreateContextMenu(row, function(_, root)
		root:CreateTitle(set.name)
		root:CreateButton(L["Put on"], Guard(function()
			Engine:EquipSet(set.id)
		end))
		local deposit = root:CreateButton(L["Put into the bank"], Guard(function()
			Bank:Deposit(set.id, IsShiftKeyDown())
		end))
		local withdraw = root:CreateButton(L["Take from the bank"], Guard(function()
			Bank:Withdraw(set.id)
		end))
		if not Inventory.bankOpen then
			if deposit and deposit.SetEnabled then
				deposit:SetEnabled(false)
			end
			if withdraw and withdraw.SetEnabled then
				withdraw:SetEnabled(false)
			end
		end
		root:CreateButton(L["New rule for this set"], Guard(function()
			ns.Options:NewRuleForSet(set.id)
		end))
	end)
end

function Panel:Row(index)
	local frame = self.frame
	local row = frame.rows[index]
	if row then
		return row
	end
	local flat = Flat()
	row = CreateFrame("Button", nil, frame)
	row:SetHeight(ROW)
	row:SetPoint("TOPLEFT", PAD, -HEADER - 6 - (index - 1) * ROW)
	row:SetPoint("RIGHT", frame, "RIGHT", -PAD, 0)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:RegisterForDrag("LeftButton")

	local highlight = row:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.07)

	row.mark = row:CreateTexture(nil, "ARTWORK")
	row.mark:SetPoint("TOPLEFT", 0, -3)
	row.mark:SetPoint("BOTTOMLEFT", 0, 3)
	row.mark:SetWidth(3)

	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(ROW - 8, ROW - 8)
	row.icon:SetPoint("LEFT", 7, 0)
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	row.take = Button(row, L["Take"], BANK_BUTTON, function()
		Bank:Withdraw(row.set and row.set.id)
	end)
	row.take:SetPoint("RIGHT", -2, 0)
	Tooltip(row.take, L["Take from the bank"], L["Moves the set's items from the bank into your bags."])
	row.deposit = Button(row, L["To bank"], BANK_BUTTON, function()
		Bank:Deposit(row.set and row.set.id, IsShiftKeyDown())
	end)
	row.deposit:SetPoint("RIGHT", row.take, "LEFT", -4, 0)
	Tooltip(row.deposit, L["Put into the bank"], L["Moves the set's items from your bags into the bank. Worn items stay on, and so do items that sets you carry need; Shift-click to bank those too."])
	row.equip = Button(row, L["Put on"], BANK_BUTTON, function()
		Engine:EquipSet(row.set and row.set.id)
	end)
	row.equip:SetPoint("RIGHT", row.deposit, "LEFT", -4, 0)
	Tooltip(row.equip, L["Put on"], L["Puts the set on; then the set you took off can go into the bank."])

	row.name = Text(row, 12)
	row.name:SetPoint("TOPLEFT", ROW + 2, -5)
	row.name:SetWordWrap(false)
	row.sub = Text(row, 11, "GameFontHighlightSmall")
	row.sub:SetPoint("BOTTOMLEFT", ROW + 2, 5)
	row.sub:SetWordWrap(false)
	if flat then
		row.name:SetTextColor(1, 1, 1, 0.92)
	end

	row:SetScript("OnClick", Guard(function(self, mouse)
		if not self.set then
			return
		end
		if mouse == "RightButton" then
			OpenMenu(self)
		else
			Engine:EquipSet(self.set.id)
		end
	end))
	row:SetScript("OnDragStart", function(self)
		if self.set and C_EquipmentSet.PickupEquipmentSet then
			C_EquipmentSet.PickupEquipmentSet(self.set.id)
		end
	end)
	row:SetScript("OnEnter", ShowRowTooltip)
	row:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	frame.rows[index] = row
	return row
end

function Panel:Refresh()
	local frame = self.frame
	if not frame or not frame:IsShown() or not ns.char then
		return
	end
	frame.auto:SetChecked(ns.char.enabled)
	local sets = Inventory.Sets()
	local bank = Inventory.bankOpen
	-- At the banker the rows carry three buttons: the window grows by one so the names keep room.
	frame:SetWidth(bank and WIDTH + BANK_BUTTON + 4 or WIDTH)
	local right = bank and -(3 * BANK_BUTTON + 14) or -4
	local r, g, b = Accent()
	for index, set in ipairs(sets) do
		local row = self:Row(index)
		row.set = set
		row.icon:SetTexture(set.icon or QUESTION_ICON)
		row.name:SetText(set.name)
		local status, counts = StatusText(set)
		row.sub:SetText(status)
		row.mark:SetColorTexture(r, g, b, set.equipped and 0.9 or 0)
		row.equip:SetShown(bank)
		row.deposit:SetShown(bank)
		row.take:SetShown(bank)
		row.equip:SetEnabled(not set.equipped)
		row.deposit:SetEnabled(counts.bag > 0)
		row.take:SetEnabled(counts.bank > 0)
		row.name:SetPoint("RIGHT", row, "RIGHT", right, 0)
		row.sub:SetPoint("RIGHT", row, "RIGHT", right, 0)
		row:Show()
	end
	for index = #sets + 1, #frame.rows do
		frame.rows[index].set = nil
		frame.rows[index]:Hide()
	end
	frame.empty:SetShown(#sets == 0)
	if bank then
		frame.hint:SetText(L["At the banker: \"Put on\" swaps sets, \"To bank\" puts a set away, \"Take\" brings it back. Shift-click \"To bank\" for items other sets share."])
	else
		frame.hint:SetText(L["Click a set to put it on, right click for more. At a banker the list can put sets into the bank."])
	end
	local body = #sets > 0 and (#sets * ROW + 10) or 54
	frame:SetHeight(HEADER + body + FOOTER)
end

------------------------------------------------------------------------
-- Showing
------------------------------------------------------------------------

function Panel:Place()
	local frame = self.frame
	frame:ClearAllPoints()
	local sheet = _G.CharacterFrame
	if sheet and sheet:IsShown() then
		-- Clear of the game's side tabs, which hang off the window's right edge.
		local x = 4
		local edge, right = SheetEdge(sheet)
		if edge then
			x = x + (edge - right * sheet:GetEffectiveScale()) / frame:GetEffectiveScale()
		end
		frame:SetPoint("TOPLEFT", sheet, "TOPRIGHT", x, 0)
		self.docked = true
		return
	end
	self.docked = false
	local saved = ns.char and ns.char.panel
	if saved then
		frame:SetPoint(saved.point, UIParent, saved.point, saved.x, saved.y)
	else
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
	end
end

function Panel:Show()
	local frame = self:CreateFrame()
	self:Place()
	frame:Show()
	self:Refresh()
end

function Panel:Toggle()
	if self.frame and self.frame:IsShown() then
		self.frame:Hide()
	else
		self.autoOpened = false
		self:Show()
	end
end

-- The bank opened or closed.
function Panel:OnBank(open)
	if not ns.char then
		return
	end
	if open then
		if ns.char.bankList and not (self.frame and self.frame:IsShown()) then
			self:Show()
			self.autoOpened = true
		end
	elseif self.autoOpened and self.frame then
		self.frame:Hide()
		self.autoOpened = false
	end
	self:Refresh()
end

-- The character window: its tab, and the list follows it while docked.
function Panel:HookSheet()
	local sheet = _G.CharacterFrame
	if self.sheetHooked or not sheet then
		return
	end
	self.sheetHooked = true
	self:CreateTab()
	sheet:HookScript("OnShow", function()
		if Panel.frame and Panel.frame:IsShown() then
			Panel:Place()
		end
	end)
	sheet:HookScript("OnHide", function()
		if Panel.frame and Panel.docked and not Inventory.bankOpen then
			Panel.frame:Hide()
		end
	end)
end

function Panel:Init()
	if _G.CharacterFrame then
		self:HookSheet()
		return
	end
	-- The character window loads later on some clients.
	local waiter = CreateFrame("Frame")
	waiter:RegisterEvent("ADDON_LOADED")
	waiter:SetScript("OnEvent", Guard(function(w)
		if _G.CharacterFrame then
			w:UnregisterAllEvents()
			Panel:HookSheet()
		end
	end))
end

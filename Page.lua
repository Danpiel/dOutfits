-- The rules page: the rules on the left, top to bottom by priority, and the selected one on the
-- right: its set and the set's transmog outfit, its conditions, whether it puts the old items
-- back. Under them the settings of the addon. Options.lua shows the page in the game's options, in a window of its own or inside
-- EllesmereUI. It is built from stock Blizzard templates; for the flat look Skin.lua restyles
-- every widget.

local _, ns = ...
local L = ns.L

local Page = {}
Page.__index = Page
ns.Page = Page

local Conditions = ns.Conditions
local Engine = ns.Engine
local Inventory = ns.Inventory
local Transmog = ns.Transmog
local Skin = ns.Skin
local Guard = ns.Guard

Page.WIDTH, Page.HEIGHT = 660, 562

local TOP = 40 -- the help text above the list and the editor
local LIST_WIDTH, LIST_HEIGHT, ROW_HEIGHT = 200, 332, 40
local EDITOR_X = LIST_WIDTH + 36
local EDITOR_WIDTH = Page.WIDTH - EDITOR_X
local MAX_CONDITIONS = 6
local CONDITIONS_Y = -102 -- the first condition row, under the set and its transmog
local CONDITION_HEIGHT = 30
local TYPE_WIDTH, VALUE_WIDTH = 168, 140
local GREY, YELLOW = "|cFF999999", "|cFFFFCC33"
local QUESTION_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

local function Selected()
	return ns.Options.selected
end

local function Changed()
	Engine:RulesChanged()
	ns.Options:Refresh()
end

-- Sets text without disturbing a box the player is typing in.
local function SetBoxText(editBox, text)
	if not editBox:HasFocus() and editBox:GetText() ~= (text or "") then
		editBox:SetText(text or "")
		if editBox.SetCursorPosition then
			editBox:SetCursorPosition(0)
		end
	end
end

local function AddTooltip(frame, title, text)
	frame:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(title, 1, 1, 1, 1, true)
		if text then
			GameTooltip:AddLine(text, nil, nil, nil, true)
		end
		GameTooltip:Show()
	end)
	frame:HookScript("OnLeave", function()
		GameTooltip:Hide()
	end)
end

local function Confirm(text, onAccept)
	StaticPopupDialogs.DOUTFITS_CONFIRM = StaticPopupDialogs.DOUTFITS_CONFIRM or {
		text = "%s",
		button1 = YES,
		button2 = NO,
		OnAccept = function(_, data)
			if data then
				data()
			end
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}
	StaticPopup_Show("DOUTFITS_CONFIRM", text, nil, onAccept)
end

local function RuleTitle(rule)
	return rule.setName or L["(no set)"]
end

------------------------------------------------------------------------
-- Widgets
------------------------------------------------------------------------

function Page:Text(parent, text, template, size)
	local fontString = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
	if self.flat then
		Skin:FontString(fontString, size or 12)
	end
	fontString:SetJustifyH("LEFT")
	fontString:SetText(text or "")
	return fontString
end

function Page:Small(parent, text)
	return self:Text(parent, text, "GameFontHighlightSmall", 11)
end

function Page:Label(parent, text)
	local label = self:Text(parent, text, "GameFontNormalSmall", 11)
	if self.flat then
		label:SetTextColor(1, 1, 1, 0.6)
	end
	return label
end

function Page:Button(parent, text, width, onClick)
	local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	button:SetSize(width or 110, 22)
	button:SetText(text)
	button:SetScript("OnClick", onClick and Guard(onClick))
	if self.flat then
		Skin:Button(button)
	end
	return button
end

function Page:Check(parent, text, onClick)
	local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	check:SetSize(24, 24)
	check.Text:SetText(text)
	check:SetScript("OnClick", Guard(function(self)
		onClick(self:GetChecked() and true or false)
	end))
	if self.flat then
		Skin:CheckBox(check)
	end
	return check
end

function Page:EditBox(parent, width, onCommit)
	local editBox = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
	editBox:SetSize(width, 20)
	editBox:SetAutoFocus(false)
	editBox:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
	end)
	editBox:SetScript("OnEscapePressed", function(self)
		self.revert = true
		self:ClearFocus()
	end)
	editBox:SetScript("OnEditFocusLost", Guard(function(self)
		if self.revert then
			self.revert = nil
			ns.Options:Refresh()
			return
		end
		onCommit(self:GetText())
	end))
	if self.flat then
		Skin:EditBox(editBox)
	end
	return editBox
end

-- Dropdown with radio entries: entries is { { text =, value =, disabled = }, ... } or a function
-- that returns such a list.
function Page:Dropdown(parent, width, entries, getValue, onSelect)
	local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
	dropdown:SetWidth(width)
	dropdown:SetupMenu(function(_, root)
		for _, entry in ipairs(type(entries) == "function" and entries() or entries) do
			local item = root:CreateRadio(entry.text, function()
				return getValue() == entry.value
			end, Guard(function()
				onSelect(entry.value)
			end), entry.value)
			if entry.disabled and item and item.SetEnabled then
				item:SetEnabled(false)
			end
		end
	end)
	if dropdown.SetDefaultText then
		dropdown:SetDefaultText(L["choose..."])
	end
	if self.flat then
		Skin:Dropdown(dropdown)
	end
	return dropdown
end

function Page:Panel(frame)
	if self.flat then
		Skin:Panel(frame)
		return
	end
	frame:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Buttons\\WHITE8X8",
		edgeSize = 1,
	})
	frame:SetBackdropColor(0, 0, 0, 0.35)
	frame:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
end

function Page:SelectionColor(alpha)
	if self.flat then
		local r, g, b = Skin:AccentColor()
		return r, g, b, alpha
	end
	return 0.2, 0.73, 1, alpha
end

-- A small button with an arrow up or down (moves the selected rule).
function Page:Chevron(parent, up, onClick)
	local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	button:SetText("")
	if self.flat then
		Skin:Chevron(button, up)
	else
		local arrow = button:CreateTexture(nil, "OVERLAY")
		arrow:SetSize(14, 14)
		arrow:SetPoint("CENTER", 0, up and -2 or 1)
		arrow:SetTexture(up and "Interface\\Buttons\\Arrow-Up-Up" or "Interface\\Buttons\\Arrow-Down-Up")
	end
	button:SetSize(24, 22)
	button:SetScript("OnClick", Guard(onClick))
	return button
end

------------------------------------------------------------------------
-- Page
------------------------------------------------------------------------

function Page.New(parent, flat)
	local self = setmetatable({ flat = flat and true or false }, Page)
	local frame = CreateFrame("Frame", nil, parent)
	frame:SetSize(Page.WIDTH, Page.HEIGHT)
	self.frame = frame
	-- Everything but the export and import, which takes its place (ShowShare).
	local main = CreateFrame("Frame", nil, frame)
	main:SetAllPoints(frame)
	self.main = main

	local help = self:Small(main, L["RULES_HELP"])
	help:SetPoint("TOPLEFT", 0, 0)
	help:SetPoint("RIGHT", main, "RIGHT", 0, 0)
	help:SetWordWrap(true)
	if self.flat then
		help:SetTextColor(1, 1, 1, 0.6)
	else
		help:SetTextColor(0.8, 0.8, 0.8)
	end

	self:BuildList(main)
	self:BuildEditor(main)
	self:BuildSettings(main)
	frame:HookScript("OnHide", function()
		self:ShowShare(false)
	end)
	return self
end

------------------------------------------------------------------------
-- Rule list
------------------------------------------------------------------------

function Page:SetupRow(row)
	if row.created then
		return
	end
	row.created = true
	row:SetHeight(ROW_HEIGHT)

	row.selectedTexture = row:CreateTexture(nil, "BACKGROUND")
	row.selectedTexture:SetAllPoints()
	row.selectedTexture:SetColorTexture(self:SelectionColor(0.25))

	row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
	row.highlight:SetAllPoints()
	row.highlight:SetColorTexture(1, 1, 1, 0.08)

	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(ROW_HEIGHT - 8, ROW_HEIGHT - 8)
	row.icon:SetPoint("LEFT", 4, 0)
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	row.dot = row:CreateTexture(nil, "OVERLAY")
	row.dot:SetSize(8, 8)
	row.dot:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 2, -2)

	row.title = self:Text(row, "")
	row.title:SetPoint("TOPLEFT", ROW_HEIGHT + 2, -4)
	row.title:SetPoint("RIGHT", -4, 0)
	row.title:SetWordWrap(false)

	row.sub = self:Small(row, "")
	row.sub:SetPoint("BOTTOMLEFT", ROW_HEIGHT + 2, 5)
	row.sub:SetPoint("RIGHT", -4, 0)
	row.sub:SetWordWrap(false)
end

local STATE_DOT = {
	active = { 0.2, 0.87, 0.2, 1 },
	resting = { 1, 0.8, 0.2, 1 },
	noset = { 1, 0.27, 0.27, 1 },
}

function Page:BuildList(panel)
	local page = self
	local scrollBox = CreateFrame("Frame", nil, panel, "WowScrollBoxList")
	scrollBox:SetSize(LIST_WIDTH, LIST_HEIGHT)
	scrollBox:SetPoint("TOPLEFT", 3, -TOP - 3)
	local scrollBar = CreateFrame("EventFrame", nil, panel, "MinimalScrollBar")
	scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 6, 0)
	scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 6, 0)

	local view = CreateScrollBoxListLinearView()
	view:SetElementExtent(ROW_HEIGHT)
	view:SetElementInitializer("Button", function(row, rule)
		page:SetupRow(row)
		local state = Engine:RuleState(rule)
		row.selectedTexture:SetShown(rule == Selected())
		row.icon:SetTexture(Inventory.SetIcon(Engine:RuleSetID(rule)) or QUESTION_ICON)
		row.icon:SetDesaturated(state == "off" or state == "noset")
		local dot = STATE_DOT[state]
		row.dot:SetShown(dot ~= nil)
		if dot then
			row.dot:SetColorTexture(dot[1], dot[2], dot[3], dot[4])
		end
		row.title:SetText(RuleTitle(rule))
		row.title:SetAlpha(state == "off" and 0.5 or 1)
		row.sub:SetText(GREY .. Engine:Describe(rule) .. "|r")
		row:SetScript("OnClick", Guard(function()
			ns.Options:Select(rule)
		end))
	end)
	ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
	if self.flat then
		Skin:ScrollBar(scrollBar)
	end
	function scrollBox:SetItems(items)
		self:SetDataProvider(CreateDataProvider(items), ScrollBoxConstants.RetainScrollPosition)
	end

	local background = CreateFrame("Frame", nil, panel, "BackdropTemplate")
	background:SetPoint("TOPLEFT", scrollBox, -3, 3)
	background:SetPoint("BOTTOMRIGHT", scrollBox, 3, -3)
	background:SetFrameLevel(math.max(scrollBox:GetFrameLevel() - 1, 0))
	self:Panel(background)
	self.list = scrollBox

	self.emptyText = self:Text(panel, L["No rules yet: press \"New rule\"."], "GameFontDisableSmall", 11)
	self.emptyText:SetPoint("TOP", scrollBox, "TOP", 0, -20)
	self.emptyText:SetWidth(LIST_WIDTH - 16)
	self.emptyText:SetJustifyH("CENTER")

	local add = self:Button(panel, L["New rule"], (LIST_WIDTH + 2) / 2, function()
		ns.Options:NewRuleForSet(nil)
	end)
	add:SetPoint("TOPLEFT", scrollBox, "BOTTOMLEFT", -3, -10)

	self.deleteButton = self:Button(panel, L["Delete"], (LIST_WIDTH + 2) / 2, function()
		local rule = Selected()
		if rule then
			ns.Options:DeleteRule(rule)
		end
	end)
	self.deleteButton:SetPoint("LEFT", add, "RIGHT", 4, 0)

	self.upButton = self:Chevron(panel, true, function()
		ns.Options:MoveRule(Selected(), -1)
	end)
	self.upButton:SetPoint("TOPLEFT", add, "BOTTOMLEFT", 0, -6)
	AddTooltip(self.upButton, L["Higher priority"], L["Rules higher in the list win the slots they share with the rules below."])
	self.downButton = self:Chevron(panel, false, function()
		ns.Options:MoveRule(Selected(), 1)
	end)
	self.downButton:SetPoint("LEFT", self.upButton, "RIGHT", 4, 0)
	AddTooltip(self.downButton, L["Lower priority"])
	local priority = self:Label(panel, L["priority"])
	priority:SetPoint("LEFT", self.downButton, "RIGHT", 8, 0)
end

------------------------------------------------------------------------
-- Rule editor
------------------------------------------------------------------------

function Page:BuildConditionRow(editor, index)
	local row = CreateFrame("Frame", nil, editor)
	row:SetSize(EDITOR_WIDTH, CONDITION_HEIGHT)
	row:SetPoint("TOPLEFT", 0, CONDITIONS_Y - (index - 1) * CONDITION_HEIGHT)
	row.index = index

	local function Condition()
		local rule = Selected()
		return rule and rule.conditions[index]
	end

	row.type = self:Dropdown(row, TYPE_WIDTH, function()
		local condition = Condition()
		return Conditions:MenuEntries(condition and condition.type)
	end, function()
		local condition = Condition()
		return condition and condition.type
	end, function(key)
		local condition = Condition()
		if condition and condition.type ~= key then
			condition.type = key
			condition.value = Conditions:DefaultValue(Conditions:Get(key))
			Changed()
		end
	end)
	row.type:SetPoint("LEFT", 0, 0)

	row.list = self:Dropdown(row, VALUE_WIDTH, function()
		local condition = Condition()
		local kind = condition and Conditions:Get(condition.type)
		if kind and kind.values then
			local ok, values = pcall(kind.values)
			if ok and values then
				return values
			end
		end
		return {}
	end, function()
		local condition = Condition()
		return condition and condition.value
	end, function(value)
		local condition = Condition()
		if condition then
			condition.value = value
			Changed()
		end
	end)
	row.list:SetPoint("LEFT", row.type, "RIGHT", 6, 0)

	row.box = self:EditBox(row, VALUE_WIDTH - 32, function(text)
		local condition = Condition()
		if condition and condition.value ~= ns.Trim(text) then
			condition.value = ns.Trim(text)
			Changed()
		end
	end)
	row.box:SetPoint("LEFT", row.type, "RIGHT", 10, 0)
	row.box:HookScript("OnEnter", function(self)
		local condition = Condition()
		local kind = condition and Conditions:Get(condition.type)
		if kind and kind.hint then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(kind.title, 1, 1, 1)
			GameTooltip:AddLine(kind.hint, nil, nil, nil, true)
			GameTooltip:Show()
		end
	end)
	row.box:HookScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	row.here = self:Button(row, "+", 26, function()
		local condition = Condition()
		local kind = condition and Conditions:Get(condition.type)
		if kind and kind.current then
			local here = kind.current()
			if here and here ~= "" then
				local text = ns.Trim(condition.value)
				condition.value = text == "" and here or (text .. ", " .. here)
				Changed()
			end
		end
	end)
	row.here:SetPoint("LEFT", row.box, "RIGHT", 4, 0)
	AddTooltip(row.here, L["Add the zone you are in"])

	row.negate = self:Check(row, L["not"], function(checked)
		local condition = Condition()
		if condition then
			condition.negate = checked
			Changed()
		end
	end)
	row.negate:SetPoint("LEFT", row.type, "RIGHT", VALUE_WIDTH + 12, 0)
	AddTooltip(row.negate, L["Negate"], L["The rule needs this condition NOT to hold."])

	row.remove = self:Button(row, "x", 22, function()
		local rule = Selected()
		if rule and rule.conditions[index] then
			table.remove(rule.conditions, index)
			Changed()
		end
	end)
	row.remove:SetPoint("RIGHT", row, "RIGHT", -4, 0)
	AddTooltip(row.remove, L["Remove this condition"])

	row.note = self:Small(row, "(?)")
	row.note:SetPoint("LEFT", row.type, "RIGHT", 10, 0)
	row.note:SetTextColor(0.6, 0.6, 0.6)

	function row:Refresh(condition)
		local kind = Conditions:Get(condition.type)
		local valueKind = kind and kind.value
		self.type:GenerateMenu()
		self.list:SetShown(valueKind == "list")
		self.box:SetShown(valueKind == "text")
		self.here:SetShown(valueKind == "text" and kind.current ~= nil)
		local tipShown = kind ~= nil and kind.tip ~= nil and not valueKind
		self.note:SetShown(tipShown)
		self.tip:SetShown(tipShown)
		if valueKind == "list" then
			self.list:GenerateMenu()
		elseif valueKind == "text" then
			SetBoxText(self.box, condition.value or "")
			self.box:SetWidth(kind.current and VALUE_WIDTH - 32 or VALUE_WIDTH - 4)
		end
		self.negate:SetChecked(condition.negate)
	end

	-- The tip of a condition without a value: on the question mark.
	local tip = CreateFrame("Frame", nil, row)
	row.tip = tip
	tip:SetPoint("TOPLEFT", row.note, "TOPLEFT", -4, 4)
	tip:SetPoint("BOTTOMRIGHT", row.note, "BOTTOMRIGHT", 4, -4)
	tip:EnableMouse(true)
	tip:SetScript("OnEnter", function(self)
		local condition = Condition()
		local kind = condition and Conditions:Get(condition.type)
		if kind and kind.tip then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(kind.title, 1, 1, 1)
			GameTooltip:AddLine(kind.tip, nil, nil, nil, true)
			GameTooltip:Show()
		end
	end)
	tip:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	return row
end

function Page:BuildEditor(panel)
	local editor = CreateFrame("Frame", nil, panel)
	editor:SetPoint("TOPLEFT", EDITOR_X, -TOP)
	editor:SetSize(EDITOR_WIDTH, LIST_HEIGHT + 60)
	self.editor = editor

	local setLabel = self:Label(editor, L["Set"])
	setLabel:SetPoint("TOPLEFT", 0, -6)
	self.setDropdown = self:Dropdown(editor, 220, function()
		local entries = {}
		for _, set in ipairs(Inventory.Sets()) do
			entries[#entries + 1] = { text = set.name, value = set.id }
		end
		if #entries == 0 then
			entries[1] = { text = L["no equipment sets"], value = -1, disabled = true }
		end
		return entries
	end, function()
		local rule = Selected()
		return rule and Engine:RuleSetID(rule)
	end, function(setID)
		local rule = Selected()
		if rule then
			rule.setID, rule.setName = setID, Inventory.SetName(setID)
			Changed()
		end
	end)
	self.setDropdown:SetPoint("LEFT", setLabel, "LEFT", 64, 0)

	self.enabledCheck = self:Check(editor, L["On"], function(checked)
		local rule = Selected()
		if rule then
			rule.enabled = checked
			Changed()
		end
	end)
	self.enabledCheck:SetPoint("LEFT", self.setDropdown, "RIGHT", 12, 0)
	AddTooltip(self.enabledCheck, L["Rule on"], L["A rule turned off does nothing, but stays in the list."])

	-- The transmog outfit belongs to the set: every rule with the set shows the same choice.
	local outfitLabel = self:Label(editor, L["Transmog"])
	outfitLabel:SetPoint("TOPLEFT", 0, -38)
	local function RuleSet()
		local rule = Selected()
		return rule and Engine:RuleSetID(rule)
	end
	self.outfitDropdown = self:Dropdown(editor, 220, function()
		return Transmog:MenuEntries()
	end, function()
		local setID = RuleSet()
		return setID and Transmog:Choice(setID)
	end, function(outfitID)
		local setID = RuleSet()
		if setID then
			Transmog:SetForSet(setID, outfitID)
			Changed()
		end
	end)
	self.outfitDropdown:SetPoint("LEFT", outfitLabel, "LEFT", 64, 0)
	AddTooltip(self.outfitDropdown, L["The set's transmog"], L["TRANSMOG_HELP"])
	self.outfitNote = self:Small(editor, "")
	self.outfitNote:SetPoint("LEFT", self.outfitDropdown, "RIGHT", 10, 0)
	self.outfitNote:SetPoint("RIGHT", editor, "RIGHT", 0, 0)
	self.outfitNote:SetWordWrap(false)

	local conditionsLabel = self:Label(editor, L["Conditions (all of them must hold):"])
	conditionsLabel:SetPoint("TOPLEFT", 0, CONDITIONS_Y + 26)

	self.conditionRows = {}
	for index = 1, MAX_CONDITIONS do
		self.conditionRows[index] = self:BuildConditionRow(editor, index)
	end

	self.addCondition = self:Button(editor, L["Add a condition"], 170, function()
		local rule = Selected()
		if rule and #rule.conditions < MAX_CONDITIONS then
			rule.conditions[#rule.conditions + 1] = { type = "mounted", negate = false }
			Changed()
		end
	end)

	self.restoreCheck = self:Check(editor, L["Put the old items back when the conditions stop holding"], function(checked)
		local rule = Selected()
		if rule then
			rule.restore = checked
			Changed()
		end
	end)
	AddTooltip(self.restoreCheck, L["Put the old items back"],
		L["Slots you changed by hand in the meantime are left alone. Turned off, the set stays on until another rule or you change it."])

	self.stateText = self:Small(editor, "")
	self.stateText:SetWidth(EDITOR_WIDTH)
	self.stateText:SetWordWrap(true)
end

------------------------------------------------------------------------
-- Settings of the addon
------------------------------------------------------------------------

function Page:BuildSettings(panel)
	local y = -TOP - LIST_HEIGHT - 76
	local line = panel:CreateTexture(nil, "BORDER")
	line:SetPoint("TOPLEFT", 0, y + 8)
	line:SetPoint("TOPRIGHT", 0, y + 8)
	line:SetHeight(1)
	line:SetColorTexture(1, 1, 1, self.flat and 0.06 or 0.15)

	self.autoCheck = self:Check(panel, L["Automatic changes"], function(checked)
		Engine:SetEnabled(checked)
	end)
	self.autoCheck:SetPoint("TOPLEFT", 0, y)
	AddTooltip(self.autoCheck, L["Automatic changes"], L["Rules put sets on and take them off by themselves. Also /dof on and /dof off."])

	self.announceCheck = self:Check(panel, L["Say it in the chat"], function(checked)
		ns.char.announce = checked
	end)
	self.announceCheck:SetPoint("TOPLEFT", 220, y)
	AddTooltip(self.announceCheck, L["Say it in the chat"], L["A line in the chat for every change the rules make, and for items that could not be changed."])

	self.bankCheck = self:Check(panel, L["The list at the banker"], function(checked)
		ns.char.bankList = checked
	end)
	self.bankCheck:SetPoint("TOPLEFT", 440, y)
	AddTooltip(self.bankCheck, L["The list at the banker"], L["The list of sets opens by itself when you talk to a banker, to put sets away or take them."])

	local styleLabel = self:Label(panel, L["Look"])
	styleLabel:SetPoint("TOPLEFT", 4, y - 36)
	self.styleDropdown = self:Dropdown(panel, 170, function()
		return ns.Options:StyleEntries()
	end, function()
		return ns.Options:Style()
	end, function(style)
		ns.Options:SetStyle(style)
	end)
	self.styleDropdown:SetPoint("LEFT", styleLabel, "LEFT", 50, 0)

	self.listButton = self:Button(panel, L["List of sets"], 150, function()
		ns.Panel:Toggle()
	end)
	self.listButton:SetPoint("LEFT", self.styleDropdown, "RIGHT", 16, 0)

	self.shareButton = self:Button(panel, L["Export / import"], 170, function()
		self:ShowShare(true)
	end)
	self.shareButton:SetPoint("TOPLEFT", self.styleDropdown, "BOTTOMLEFT", 0, -8)

	self.transmogCheck = self:Check(panel, L["Transmog with sets"], function(checked)
		ns.char.transmog = checked
		if not checked then
			ns.char.outfit = nil
			Transmog:Cancel()
		end
		Changed()
	end)
	self.transmogCheck:SetPoint("LEFT", styleLabel, "LEFT", 436, 0)
	AddTooltip(self.transmogCheck, L["Transmog with sets"],
		L["A set puts on the transmog outfit chosen for it in a rule (Transmog), whether a rule, the list or the game's equipment manager puts it on. Outfits are made at the transmogrifier."])
end

------------------------------------------------------------------------
-- Export and import (Share.lua), in the place of the rules
------------------------------------------------------------------------

function Page:BuildShare()
	local panel = CreateFrame("Frame", nil, self.frame)
	panel:SetAllPoints(self.frame)
	panel:Hide()
	self.share = panel

	local help = self:Small(panel, L["SHARE_HELP"])
	help:SetPoint("TOPLEFT", 0, 0)
	help:SetPoint("RIGHT", panel, "RIGHT", 0, 0)
	help:SetWordWrap(true)
	help:SetTextColor(1, 1, 1, 0.6)

	local holder = CreateFrame("Frame", nil, panel, "BackdropTemplate")
	holder:SetPoint("TOPLEFT", 0, -TOP - 10)
	holder:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
	holder:SetHeight(LIST_HEIGHT)
	self:Panel(holder)
	local box = CreateFrame("Frame", nil, holder, "ScrollingEditBoxTemplate")
	box:SetPoint("TOPLEFT", 6, -6)
	box:SetPoint("BOTTOMRIGHT", -6, 6)
	local scrollBar = CreateFrame("EventFrame", nil, panel, "MinimalScrollBar")
	scrollBar:SetPoint("TOPLEFT", holder, "TOPRIGHT", 4, 0)
	scrollBar:SetPoint("BOTTOMLEFT", holder, "BOTTOMRIGHT", 4, 0)
	ScrollUtil.RegisterScrollBoxWithScrollBar(box:GetScrollBox(), scrollBar)
	if self.flat then
		Skin:ScrollBar(scrollBar)
	end
	self.shareBox = box

	self.shareStatus = self:Text(panel, "")
	self.shareStatus:SetPoint("TOPLEFT", holder, "BOTTOMLEFT", 0, -8)
	self.shareStatus:SetPoint("RIGHT", panel, "RIGHT", 0, 0)
	self.shareStatus:SetWordWrap(true)

	local add = self:Button(panel, L["Add to the rules"], 190, function()
		self:Import(false)
	end)
	add:SetPoint("TOPLEFT", holder, "BOTTOMLEFT", 0, -52)
	self.shareAdd = add
	local replace = self:Button(panel, L["Replace the rules"], 190, function()
		self:Import(true)
	end)
	replace:SetPoint("LEFT", add, "RIGHT", 6, 0)
	self.shareReplace = replace
	local own = self:Button(panel, L["My rules as text"], 190, function()
		self:ShowExport()
	end)
	own:SetPoint("LEFT", replace, "RIGHT", 6, 0)
	self.shareBack = self:Button(panel, L["Back to the rules"], 190, function()
		self:ShowShare(false)
	end)
	self.shareBack:SetPoint("TOPLEFT", add, "BOTTOMLEFT", 0, -14)
end

function Page:ShowShare(on)
	if on and not self.share then
		self:BuildShare()
	end
	if self.share then
		self.share:SetShown(on)
	end
	self.main:SetShown(not on)
	if on then
		self:ShowExport()
	else
		self:Refresh()
	end
end

-- The player's rules in the box, ready for Ctrl+C; without rules an empty box to paste into.
function Page:ShowExport()
	local any = #Engine:Rules() > 0
	self.shareBox:SetText(any and ns.Share.Export() or "")
	local editBox = self.shareBox:GetEditBox()
	editBox:SetFocus()
	editBox:HighlightText()
	self.shareStatus:SetText(any and GREY .. L["Copy the text with Ctrl+C."] .. "|r" or "")
end

function Page:Import(replace)
	local rules, problem = ns.Share.Parse(self.shareBox:GetInputText())
	if not rules then
		self.shareStatus:SetText(YELLOW .. problem .. "|r")
		return
	end
	local function Take()
		local count, missing = ns.Share.Take(rules, replace)
		local text = string.format(L["Rules taken over: %d."], count)
		if #missing > 0 then
			text = text .. " " .. YELLOW
				.. string.format(L["Sets you do not have: %s. Make sets with these names, or choose others in the rules."], table.concat(missing, ", ")) .. "|r"
		end
		self.shareStatus:SetText(text)
	end
	local own = #Engine:Rules()
	if replace and own > 0 then
		Confirm(string.format(L["Replace your rules (%d) with the ones from the text (%d)?"], own, #rules), Take)
	else
		Take()
	end
end

------------------------------------------------------------------------
-- Refresh
------------------------------------------------------------------------

function Page:Refresh()
	if not self.frame:IsVisible() or not ns.char then
		return
	end
	local rules = Engine:Rules()
	local selected = Selected()
	self.list:SetItems(rules)
	self.emptyText:SetShown(#rules == 0)
	self.deleteButton:SetEnabled(selected ~= nil)
	local index
	for i, rule in ipairs(rules) do
		if rule == selected then
			index = i
		end
	end
	self.upButton:SetEnabled(index ~= nil and index > 1)
	self.downButton:SetEnabled(index ~= nil and index < #rules)

	self.autoCheck:SetChecked(ns.char.enabled)
	self.announceCheck:SetChecked(ns.char.announce)
	self.bankCheck:SetChecked(ns.char.bankList)
	self.transmogCheck:SetChecked(ns.char.transmog)
	self.transmogCheck:SetEnabled(Transmog:IsAvailable())
	self.styleDropdown:GenerateMenu()

	self.editor:SetShown(selected ~= nil)
	if selected then
		self:RefreshEditor(selected)
	end
end

function Page:RefreshEditor(rule)
	self.setDropdown:GenerateMenu()
	self.enabledCheck:SetChecked(rule.enabled)
	local hasSet = Engine:RuleSetID(rule) ~= nil
	self.outfitDropdown:SetEnabled(hasSet)
	self.outfitDropdown:GenerateMenu()
	local note = ""
	if hasSet and not ns.char.transmog and Transmog:Choice(Engine:RuleSetID(rule)) ~= Transmog.KEEP then
		note = L["off in the settings below"]
	end
	self.outfitNote:SetText(GREY .. note .. "|r")
	local count = #rule.conditions
	for index, row in ipairs(self.conditionRows) do
		local condition = rule.conditions[index]
		row:SetShown(condition ~= nil)
		if condition then
			row:Refresh(condition)
		end
	end
	local bottom = CONDITIONS_Y - count * CONDITION_HEIGHT - 6
	self.addCondition:ClearAllPoints()
	self.addCondition:SetPoint("TOPLEFT", 0, bottom)
	self.addCondition:SetEnabled(count < MAX_CONDITIONS)
	self.restoreCheck:ClearAllPoints()
	self.restoreCheck:SetPoint("TOPLEFT", -2, bottom - 32)
	self.restoreCheck:SetChecked(rule.restore)
	self.stateText:ClearAllPoints()
	self.stateText:SetPoint("TOPLEFT", 2, bottom - 64)

	local state = Engine:RuleState(rule)
	local text = L["Now:"] .. " " .. Engine.STATE_TEXT[state]
	if count == 0 then
		text = YELLOW .. L["Add a condition: a rule without conditions never holds."] .. "|r"
	elseif state == "noset" and not rule.setName then
		text = YELLOW .. L["Choose the set this rule puts on."] .. "|r"
	end
	self.stateText:SetText(text)
end

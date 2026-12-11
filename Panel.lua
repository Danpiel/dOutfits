-- The list of sets: a button on the character sheet opens it beside the sheet, and it opens by
-- itself at the banker. Click a set to put it on, drag it to an action bar, right click for more;
-- at the banker every set has "To bank" and "Take". The list follows the look of the settings:
-- flat (EllesmereUI's colors and font when it is installed) or the game's own.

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
-- The button on the character sheet
------------------------------------------------------------------------

function Panel:CreateSheetButton()
	if self.sheetButton or not _G.PaperDollFrame then
		return
	end
	local parent = _G.PaperDollFrame
	local anchor = _G.CharacterModelScene or parent
	local button = CreateFrame("Button", "dOutfitsSheetButton", parent)
	button:SetSize(28, 28)
	button:SetFrameStrata(parent:GetFrameStrata())
	button:SetFrameLevel((anchor:GetFrameLevel() or 1) + 80)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetMovable(true)

	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	icon:SetTexture(ns.ICON)
	button.icon = icon
	local highlight = button:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.15)

	local function Place()
		local offset = ns.char and ns.char.button
		button:ClearAllPoints()
		button:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", offset and offset.x or -8, offset and offset.y or -8)
	end
	Place()

	button:SetScript("OnClick", Guard(function(_, mouse)
		if mouse == "RightButton" then
			ns.Options:Open()
		else
			Panel:Toggle()
		end
	end))
	-- Shift-drag moves it; the place is kept per character.
	button:SetScript("OnDragStart", function(self)
		if IsShiftKeyDown() then
			self:StartMoving()
			self.moving = true
		end
	end)
	button:SetScript("OnDragStop", Guard(function(self)
		if not self.moving then
			return
		end
		self.moving = nil
		self:StopMovingOrSizing()
		if self.SetUserPlaced then
			self:SetUserPlaced(false)
		end
		local x = (self:GetRight() or 0) - (anchor:GetRight() or 0)
		local y = (self:GetTop() or 0) - (anchor:GetTop() or 0)
		ns.char.button = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
		Place()
	end))
	Tooltip(button, "dOutfits", L["Click: the list of sets"], L["Right click: rules"], GREY .. L["Shift-drag: move this button"] .. "|r")
	self.sheetButton = button

	if _G.CharacterFrame then
		_G.CharacterFrame:HookScript("OnHide", function()
			if Panel.frame and Panel.docked and not Inventory.bankOpen then
				Panel.frame:Hide()
			end
		end)
	end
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
	local r, g, b = Accent()
	for index, set in ipairs(sets) do
		local row = self:Row(index)
		row.set = set
		row.icon:SetTexture(set.icon or QUESTION_ICON)
		row.name:SetText(set.name)
		local status, counts = StatusText(set)
		row.sub:SetText(status)
		row.mark:SetColorTexture(r, g, b, set.equipped and 0.9 or 0)
		row.deposit:SetShown(bank)
		row.take:SetShown(bank)
		row.deposit:SetEnabled(counts.bag > 0)
		row.take:SetEnabled(counts.bank > 0)
		local right = bank and -(2 * BANK_BUTTON + 10) or -4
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
		frame.hint:SetText(L["At the banker: \"To bank\" puts a set away, \"Take\" brings it back. Shift-click \"To bank\" for items other sets share."])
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
		frame:SetPoint("TOPLEFT", sheet, "TOPRIGHT", 4, 0)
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

function Panel:Init()
	if _G.PaperDollFrame then
		self:CreateSheetButton()
	else
		-- The character sheet loads later on some clients.
		local waiter = CreateFrame("Frame")
		waiter:RegisterEvent("ADDON_LOADED")
		waiter:SetScript("OnEvent", Guard(function(w)
			if _G.PaperDollFrame then
				w:UnregisterAllEvents()
				Panel:CreateSheetButton()
			end
		end))
	end
	if _G.CharacterFrame then
		_G.CharacterFrame:HookScript("OnShow", function()
			if Panel.frame and Panel.frame:IsShown() then
				Panel:Place()
			end
		end)
	end
end

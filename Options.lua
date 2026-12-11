-- The rules window. There is one page (Page.lua) and three places to show it, one per look:
--   ellesmere   a section of EllesmereUI's settings panel (Ellesmere.lua), flat look
--   flat        a window of the addon's own, the same flat look
--   blizzard    a page of the game's Options > AddOns, the game's own widgets
-- Until the player chooses, it is EllesmereUI's panel when EllesmereUI is installed and the flat
-- window otherwise. The flat page is one frame that moves between the window and EllesmereUI's
-- panel; the page in the game's options is another one, built with the stock look. The look also
-- dresses the list of sets on the character sheet (Panel.lua).

local _, ns = ...
local L = ns.L

local Options = {}
ns.Options = Options

local Page = ns.Page
local Skin = ns.Skin
local Guard = ns.Guard

Options.STYLES = { "ellesmere", "flat", "blizzard" }
Options.STYLE_TITLES = { ellesmere = "EllesmereUI", flat = L["Flat"], blizzard = "Blizzard" }

local HEADER_HEIGHT, PAD = 40, 16
local GREY = "|cFF999999"

local function VersionText()
	return "v" .. ns.version .. "  " .. (ns.isForever and "World of Warcraft: Forever" or "Retail")
end

------------------------------------------------------------------------
-- Startup
------------------------------------------------------------------------

function Options:Init()
	self.pages = {}

	-- The game's Options > AddOns. In the Blizzard look the page itself is there, in the other
	-- looks a button that opens the rules where they are.
	local panel = CreateFrame("Frame")
	panel:Hide()
	panel:SetScript("OnShow", Guard(function()
		Options:ShowCanvas()
	end))
	self.panel = panel
	if Settings and Settings.RegisterCanvasLayoutCategory then
		self.category = Settings.RegisterCanvasLayoutCategory(panel, "dOutfits")
		Settings.RegisterAddOnCategory(self.category)
	elseif InterfaceOptions_AddCategory then
		panel.name = "dOutfits"
		InterfaceOptions_AddCategory(panel)
	end
end

------------------------------------------------------------------------
-- Look
------------------------------------------------------------------------

-- The look in use: the player's choice, or EllesmereUI's panel with EllesmereUI installed and the
-- flat window without it. A choice of EllesmereUI falls back the same way once it is gone.
function Options:Style()
	local style = ns.db and ns.db.style
	local ellesmere = ns.Ellesmere:IsAvailable()
	if style == "ellesmere" and not ellesmere then
		style = nil
	end
	return style or (ellesmere and "ellesmere" or "flat")
end

-- The entries of the look menu. EllesmereUI is listed without EllesmereUI too, greyed out.
function Options:StyleEntries()
	local entries = {}
	for _, style in ipairs(self.STYLES) do
		local text, disabled = self.STYLE_TITLES[style], false
		if style == "ellesmere" and not ns.Ellesmere:IsAvailable() then
			text, disabled = text .. " " .. GREY .. L["(not installed)"] .. "|r", true
		end
		entries[#entries + 1] = { text = text, value = style, disabled = disabled }
	end
	return entries
end

-- Stores the look and shows the rules in it. They move on the next frame: the choice comes from a
-- menu of the page, which must not be moved or hidden in the middle of its own click.
function Options:SetStyle(style)
	if not self.STYLE_TITLES[style] then
		return
	end
	if style == "ellesmere" and not ns.Ellesmere:IsAvailable() then
		ns:Print(L["EllesmereUI is not installed."])
		return
	end
	local old = self:Style()
	ns.db.style = style
	if style ~= old then
		C_Timer.After(0, Guard(function()
			Options:ApplyStyle()
		end))
	end
end

function Options:ApplyStyle()
	local style = self:Style()
	for _, page in pairs(self.pages) do
		local menu = page.styleDropdown
		if menu.CloseMenu then
			pcall(menu.CloseMenu, menu)
		end
	end
	ns.Panel:Rebuild()
	if self.window then
		self.window:Hide()
	end
	if style ~= "ellesmere" then
		ns.Ellesmere:Close()
	end
	if self.panel:IsVisible() then
		if style == "blizzard" then
			self:ShowCanvas()
			return
		end
		self:HideGameOptions()
	end
	self:Open()
end

------------------------------------------------------------------------
-- Opening
------------------------------------------------------------------------

-- Opens the rules in their look. EllesmereUI's panel does not open in combat: then the window.
function Options:Open()
	if not ns.char then
		return
	end
	local style = self:Style()
	if style == "ellesmere" and ns.Ellesmere:Open() then
		return
	end
	if style == "blizzard" and self:OpenGameOptions() then
		return
	end
	self:ShowWindow()
end

function Options:IsShown()
	for _, page in pairs(self.pages or {}) do
		if page.frame:IsVisible() then
			return true
		end
	end
	return false
end

function Options:OpenGameOptions()
	if InCombatLockdown() then
		return false
	end
	if Settings and Settings.OpenToCategory and self.category then
		Settings.OpenToCategory(self.category:GetID())
		return true
	elseif InterfaceOptionsFrame_OpenToCategory then
		InterfaceOptionsFrame_OpenToCategory(self.panel)
		InterfaceOptionsFrame_OpenToCategory(self.panel)
		return true
	end
	return false
end

function Options:HideGameOptions()
	local frame = SettingsPanel or InterfaceOptionsFrame
	if frame and frame:IsShown() then
		if HideUIPanel then
			HideUIPanel(frame)
		else
			frame:Hide()
		end
	end
end

-- The page in the game's options, called whenever it is shown there.
function Options:ShowCanvas()
	local panel = self.panel
	if not self.launcher then
		local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		title:SetPoint("TOPLEFT", 16, -16)
		title:SetText("dOutfits")
		local version = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		version:SetPoint("LEFT", title, "RIGHT", 10, -1)
		version:SetText(GREY .. VersionText() .. "|r")

		local launcher = CreateFrame("Frame", nil, panel)
		launcher:SetPoint("TOPLEFT", 16, -52)
		launcher:SetSize(Page.WIDTH, 90)
		local text = launcher:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("TOPLEFT")
		text:SetWidth(Page.WIDTH)
		text:SetJustifyH("LEFT")
		self.launcherText = text

		local open = CreateFrame("Button", nil, launcher, "UIPanelButtonTemplate")
		open:SetSize(190, 24)
		open:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -12)
		open:SetText(L["Open the rules"])
		open:SetScript("OnClick", Guard(function()
			Options:HideGameOptions()
			Options:Open()
		end))

		local here = CreateFrame("Button", nil, launcher, "UIPanelButtonTemplate")
		here:SetSize(190, 24)
		here:SetPoint("LEFT", open, "RIGHT", 8, 0)
		here:SetText(L["Show them here"])
		here:SetScript("OnClick", Guard(function()
			Options:SetStyle("blizzard")
		end))
		self.launcher = launcher
	end

	local style = self:Style()
	local stock = self.pages.stock
	if style == "blizzard" and ns.char then
		if not stock then
			stock = Page.New(panel, false)
			stock.frame:SetPoint("TOPLEFT", 16, -46)
			self.pages.stock = stock
		end
		self.launcher:Hide()
		stock.frame:Show()
		self:Refresh()
		return
	end
	if stock then
		stock.frame:Hide()
	end
	self.launcherText:SetText(string.format(L["The rules have the %s look and open in a place of their own: /dof rules."],
		self.STYLE_TITLES[style]))
	self.launcher:Show()
end

-- Puts the flat page into the window or into EllesmereUI's tab.
function Options:Attach(parent, x, y)
	local page = self.pages.flat
	if not page then
		page = Page.New(parent, true)
		self.pages.flat = page
	elseif page.frame:GetParent() ~= parent then
		page.frame:SetParent(parent)
	end
	page.frame:ClearAllPoints()
	page.frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
	page.frame:Show()
	return page
end

function Options:CreateWindow()
	if self.window then
		return self.window
	end
	local frame = CreateFrame("Frame", "dOutfitsRulesFrame", UIParent, "BackdropTemplate")
	frame:SetSize(Page.WIDTH + 2 * PAD, HEADER_HEIGHT + 12 + Page.HEIGHT + PAD)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("HIGH")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:Hide()
	Skin:Window(frame, HEADER_HEIGHT)
	if UISpecialFrames then
		tinsert(UISpecialFrames, frame:GetName()) -- Escape closes it
	end

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	Skin:FontString(title, 16)
	title:SetPoint("TOPLEFT", 14, -12)
	title:SetText("dOutfits")
	title:SetTextColor(1, 1, 1, 0.95)
	local subtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	Skin:FontString(subtitle, 11)
	subtitle:SetPoint("LEFT", title, "RIGHT", 10, -1)
	subtitle:SetText(L["Rules"] .. "  " .. GREY .. VersionText() .. "|r")
	subtitle:SetTextColor(1, 1, 1, 0.6)

	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetSize(28, 28)
	close:SetPoint("TOPRIGHT", -6, -6)
	close:SetScript("OnClick", function()
		frame:Hide()
	end)
	Skin:CloseButton(close)

	self.window = frame
	return frame
end

-- The rules in the addon's own window.
function Options:ShowWindow()
	local window = self:CreateWindow()
	self:Attach(window, PAD, -HEADER_HEIGHT - 12)
	window:Show()
	self:Refresh()
end

-- The rules in a tab of EllesmereUI's panel; host is the frame Ellesmere.lua made there.
function Options:ShowEmbedded(host)
	if self.window then
		self.window:Hide()
	end
	self:Attach(host, 0, 0)
	self:Refresh()
end

------------------------------------------------------------------------
-- Content
------------------------------------------------------------------------

function Options:Select(rule)
	self.selected = rule
	self:Refresh()
end

-- A new rule, for a set or for the first set in the list, with a condition to start from.
function Options:NewRuleForSet(setID)
	if not ns.char then
		return
	end
	local rule = ns.NewRule(ns.char)
	if not setID then
		local sets = ns.Inventory.Sets()
		setID = sets[1] and sets[1].id
	end
	if setID then
		rule.setID, rule.setName = setID, ns.Inventory.SetName(setID)
	end
	rule.conditions[1] = { type = "mounted", negate = false }
	table.insert(ns.char.rules, rule)
	self.selected = rule
	ns.Engine:RulesChanged()
	if not self:IsShown() then
		self:Open()
	end
	self:Refresh()
end

function Options:DeleteRule(rule)
	local rules = ns.char.rules
	for index, r in ipairs(rules) do
		if r == rule then
			table.remove(rules, index)
			self.selected = rules[index] or rules[index - 1]
			break
		end
	end
	ns.Engine.suspended[rule.id] = nil
	ns.Engine:RulesChanged()
	self:Refresh()
end

function Options:MoveRule(rule, delta)
	local rules = ns.char and ns.char.rules
	if not rule or not rules then
		return
	end
	for index, r in ipairs(rules) do
		if r == rule then
			local target = index + delta
			if target >= 1 and target <= #rules then
				rules[index], rules[target] = rules[target], rules[index]
				ns.Engine:RulesChanged()
				self:Refresh()
			end
			return
		end
	end
end

-- Redraws the page that is on screen. Called after every change to the rules.
function Options:Refresh()
	if not self:IsShown() or not ns.char then
		return
	end
	local rules = ns.char.rules
	local found = false
	for _, rule in ipairs(rules) do
		if rule == self.selected then
			found = true
		end
	end
	if not found then
		self.selected = rules[1]
	end
	for _, page in pairs(self.pages) do
		page:Refresh()
	end
end

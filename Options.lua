-- One flat page shared between the standalone window and EllesmereUI.
local _, ns = ...
local L = ns.L

local Options = {}
ns.Options = Options

local Page = ns.Page
local Skin = ns.Skin
local Guard = ns.Guard

Options.STYLES = { "ellesmere", "flat" }
Options.STYLE_TITLES = { ellesmere = "EllesmereUI", flat = L["Shared window"] }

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
	-- (the flat look, the settings window Danpiel's addons share, unless EllesmereUI's was chosen)
	return style or "flat"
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
	elseif ns.DanpielUI then
		ns.DanpielUI:Detach("dOutfits")
	end
	self:Open()
end

------------------------------------------------------------------------
-- Opening
------------------------------------------------------------------------

-- Opens the rules in their look: EllesmereUI's panel where that look was chosen, else the settings
-- window all of Danpiel's addons share (/daddons), at this page. Neither opens in combat: then the
-- addon's own window.
function Options:Open()
	if not ns.char then
		return
	end
	if self:Style() == "ellesmere" and ns.Ellesmere:Open() then
		return
	end
	local ui = ns.DanpielUI
	if ui and not InCombatLockdown() then
		ui:Menu("dOutfits")
		if ui.frame and ui.frame:IsShown() and ui.active == "dOutfits" then
			return
		end
	end
	self:ShowWindow()
end

-- The rules' page at its export and import.
function Options:OpenShare()
	if not self:IsShown() then
		self:Open()
	end
	for _, page in pairs(self.pages) do
		if page.frame:IsVisible() then
			page:ShowShare(true)
		end
	end
end

function Options:IsShown()
	for _, page in pairs(self.pages or {}) do
		if page.frame:IsVisible() then
			return true
		end
	end
	return false
end

function Options:Attach(parent, x, y)
	local page = self.pages.flat
	if not page then
		page = Page.New(parent, true)
		self.pages.flat = page
	elseif page.frame:GetParent() ~= parent then
		local ui = ns.DanpielUI
		if ui.frame and parent ~= ui.frame.hosts["dOutfits"] then ui:Detach("dOutfits") end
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

if ns.DanpielUI then
	ns.DanpielUI:Register("dOutfits", ns.DanpielUI.Text("Gear sets", "Экипировка", "Ausrüstungssets", "Ensembles"), function(host)
		Options:ShowEmbedded(host)
	end, { width = ns.Page.WIDTH, height = ns.Page.HEIGHT, subtitle = ns.version and "v" .. ns.version })
end

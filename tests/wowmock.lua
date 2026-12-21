-- A World of Warcraft API mock for running dOutfits under plain Lua 5.1: frames, events, timers,
-- and an inventory the way the game keeps it: items worn, in the bags and in the bank tabs, moved
-- with the cursor, locked until the "server" has moved them, equipment sets that find their items
-- wherever they are.
local M = {}

local function noop() end

------------------------------------------------------------------------
-- State
------------------------------------------------------------------------

-- Everything a test can look at or change. M.Reset starts a new world.
function M.Reset(options)
	options = options or {}
	M.now = 1000
	M.latency = 0.25 -- seconds the server takes to move an item
	M.events = {}
	M.unitEvents = {}
	M.timers = {}
	M.tickers = {}
	M.pending = {} -- server work: unlocks and events, { at, fn }
	M.frames = {}
	M.chat = {}
	M.errors = {}
	M.focus = nil
	M.locale = options.locale or "enUS"
	M.toc = options.toc or 16001
	M.state = {
		mounted = false, flying = false, swimming = false, submerged = false, taxi = false,
		resting = false, instance = "none", zone = "Elwynn Forest", subzone = "Goldshire", indoors = false,
		forms = {}, form = 0, stealth = false, auras = {}, spec = 1, numSpecs = 1, group = "solo",
		pvp = false, casting = nil, channel = nil, dead = false, combat = false, shift = false,
		classID = 1,
		transmog = true, -- C_TransmogOutfitInfo.IsTransmogEnabled
		outfitBlocked = false, -- the game refuses outfit changes to addons (ADDON_ACTION_BLOCKED)
	}
	M.W = {
		items = {}, -- guid -> item
		equip = {}, -- slot -> guid
		bags = {}, -- bag -> { size, family, slots = { slot -> guid } }
		locks = {}, -- location key -> true while the server works on it
		cursor = nil, -- { guid, from = location }
		sets = {}, -- id -> { id, name, icon, slots = { slot -> guid or "empty" }, ignored = { slot -> true } }
		bankOpen = false,
		bankTabs = { 6, 7 },
		outfits = {}, -- { id, name, index }, in the game's order
		activeOutfit = 0, -- 0: no outfit, the gear itself
	}
	M.nextOutfitID = 3 -- outfit IDs are not the player-facing indexes
	M.outfitCooldown = 1.5 -- the change is a spell with a cooldown
	M.outfitReady = 0
	M.outfitCalls = 0
	M.outfitCallsInCombat = 0
	M.nextGUID = 1
	M.nextSetID = 0
	M.moves = 0
	M.bindPrompt = nil
	M.pickedSet = nil
	M.usedSet = nil
	M.lastMenu = nil
	M.euiRegistered = nil
end

------------------------------------------------------------------------
-- Widgets
------------------------------------------------------------------------

local Widget = {}
local WidgetMeta = { __index = Widget }

local function newWidget(kind, name, parent, template)
	local w = setmetatable({
		__kind = kind, __name = name, __parent = parent, __template = template,
		__shown = true, __points = {}, __scripts = {}, __children = {},
		__text = "", __width = 0, __height = 0, __level = 1, __alpha = 1, __enabled = true,
	}, WidgetMeta)
	if parent then
		table.insert(parent.__children, w)
		w.__level = (parent.__level or 1) + 1
	end
	table.insert(M.frames, w)
	return w
end
M.newWidget = newWidget

for _, name in ipairs({
	"SetJustifyH", "SetJustifyV", "SetTextColor", "SetWordWrap", "SetColorTexture", "SetTexCoord", "SetDesaturated",
	"SetAutoFocus", "HighlightText", "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor", "AddLine",
	"SetOwner", "SetMultiLine", "SetMaxLetters", "SetFontObject", "SetFrameStrata", "RegisterForDrag",
	"SetClampedToScreen", "SetMovable", "SetCursorPosition", "SetTextInsets", "SetVertexColor",
	"SetUserPlaced", "StartMoving", "StopMovingOrSizing", "SetDefaultText", "CloseMenu", "SetDrawLayer",
	"SetHitRectInsets", "SetNormalFontObject", "SetHighlightFontObject", "SetDisabledFontObject",
	"SetPushedTextOffset", "SetShadowOffset", "SetShadowColor", "SetNormalTexture", "SetHighlightTexture",
	"SetPushedTexture", "SetDisabledTexture", "SetCheckedTexture", "SetDisabledCheckedTexture", "SetAtlas",
	"SetRotation", "SetBlendMode", "SetSnapToPixelGrid", "SetTexelSnappingBias", "SetIgnoreParentScale",
	"EnableKeyboard", "SetPropagateKeyboardInput", "SetSpacing", "SetNonSpaceWrap", "SetMaxLines",
}) do
	Widget[name] = noop
end

function Widget:SetPoint(point, ...)
	for index, existing in ipairs(self.__points) do
		if existing[1] == point then
			self.__points[index] = { point, ... }
			return
		end
	end
	table.insert(self.__points, { point, ... })
end
function Widget:GetPoint(index)
	local p = self.__points[index or 1]
	if p then
		return unpack(p)
	end
end
function Widget:GetNumPoints() return #self.__points end
function Widget:ClearAllPoints() self.__points = {} end
function Widget:SetAllPoints(rel) self.__points = { { "ALL", rel } } end
function Widget:SetSize(w, h) self.__width, self.__height = w, h end
function Widget:SetWidth(w) self.__width = w end
function Widget:SetHeight(h) self.__height = h end
function Widget:GetWidth() return self.__width end
-- (ScrollingEditBoxTemplate)
function Widget:GetEditBox() self.__editBox = self.__editBox or M.newWidget("EditBox", nil, self); return self.__editBox end
function Widget:GetScrollBox() return self end
function Widget:GetInputText() return self:GetText() end
function Widget:GetHeight() return self.__height end
function Widget:GetSize() return self.__width, self.__height end
function Widget:GetRight() return self.__right or 0 end
function Widget:GetTop() return self.__top or 0 end
function Widget:GetLeft() return self.__left or 0 end
function Widget:GetBottom() return self.__bottom or 0 end
function Widget:SetScale(s) self.__scale = s end
function Widget:GetScale() return self.__scale or 1 end
function Widget:GetEffectiveScale() return self.__scale or 1 end
function Widget:GetObjectType() return self.__kind end
function Widget:GetStringWidth() return #tostring(self.__text or "") * 6 end
function Widget:GetFrameStrata() return "MEDIUM" end

-- Like the game: a frame is on screen while it and all its parents are shown, and OnShow and
-- OnHide come to every shown frame under the one that changed.
local function visible(w)
	while w do
		if not w.__shown then return false end
		w = w.__parent
	end
	return true
end
local function fire(w, script)
	if w.__scripts[script] then w.__scripts[script](w) end
	for _, child in ipairs(w.__children) do
		if child.__shown then fire(child, script) end
	end
end
function Widget:Show()
	local was = visible(self)
	self.__shown = true
	if not was and visible(self) then fire(self, "OnShow") end
end
function Widget:Hide()
	local was = visible(self)
	self.__shown = false
	if was then fire(self, "OnHide") end
end
function Widget:SetShown(s) if s then self:Show() else self:Hide() end end
function Widget:IsShown() return self.__shown end
function Widget:IsVisible() return visible(self) end
function Widget:GetParent() return self.__parent end
function Widget:SetParent(parent)
	local was = visible(self)
	local old = self.__parent
	if old then
		for index, child in ipairs(old.__children) do
			if child == self then table.remove(old.__children, index) break end
		end
	end
	self.__parent = parent
	if parent then table.insert(parent.__children, self) end
	local now = visible(self)
	if was and not now then fire(self, "OnHide") elseif now and not was then fire(self, "OnShow") end
end
function Widget:SetAlpha(a) self.__alpha = a end
function Widget:GetAlpha() return self.__alpha end
function Widget:SetScript(n, f) self.__scripts[n] = f end
function Widget:GetScript(n) return self.__scripts[n] end
function Widget:HasScript() return true end
function Widget:HookScript(n, f)
	local old = self.__scripts[n]
	self.__scripts[n] = old and function(...) old(...); f(...) end or f
end
function Widget:CreateTexture() return newWidget("Texture", nil, self) end
function Widget:CreateFontString() return newWidget("FontString", nil, self) end
function Widget:SetText(t)
	self.__text = t
	if self.__scripts.OnTextChanged then self.__scripts.OnTextChanged(self, false) end
end
function Widget:GetText() return self.__text end
function Widget:SetFormattedText(fmt, ...) self:SetText(string.format(fmt, ...)) end
function Widget:SetTexture(t) self.__texture = t end
function Widget:GetTexture() return self.__texture end
function Widget:SetFont() return true end
function Widget:GetFont() return "Fonts\\FRIZQT___CYR.TTF", 12, "" end
function Widget:GetFontString()
	self.__fontString = self.__fontString or newWidget("FontString", nil, self)
	return self.__fontString
end
function Widget:GetFrameLevel() return self.__level end
function Widget:SetFrameLevel(l) self.__level = l end
function Widget:GetName() return self.__name end
function Widget:SetEnabled(e) self.__enabled = e and true or false end
function Widget:Enable() self.__enabled = true end
function Widget:Disable() self.__enabled = false end
function Widget:IsEnabled() return self.__enabled end
function Widget:EnableMouse(e) self.__mouse = e end
function Widget:SetChecked(c) self.__checked = c and true or false end
function Widget:GetChecked() return self.__checked end
function Widget:RegisterForClicks(...) self.__clicks = { ... } end
function Widget:IsMouseOver() return self.__mouseOver or false end
function Widget:GetRegions() end
function Widget:GetChildren() return unpack(self.__children) end
function Widget:SetFocus()
	if M.focus and M.focus ~= self then M.focus:ClearFocus() end
	M.focus = self
end
function Widget:ClearFocus()
	if M.focus == self then
		M.focus = nil
		if self.__scripts.OnEditFocusLost then self.__scripts.OnEditFocusLost(self) end
	end
end
function Widget:HasFocus() return M.focus == self end
function Widget:RegisterEvent(e)
	M.events[e] = M.events[e] or {}
	M.events[e][self] = true
end
function Widget:RegisterUnitEvent(e, unit)
	M.events[e] = M.events[e] or {}
	M.events[e][self] = true
	M.unitEvents[e] = M.unitEvents[e] or {}
	M.unitEvents[e][self] = unit
end
function Widget:UnregisterEvent(e)
	if M.events[e] then M.events[e][self] = nil end
end
function Widget:UnregisterAllEvents()
	for _, frames in pairs(M.events) do frames[self] = nil end
end
function Widget:IsEventRegistered(e) return M.events[e] and M.events[e][self] or false end
function Widget:SetupMenu(gen) self.__menu = gen end
function Widget:GenerateMenu()
	if self.__menu then
		local root = M.FakeMenuRoot()
		self.__menu(self, root)
		self.__lastMenu = root
	end
end
function Widget:SetDataProvider(dp, retainScrollPosition)
	self.__rows = {}
	for _, item in ipairs(dp.items) do
		local row = newWidget("Button", nil, self)
		row.__data = item
		self.__view.initializer(row, item)
		table.insert(self.__rows, row)
	end
end
function Widget:ForEachFrame(func)
	for _, row in ipairs(self.__rows or {}) do func(row, row.__data) end
end
-- GameTooltip
function Widget:SetEquipmentSet(id) self.__text = "set " .. tostring(id) end

function M.FakeMenuRoot()
	local root = { items = {} }
	local function entry(kind, text, fn, value, selected)
		local e = { kind = kind, text = text, fn = fn, value = value, selected = selected, enabled = true }
		function e:SetEnabled(on) self.enabled = on and true or false end
		table.insert(root.items, e)
		return e
	end
	function root:CreateTitle(t) return entry("title", t) end
	function root:CreateButton(t, f) return entry("button", t, f) end
	function root:CreateRadio(t, isSel, f, v) return entry("radio", t, f, v, isSel(v)) end
	function root:CreateDivider() return entry("divider") end
	return root
end

-- Picks the menu entry with this text (a dropdown's last generated menu or a context menu).
function M.Choose(root, text)
	for _, e in ipairs(root.items) do
		if e.text == text then
			assert(e.enabled, "menu entry disabled: " .. text)
			e.fn(e.value)
			return
		end
	end
	local texts = {}
	for _, e in ipairs(root.items) do texts[#texts + 1] = tostring(e.text) end
	error("no menu entry " .. text .. " in: " .. table.concat(texts, ", "))
end

function M.Click(w, mouse)
	assert(visible(w), "clicked a hidden frame")
	assert(w.__enabled, "clicked a disabled button")
	if w.__kind == "CheckButton" then w.__checked = not w.__checked end
	w.__scripts.OnClick(w, mouse or "LeftButton", false)
end

function M.Fire(event, ...)
	local list = {}
	for frame in pairs(M.events[event] or {}) do list[#list + 1] = frame end
	for _, frame in ipairs(list) do
		local unit = M.unitEvents[event] and M.unitEvents[event][frame]
		if frame.__scripts.OnEvent and (not unit or unit == (...)) then
			frame.__scripts.OnEvent(frame, event, ...)
		end
	end
end

------------------------------------------------------------------------
-- Time
------------------------------------------------------------------------

local STEP = 0.05

local function later(delay, fn)
	table.insert(M.pending, { at = M.now + delay, fn = fn })
end

-- Lets time pass: the server finishes its work, timers and tickers run, OnUpdate scripts run.
function M.Advance(seconds)
	local stop = M.now + (seconds or STEP)
	repeat
		M.now = M.now + STEP
		local due = {}
		for i = #M.pending, 1, -1 do
			if M.pending[i].at <= M.now + 1e-9 then
				table.insert(due, 1, table.remove(M.pending, i))
			end
		end
		table.sort(due, function(a, b) return a.at < b.at end)
		for _, work in ipairs(due) do work.fn() end
		local timers = {}
		for i = #M.timers, 1, -1 do
			if M.timers[i].at <= M.now + 1e-9 then
				table.insert(timers, 1, table.remove(M.timers, i))
			end
		end
		for _, timer in ipairs(timers) do timer.fn() end
		for _, ticker in ipairs(M.tickers) do
			if not ticker.cancelled and ticker.next <= M.now + 1e-9 then
				ticker.next = ticker.next + ticker.period
				ticker.fn(ticker)
			end
		end
		for _, frame in ipairs(M.frames) do
			if frame.__scripts.OnUpdate and visible(frame) then
				frame.__scripts.OnUpdate(frame, STEP)
			end
		end
	until M.now >= stop - 1e-9
end

------------------------------------------------------------------------
-- Inventory
------------------------------------------------------------------------

local FLAG_PLAYER, FLAG_BAGS, FLAG_BANK = 0x00100000, 0x00200000, 0x00400000
local BANK_OFFSET = 5

local SLOTS = {
	INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 },
	INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 },
	INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 },
	INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 },
	INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 },
	INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_TABARD = { 19 },
}

local function fits(guid, slot)
	local item = M.W.items[guid]
	for _, s in ipairs(SLOTS[item.loc] or {}) do
		if s == slot then return true end
	end
	return false
end

local function isBankBag(bag)
	for _, id in ipairs(M.W.bankTabs) do
		if id == bag then return true end
	end
	return false
end
M.isBankBag = isBankBag

local function reachable(bag)
	local b = M.W.bags[bag]
	return b ~= nil and (not isBankBag(bag) or M.W.bankOpen)
end

local function key(loc) return loc[1] .. ":" .. loc[2] .. ":" .. tostring(loc[3] or "") end

local function get(loc)
	if loc[1] == "e" then return M.W.equip[loc[2]] end
	local b = M.W.bags[loc[2]]
	return b and b.slots[loc[3]]
end

local function set(loc, guid)
	if loc[1] == "e" then
		M.W.equip[loc[2]] = guid
	else
		M.W.bags[loc[2]].slots[loc[3]] = guid
	end
	if guid then M.W.items[guid].where = loc end
end

local function locked(loc)
	if M.W.locks[key(loc)] then return true end
	local c = M.W.cursor
	return c ~= nil and key(c.from) == key(loc)
end

-- The server moves items with a delay: the places stay locked, then the events come.
local function lock(...)
	for _, loc in ipairs({ ... }) do
		local k = key(loc)
		M.W.locks[k] = true
		later(M.latency, function()
			M.W.locks[k] = nil
		end)
	end
	M.moves = M.moves + 1
	later(M.latency, function()
		M.Fire("PLAYER_EQUIPMENT_CHANGED")
		M.Fire("BAG_UPDATE_DELAYED")
	end)
end

-- A free slot of the carried bags that takes gear.
local function freeBagSlot(except)
	for bag = 0, 4 do
		local b = M.W.bags[bag]
		if b and b.family == 0 then
			for slot = 1, b.size do
				if not b.slots[slot] and not (except and except[1] == "b" and except[2] == bag and except[3] == slot) then
					return { "b", bag, slot }
				end
			end
		end
	end
end

local itemDefs = {}

-- An item: { id, name, loc = INVTYPE_*, class, subclass, boe }. Returns its GUID.
function M.Item(spec)
	local guid = "Item-0-" .. M.nextGUID
	M.nextGUID = M.nextGUID + 1
	local item = {
		guid = guid, id = spec.id, name = spec.name or ("item" .. spec.id), loc = spec.loc,
		class = spec.class or 4, subclass = spec.subclass or 0, boe = spec.boe, bound = not spec.boe,
	}
	item.link = "|cff1eff00|Hitem:" .. spec.id .. "|h[" .. item.name .. "]|h|r"
	M.W.items[guid] = item
	itemDefs[spec.id] = item
	return guid
end

function M.AddBag(bag, size, family)
	M.W.bags[bag] = { size = size, family = family or 0, slots = {} }
end

-- Puts an item somewhere directly (setting up a test, or the player's own hands).
function M.Place(guid, loc)
	local item = M.W.items[guid]
	if item.where then set(item.where, nil) end
	if loc then
		assert(not get(loc), "place taken: " .. key(loc))
		set(loc, guid)
	else
		item.where = nil
	end
end

-- The player swaps an item into a slot by hand: the old one goes where the new one was.
function M.HandEquip(guid, slot)
	local item = M.W.items[guid]
	local from = item.where
	local old = M.W.equip[slot]
	set(from, old)
	set({ "e", slot }, guid)
	if slot == 16 and item.loc == "INVTYPE_2HWEAPON" and M.W.equip[17] then
		local off = M.W.equip[17]
		M.W.equip[17] = nil
		set(assert(freeBagSlot()), off)
	end
	M.Fire("PLAYER_EQUIPMENT_CHANGED", slot)
end

function M.Where(guid)
	local loc = M.W.items[guid].where
	if not loc then return nil end
	if loc[1] == "e" then return "equip", loc[2] end
	return isBankBag(loc[2]) and "bank" or "bag", loc[2], loc[3]
end

function M.Worn(slot)
	return M.W.equip[slot]
end

-- An equipment set: slots[slot] is a GUID or "empty"; slots not listed are ignored.
function M.NewSet(name, slots, icon)
	M.nextSetID = M.nextSetID + 1
	local id = M.nextSetID
	M.W.sets[id] = { id = id, name = name, icon = icon or (100 + id), slots = slots }
	M.Fire("EQUIPMENT_SETS_CHANGED")
	return id
end

local function encode(guid)
	local loc = M.W.items[guid] and M.W.items[guid].where
	if not loc then return -1 end
	if loc[1] == "e" then return FLAG_PLAYER + loc[2] end
	if isBankBag(loc[2]) then
		return FLAG_BANK + FLAG_BAGS + (loc[2] - BANK_OFFSET) * 256 + loc[3]
	end
	return FLAG_PLAYER + FLAG_BAGS + loc[2] * 256 + loc[3]
end

local function setEquipped(s)
	for slot, want in pairs(s.slots) do
		if want == "empty" then
			if M.W.equip[slot] then return false end
		elseif M.W.equip[slot] ~= want then
			return false
		end
	end
	return true
end

------------------------------------------------------------------------
-- Globals
------------------------------------------------------------------------

function M.Install(env)
	local W, S = M.W, M.state

	env.print = function(...)
		local parts = {}
		for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
		table.insert(M.chat, table.concat(parts, " "))
	end
	env.UIParent = newWidget("Frame", "UIParent")
	env.GameTooltip = newWidget("GameTooltip", "GameTooltip")
	env.GameTooltip.__shown = false
	env.CreateFrame = function(kind, name, parent, template)
		local w = newWidget(kind, name, parent, template)
		if template == "UICheckButtonTemplate" then
			w.Text = newWidget("FontString", nil, w)
		end
		if template == "WowStyle1DropdownTemplate" then
			w.Text = newWidget("FontString", nil, w)
		end
		if template == "LargeSideTabButtonTemplate" and M.toc == 16001 then
			M.SideTab(w)
		end
		if name then env[name] = w end
		return w
	end
	env.CreateFont = function(name) return newWidget("Font", name) end
	env.C_XMLUtil = {
		GetTemplateInfo = function(name)
			if name == "LargeSideTabButtonTemplate" and M.toc ~= 16001 then return nil end
			return { type = "Frame" }
		end,
	}
	env.hooksecurefunc = function(object, name, hook)
		if type(object) == "string" then object, name, hook = env, object, name end
		local original = object[name]
		object[name] = function(...)
			local results = { original(...) }
			hook(...)
			return unpack(results)
		end
	end
	env.SOUNDKIT = { IG_CHARACTER_INFO_TAB = 841 }
	env.PlaySound = function(id) M.sound = id end
	env.Mixin = function(object, ...)
		for _, mixin in ipairs({ ... }) do
			for k, v in pairs(mixin) do object[k] = v end
		end
		return object
	end
	env.BackdropTemplateMixin = {}
	env.STANDARD_TEXT_FONT = "Fonts\\FRIZQT___CYR.TTF"
	env.tinsert = table.insert
	env.UISpecialFrames = {}
	env.SlashCmdList = {}
	env.C_Timer = {
		After = function(delay, fn) table.insert(M.timers, { at = M.now + delay, fn = fn }) end,
		NewTicker = function(period, fn)
			local ticker = { period = period, next = M.now + period, fn = fn }
			function ticker:Cancel() self.cancelled = true end
			table.insert(M.tickers, ticker)
			return ticker
		end,
	}
	env.GetTime = function() return M.now end
	env.GetBuildInfo = function() return "1.60.1", "70205", "Oct 3 2026", M.toc end
	env.WOW_PROJECT_CAMELOT = 99
	env.WOW_PROJECT_ID = M.toc == 16001 and 99 or 1
	env.GetLocale = function() return M.locale end
	env.UnitFullName = function() return "Danpiel", nil end
	env.GetRealmName = function() return "Forever" end
	env.C_AddOns = { GetAddOnMetadata = function() return "1.0.0" end }
	env.InCombatLockdown = function() return S.combat end
	env.UnitIsDeadOrGhost = function() return S.dead end
	env.IsShiftKeyDown = function() return S.shift end
	env.UnitCastingInfo = function() if S.casting then return S.casting.name, nil, nil, nil, nil, nil, nil, nil, S.casting.id end end
	env.UnitChannelInfo = function() if S.channel then return S.channel.name, nil, nil, nil, nil, nil, nil, S.channel.id end end

	-- Settings
	M.categories = {}
	env.Settings = {
		RegisterCanvasLayoutCategory = function(panel, name)
			local category = { panel = panel, name = name, GetID = function() return 77 end }
			table.insert(M.categories, category)
			return category
		end,
		RegisterAddOnCategory = noop,
		OpenToCategory = function(id)
			local panel = M.categories[1].panel
			M.openedCategory = id
			env.SettingsPanel:Show()
			if panel:GetParent() ~= env.SettingsPanel then panel:SetParent(env.SettingsPanel) end
			panel:Show()
		end,
	}
	env.SettingsPanel = newWidget("Frame", "SettingsPanel")
	env.SettingsPanel.__shown = false
	env.HideUIPanel = function(frame) frame:Hide() end
	env.MenuUtil = {
		CreateContextMenu = function(owner, gen)
			local root = M.FakeMenuRoot()
			gen(owner, root)
			M.lastMenu = root
		end,
	}
	env.CreateScrollBoxListLinearView = function()
		local view = {}
		function view:SetElementExtent() end
		function view:SetElementInitializer(_, fn) self.initializer = fn end
		return view
	end
	env.ScrollUtil = {
		InitScrollBoxListWithScrollBar = function(box, _, view) box.__view = view end,
		RegisterScrollBoxWithScrollBar = noop,
	}
	env.StaticPopupDialogs = {}
	env.StaticPopup_Show = function(which, text, _, data) M.lastPopup = { which = which, text = text, data = data } end
	env.CreateDataProvider = function(items) return { items = items } end
	env.ScrollBoxConstants = { RetainScrollPosition = true, DiscardScrollPosition = false }

	-- The character sheet
	env.CharacterFrame = newWidget("Frame", "CharacterFrame", env.UIParent)
	env.CharacterFrame.__shown = false
	env.PaperDollFrame = newWidget("Frame", "PaperDollFrame", env.CharacterFrame)
	env.CharacterModelScene = newWidget("Frame", "CharacterModelScene", env.PaperDollFrame)
	if M.toc == 16001 then
		local sheet = env.CharacterFrame
		local row = newWidget("Frame", "CharacterFrameModeTabs", sheet)
		row:SetSize(64, 384)
		row:SetPoint("TOPLEFT", sheet, "TOPRIGHT", 0, -30)
		row.Tabs = {}
		sheet.ModeTabs = row
		env.CharacterFrameModeTabs = row
		for i = 1, 6 do
			local tab = newWidget("Frame", "CharacterFrameModeTab" .. i, row)
			M.SideTab(tab)
			row.Tabs[i] = tab
			env["CharacterFrameModeTab" .. i] = tab
		end
		function sheet:UpdateTabLayout()
			local previous
			for _, tab in ipairs(self.ModeTabs.Tabs) do
				tab:ClearAllPoints()
				if tab:IsShown() then
					if previous then
						tab:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -2)
					else
						tab:SetPoint("TOPLEFT", self.ModeTabs, "TOPLEFT")
					end
					previous = tab
				end
			end
		end
		sheet:UpdateTabLayout()
	end

	-- Conditions
	env.IsMounted = function() return S.mounted end
	env.IsFlying = function() return S.flying end
	env.IsSwimming = function() return S.swimming end
	env.IsSubmerged = function() return S.submerged end
	env.UnitOnTaxi = function() return S.taxi end
	env.IsResting = function() return S.resting end
	env.IsInInstance = function() return S.instance ~= "none", S.instance end
	env.GetRealZoneText = function() return S.zone end
	env.GetZoneText = function() return S.zone end
	env.GetSubZoneText = function() return S.subzone end
	env.GetMinimapZoneText = function() return S.subzone ~= "" and S.subzone or S.zone end
	env.IsIndoors = function() return S.indoors end
	env.GetNumShapeshiftForms = function() return #S.forms end
	env.GetShapeshiftForm = function() return S.form end
	env.GetShapeshiftFormInfo = function(index)
		local form = S.forms[index]
		if form then return 1000 + form.id, index == S.form, true, form.id end
	end
	env.IsStealthed = function() return S.stealth end
	env.UnitClass = function() return "Warrior", "WARRIOR", S.classID end
	env.IsInRaid = function() return S.group == "raid" end
	env.IsInGroup = function() return S.group ~= "solo" end
	env.UnitIsPVP = function() return S.pvp end
	M.spellNames = { [7620] = "Fishing", [131474] = "Fishing", [2580] = "Find Minerals", [768] = "Cat Form", [5487] = "Bear Form" }
	env.C_Spell = { GetSpellName = function(id) return M.spellNames[id] end }
	env.C_UnitAuras = {
		GetPlayerAuraBySpellID = function(id) if S.auras[id] then return { spellId = id, name = S.auras[id] } end end,
		GetAuraDataBySpellName = function(_, name)
			for id, auraName in pairs(S.auras) do
				if auraName == name then return { spellId = id, name = name } end
			end
		end,
	}
	env.C_SpecializationInfo = {
		GetSpecialization = function() return S.spec end,
		GetSpecializationInfo = function(index) return 70 + index, "Spec " .. index end,
		GetNumSpecializationsForClassID = function() return S.numSpecs end,
	}

	-- Inventory
	env.Enum = {
		BankType = { Character = 0, Account = 2 },
		BagIndex = { Backpack = 0, CharacterBankTab_1 = 6, CharacterBankTab_2 = 7 },
		ItemClass = { Weapon = 2, Armor = 4 },
		ItemWeaponSubclass = { Fishingpole = 20 },
		TransmogSituationTrigger = { None = 0, Manual = 1, EquipmentSet = 6 },
	}
	env.BACKPACK_CONTAINER = 0
	env.NUM_BAG_SLOTS = 4
	env.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
	env.ITEM_INVENTORY_BANK_BAG_OFFSET = BANK_OFFSET
	env.EQUIPMENT_SET_EMPTY_SLOT, env.EQUIPMENT_SET_IGNORED_SLOT, env.EQUIPMENT_SET_ITEM_MISSING = 0, 1, -1
	env.ITEM_INVENTORY_LOCATION_PLAYER = FLAG_PLAYER
	env.ITEM_INVENTORY_LOCATION_BAGS = FLAG_BAGS
	env.ITEM_INVENTORY_LOCATION_BANK = FLAG_BANK
	env.ITEM_INVENTORY_BAG_BIT_OFFSET = 8

	env.ItemLocation = {
		CreateFromEquipmentSlot = function(_, slot) return { "e", slot } end,
		CreateFromBagAndSlot = function(_, bag, slot) return { "b", bag, slot } end,
	}
	local function readable(loc)
		return loc[1] == "e" or reachable(loc[2])
	end
	env.C_Item = {
		DoesItemExist = function(loc) return readable(loc) and get(loc) ~= nil end,
		GetItemGUID = function(loc) return readable(loc) and get(loc) or nil end,
		GetItemIDByGUID = function(guid) return W.items[guid] and W.items[guid].id end,
		GetItemLinkByGUID = function(guid) return W.items[guid] and W.items[guid].link end,
		GetItemInfoInstant = function(id)
			local item = itemDefs[id]
			if item then return id, "Armor", "Misc", item.loc, 1, item.class, item.subclass end
		end,
	}
	env.GetInventoryItemID = function(_, slot) local g = W.equip[slot]; return g and W.items[g].id end
	env.GetInventoryItemLink = function(_, slot) local g = W.equip[slot]; return g and W.items[g].link end
	env.IsInventoryItemLocked = function(slot) return locked({ "e", slot }) end
	env.C_Container = {
		GetContainerNumSlots = function(bag) return reachable(bag) and W.bags[bag].size or 0 end,
		GetContainerNumFreeSlots = function(bag)
			if not reachable(bag) then return 0, 0 end
			local b, free = W.bags[bag], 0
			for slot = 1, b.size do if not b.slots[slot] then free = free + 1 end end
			return free, b.family
		end,
		GetContainerItemInfo = function(bag, slot)
			if not reachable(bag) then return nil end
			local guid = W.bags[bag].slots[slot]
			if guid then
				local item = W.items[guid]
				return { itemID = item.id, hyperlink = item.link, stackCount = 1, isLocked = locked({ "b", bag, slot }) }
			end
		end,
	}
	env.C_Bank = { FetchPurchasedBankTabIDs = function() return { unpack(W.bankTabs) } end }
	env.CursorHasItem = function() return W.cursor ~= nil end
	env.GetCursorInfo = function() if W.cursor then return "item", W.items[W.cursor.guid].id end end
	env.ClearCursor = function() W.cursor = nil end
	env.C_PaperDollInfo = {
		CursorCanGoInSlot = function(slot) return W.cursor ~= nil and fits(W.cursor.guid, slot) end,
	}

	env.PickupInventoryItem = function(slot)
		if S.combat and not (slot >= 16 and slot <= 18) then
			error("ADDON_ACTION_BLOCKED: PickupInventoryItem in combat")
		end
		local dest = { "e", slot }
		local c = W.cursor
		if not c then
			if W.equip[slot] and not locked(dest) then W.cursor = { guid = W.equip[slot], from = dest } end
			return
		end
		if key(c.from) == key(dest) then W.cursor = nil return end
		local item = W.items[c.guid]
		if not fits(c.guid, slot) or locked(dest) then return end
		if not item.bound then M.bindPrompt = c.guid return end
		local old = W.equip[slot]
		if old and c.from[1] == "e" and not fits(old, c.from[2]) then return end
		local displaced
		if slot == 16 and item.loc == "INVTYPE_2HWEAPON" and W.equip[17] and key(c.from) ~= "e:17:" then
			displaced = 17
		elseif slot == 17 and W.equip[16] and W.items[W.equip[16]].loc == "INVTYPE_2HWEAPON" then
			displaced = 16
		end
		local from = c.from
		set(from, old)
		set(dest, c.guid)
		local extra
		if displaced then
			extra = freeBagSlot()
			if not extra then
				-- Inventory is full: the game undoes it.
				set(dest, old)
				set(from, c.guid)
				return
			end
			local g = W.equip[displaced]
			W.equip[displaced] = nil
			set(extra, g)
		end
		W.cursor = nil
		if extra then lock(from, dest, extra, { "e", displaced }) else lock(from, dest) end
	end
	env.C_Container.PickupContainerItem = function(bag, slot)
		if not reachable(bag) or slot > W.bags[bag].size then return end
		local dest = { "b", bag, slot }
		local c = W.cursor
		if not c then
			if get(dest) and not locked(dest) then W.cursor = { guid = get(dest), from = dest } end
			return
		end
		if key(c.from) == key(dest) or locked(dest) then
			W.cursor = nil
			return
		end
		local target = get(dest)
		if c.from[1] == "e" and target and (not fits(target, c.from[2]) or not W.items[target].bound) then return end
		if W.bags[bag].family ~= 0 then return end
		local from = c.from
		set(from, target)
		set(dest, c.guid)
		W.cursor = nil
		lock(from, dest)
	end

	-- Equipment sets
	env.C_EquipmentSet = {
		GetEquipmentSetIDs = function()
			local ids = {}
			for id in pairs(W.sets) do ids[#ids + 1] = id end
			table.sort(ids)
			return ids
		end,
		GetEquipmentSetInfo = function(id)
			local s = W.sets[id]
			if s then return s.name, s.icon, s.id, setEquipped(s) end
		end,
		GetItemLocations = function(id)
			local s, locations = W.sets[id], {}
			if not s then return nil end
			for slot = 1, 19 do
				local want = s.slots[slot]
				if want == nil then
					locations[slot] = 1
				elseif want == "empty" then
					locations[slot] = 0
				else
					locations[slot] = encode(want)
				end
			end
			return locations
		end,
		GetItemIDs = function(id)
			local s, ids = W.sets[id], {}
			for slot, want in pairs(s and s.slots or {}) do
				ids[slot] = want ~= "empty" and W.items[want].id or 0
			end
			return ids
		end,
		GetIgnoredSlots = function(id)
			local s, ignored = W.sets[id], {}
			for slot = 1, 19 do ignored[slot] = s.slots[slot] == nil end
			return ignored
		end,
		-- The game's own swap: straight to the end, then EQUIPMENT_SWAP_FINISHED.
		UseEquipmentSet = function(id)
			if S.combat then error("UseEquipmentSet in combat") end
			local s = W.sets[id]
			for slot, want in pairs(s.slots) do
				if want == "empty" then
					local g = W.equip[slot]
					if g then
						local free = freeBagSlot()
						if free then
							W.equip[slot] = nil
							set(free, g)
						end
					end
				elseif W.equip[slot] ~= want and W.items[want].where
					and not (W.items[want].where[1] == "b" and isBankBag(W.items[want].where[2])) then
					M.HandEquip(want, slot)
				end
			end
			M.usedSet = id
			later(M.latency, function() M.Fire("EQUIPMENT_SWAP_FINISHED", true, id) end)
			return true
		end,
		PickupEquipmentSet = function(id) M.pickedSet = id end,
	}

	-- Transmog outfits, as on Forever 1.60 and Retail 12.x. A change is a spell: the server shows
	-- the outfit a moment later, it has a cooldown (a change asked for on cooldown does nothing), and
	-- it does not happen in combat.
	local function findOutfit(id)
		for _, o in ipairs(W.outfits) do
			if o.id == id then return o end
		end
	end
	local function outfitInfo(o)
		return {
			outfitID = o.id, name = o.name, icon = 1000 + o.id, situationCategories = {},
			isEventOutfit = o.event or false, isDisabled = o.disabled or false, playerFacingOutfitIndex = o.index,
		}
	end
	local function showOutfit(id, fn)
		M.outfitCalls = M.outfitCalls + 1
		if S.outfitBlocked then
			M.Fire("ADDON_ACTION_BLOCKED", "dOutfits", fn .. "()")
			return
		end
		if S.combat then
			M.outfitCallsInCombat = M.outfitCallsInCombat + 1
			return
		end
		if M.now < M.outfitReady then return end
		M.outfitReady = M.now + M.outfitCooldown
		later(M.latency, function()
			W.activeOutfit = id
			M.Fire("TRANSMOG_DISPLAYED_OUTFIT_CHANGED")
		end)
	end
	env.C_TransmogOutfitInfo = {
		IsTransmogEnabled = function() return S.transmog end,
		GetOutfitsInfo = function()
			local list = {}
			for _, o in ipairs(W.outfits) do list[#list + 1] = outfitInfo(o) end
			return list
		end,
		GetOutfitInfo = function(id)
			local o = findOutfit(id)
			return o and outfitInfo(o) or nil
		end,
		GetOutfitInfoByName = function(name)
			for _, o in ipairs(W.outfits) do
				if o.name:lower() == name:lower() then return outfitInfo(o) end
			end
		end,
		GetActiveOutfitID = function() return W.activeOutfit end,
		ChangeDisplayedOutfit = function(id, trigger, toggleLock, allowRemoveOutfit)
			assert(type(id) == "number" and type(trigger) == "number", "ChangeDisplayedOutfit: bad arguments")
			assert(type(toggleLock) == "boolean" and type(allowRemoveOutfit) == "boolean", "ChangeDisplayedOutfit: bad flags")
			if not findOutfit(id) then return end
			if allowRemoveOutfit and W.activeOutfit == id then id = 0 end
			showOutfit(id, "C_TransmogOutfitInfo.ChangeDisplayedOutfit")
		end,
		ClearDisplayedOutfit = function(trigger, toggleLock)
			assert(type(trigger) == "number" and type(toggleLock) == "boolean", "ClearDisplayedOutfit: bad arguments")
			showOutfit(0, "C_TransmogOutfitInfo.ClearDisplayedOutfit")
		end,
	}
	return env
end

-- An outfit made at the transmogrifier; returns its ID.
function M.NewOutfit(name, options)
	local W = M.W
	local id = M.nextOutfitID
	M.nextOutfitID = M.nextOutfitID + 1
	local o = { id = id, name = name, index = #W.outfits + 1 }
	for key, value in pairs(options or {}) do o[key] = value end
	table.insert(W.outfits, o)
	return id
end

-- The player changes the outfit through the game (spellbook, /outfit).
function M.HandOutfit(id)
	M.W.activeOutfit = id
end

-- The banker: the bank tabs can be read and used while it is open.
function M.OpenBank()
	M.W.bankOpen = true
	M.Fire("BANKFRAME_OPENED")
end

function M.CloseBank()
	M.W.bankOpen = false
	M.Fire("BANKFRAME_CLOSED")
end

function M.SideTab(w)
	w:SetSize(43, 55)
	for _, key in ipairs({ "Background", "Icon", "Mask", "SelectedTexture", "TabGlow", "HighlightTexture" }) do
		w[key] = newWidget("Texture", nil, w)
	end
	w.SelectedTexture.__shown = false
	w.HighlightTexture.__shown = false
	function w:SetCustomOnMouseUpHandler(handler) self.__customUp = handler end
	function w:SetFillToInterior(fill, size) self.__fill = size end
	function w:SetChecked(checked)
		self.__checked = checked and true or false
		self.SelectedTexture:SetShown(checked)
		self.Icon:SetTexture("atlas:side-tab")
	end
	w.__scripts.OnMouseUp = function(self, button)
		if self.__customUp then self.__customUp(self, button, true) end
	end
end

-- A mouse click on a frame that takes the mouse button by OnMouseUp.
function M.MouseUp(frame, button)
	frame.__mouseOver = true
	frame.__scripts.OnMouseUp(frame, button or "LeftButton")
	frame.__mouseOver = false
end

function M.InstallEllesmere(env)
	local eui = { plugins = {}, built = {} }
	local panel = newWidget("Frame", "EllesmereUIPanel", env.UIParent)
	panel.__shown = false
	local content = newWidget("Frame", nil, panel)
	function eui.RegisterPlugin(id, spec)
		assert(type(spec.label) == "string" and #spec.modules >= 1, "bad plugin spec")
		for _, module in ipairs(spec.modules) do
			assert(type(module.key) == "string" and type(module.title) == "string" and #module.pages >= 1
				and type(module.buildPage) == "function", "bad module spec")
		end
		if eui.plugins[id] then return false end
		eui.plugins[id] = spec
		M.euiRegistered = (M.euiRegistered or 0) + 1
		return true
	end
	function eui.OpenPlugin(id, moduleKey)
		local spec = eui.plugins[id]
		local module
		for _, candidate in ipairs(spec and spec.modules or {}) do
			if moduleKey == nil or candidate.key == moduleKey then module = module or candidate end
		end
		if not module or M.state.combat then return false end
		local pageName = module.pages[1]
		panel:Show()
		if not eui.built[pageName] then
			eui.built[pageName] = true
			M.euiHeight = module.buildPage(pageName, content, -10)
		elseif module.onPageCacheRestore then
			module.onPageCacheRestore(pageName)
		end
		return true
	end
	function eui.IsSearchPrebuild() return false end
	function eui.GetAccentColor() return 0.86, 0.65, 0.5 end
	function eui.GetFontPath() return "Interface\\AddOns\\EllesmereUI\\media\\fonts\\Expressway.ttf" end
	function eui:Hide() panel:Hide() end
	env.EllesmereUI = eui
	M.eui, M.euiPanel = eui, panel
	return eui
end

return M

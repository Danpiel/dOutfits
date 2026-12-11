-- What rules can wait for. Each kind of condition:
--   key, title         saved key and the name shown in the menus
--   check(value)       true while it holds
--   value              nil, "list" (values() gives { { value =, text = } }) or "text" (with hint)
--   events, unitEvents the game events after which it is checked at once (it is also checked
--                      twice a second, so a missing event only slows it down)
--   available()        false on a client or character it makes no sense for: left out of the menu
-- A rule holds when every one of its conditions holds (or does not, for the negated ones).

local _, ns = ...
local L = ns.L

local Conditions = {}
ns.Conditions = Conditions

local Inventory = ns.Inventory

Conditions.types = {}
Conditions.byKey = {}

local function Define(kind)
	Conditions.types[#Conditions.types + 1] = kind
	Conditions.byKey[kind.key] = kind
end

local function Call(func, ...)
	if type(func) ~= "function" then
		return nil
	end
	local ok, a, b, c, d = pcall(func, ...)
	if ok then
		return ns.Plain(a), ns.Plain(b), ns.Plain(c), ns.Plain(d)
	end
end

------------------------------------------------------------------------
-- State the client does not keep: fishing and an open profession
------------------------------------------------------------------------

local FISHING_SPELLS = { 7620, 7731, 7732, 18248, 33095, 51294, 88868, 131474, 131476, 131490 }
local FISHING_TIME = 90 -- seconds after the last cast the player still counts as fishing

local fishingNames
local function IsFishingSpell(spellID)
	spellID = ns.Plain(spellID)
	if not spellID then
		return false
	end
	if not fishingNames then
		fishingNames = {}
		for _, id in ipairs(FISHING_SPELLS) do
			fishingNames[id] = true
			local name = Call(C_Spell and C_Spell.GetSpellName, id)
			if name then
				fishingNames[name] = true
			end
		end
	end
	if fishingNames[spellID] then
		return true
	end
	local name = Call(C_Spell and C_Spell.GetSpellName, spellID)
	return name ~= nil and fishingNames[name] == true
end

Conditions.state = { fishingUntil = 0, profession = false }

local tracker = CreateFrame("Frame")
for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "CRAFT_SHOW", "CRAFT_CLOSE", "PLAYER_ENTERING_WORLD" }) do
	pcall(tracker.RegisterEvent, tracker, event)
end
for _, event in ipairs({ "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_SUCCEEDED" }) do
	pcall(tracker.RegisterUnitEvent, tracker, event, "player")
end
tracker:SetScript("OnEvent", function(_, event, _, _, spellID)
	local state = Conditions.state
	if event == "TRADE_SKILL_SHOW" or event == "CRAFT_SHOW" then
		state.profession = true
	elseif event == "TRADE_SKILL_CLOSE" or event == "CRAFT_CLOSE" or event == "PLAYER_ENTERING_WORLD" then
		state.profession = false
		if event == "PLAYER_ENTERING_WORLD" then
			state.fishingUntil = 0
		end
	elseif IsFishingSpell(spellID) then
		state.fishingUntil = GetTime() + FISHING_TIME
	end
end)

------------------------------------------------------------------------
-- Kinds
------------------------------------------------------------------------

local ZONE_EVENTS = { "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }

Define({
	key = "mounted",
	title = L["Mounted"],
	events = { "PLAYER_MOUNT_DISPLAY_CHANGED" },
	unitEvents = { "UNIT_AURA" },
	check = function()
		return IsMounted() and true or false
	end,
})

Define({
	key = "flying",
	title = L["Flying"],
	check = function()
		return IsFlying() and true or false
	end,
})

Define({
	key = "swimming",
	title = L["Swimming"],
	events = { "MIRROR_TIMER_START", "MIRROR_TIMER_STOP" },
	check = function()
		return (IsSwimming() or (IsSubmerged and IsSubmerged())) and true or false
	end,
})

Define({
	key = "taxi",
	title = L["On a flight path"],
	events = { "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED" },
	check = function()
		return UnitOnTaxi("player") and true or false
	end,
})

Define({
	key = "fishingPole",
	title = L["Fishing pole in hand"],
	events = { "PLAYER_EQUIPMENT_CHANGED" },
	check = function()
		return Inventory.IsFishingPole(GetInventoryItemID("player", 16))
	end,
})

Define({
	key = "fishing",
	title = L["Fishing"],
	tip = L["From the first cast of Fishing until 90 seconds after the last one, or until you mount."],
	unitEvents = { "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP" },
	check = function()
		local state = Conditions.state
		if state.fishingUntil > 0 and IsMounted() then
			state.fishingUntil = 0
		end
		return GetTime() < state.fishingUntil
	end,
})

Define({
	key = "resting",
	title = L["Resting (city or inn)"],
	events = { "PLAYER_UPDATE_RESTING" },
	check = function()
		return IsResting() and true or false
	end,
})

local INSTANCE_TYPES = {
	{ value = "none", text = L["open world"] },
	{ value = "party", text = L["dungeon"] },
	{ value = "raid", text = L["raid"] },
	{ value = "pvp", text = L["battleground"] },
	{ value = "arena", text = L["arena"] },
	{ value = "scenario", text = L["scenario"] },
}

Define({
	key = "instance",
	title = L["Location type"],
	value = "list",
	values = function()
		return INSTANCE_TYPES
	end,
	default = "party",
	events = ZONE_EVENTS,
	check = function(value)
		local _, kind = IsInInstance()
		return (kind or "none") == value
	end,
})

local function SplitNames(text)
	local names = {}
	for name in tostring(text or ""):gmatch("[^;,]+") do
		name = ns.Fold(ns.Trim(name))
		if name ~= "" then
			names[#names + 1] = name
		end
	end
	return names
end

local function CurrentZone()
	local sub = GetSubZoneText and GetSubZoneText() or ""
	if sub ~= "" then
		return sub
	end
	return GetRealZoneText and GetRealZoneText() or ""
end
Conditions.CurrentZone = CurrentZone

Define({
	key = "zone",
	title = L["Zone"],
	value = "text",
	hint = L["Zone or subzone names, separated by commas."],
	current = CurrentZone,
	events = ZONE_EVENTS,
	check = function(value)
		local names = SplitNames(value)
		if #names == 0 then
			return false
		end
		local here = {}
		for _, getter in ipairs({ GetRealZoneText, GetZoneText, GetSubZoneText, GetMinimapZoneText }) do
			local name = Call(getter)
			if name and name ~= "" then
				here[ns.Fold(name)] = true
			end
		end
		for _, name in ipairs(names) do
			if here[name] then
				return true
			end
		end
		return false
	end,
})

Define({
	key = "indoors",
	title = L["Indoors"],
	events = { "ZONE_CHANGED_INDOORS" },
	check = function()
		return IsIndoors() and true or false
	end,
})

-- Forms and stances: druid forms, ghost wolf, stealth forms, warrior stances...
local function Forms()
	local list = { { value = 0, text = L["any form or stance"] } }
	for index = 1, (GetNumShapeshiftForms and GetNumShapeshiftForms() or 0) do
		local _, _, _, spellID = GetShapeshiftFormInfo(index)
		local name = spellID and Call(C_Spell and C_Spell.GetSpellName, spellID)
		if name then
			list[#list + 1] = { value = spellID, text = name }
		end
	end
	return list
end

Define({
	key = "form",
	title = L["Form or stance"],
	value = "list",
	values = Forms,
	default = 0,
	available = function()
		return GetNumShapeshiftForms ~= nil and GetNumShapeshiftForms() > 0
	end,
	events = { "UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_FORMS" },
	check = function(value)
		local current = GetShapeshiftForm and GetShapeshiftForm() or 0
		if value == 0 or value == nil then
			return current > 0
		end
		if current == 0 then
			return false
		end
		local _, active, _, spellID = GetShapeshiftFormInfo(current)
		return active and spellID == value or false
	end,
})

Define({
	key = "stealth",
	title = L["Stealthed"],
	events = { "UPDATE_STEALTH" },
	check = function()
		return IsStealthed() and true or false
	end,
})

Define({
	key = "aura",
	title = L["Aura on you"],
	value = "text",
	hint = L["The name or spell ID of a buff or debuff."],
	unitEvents = { "UNIT_AURA" },
	check = function(value)
		local text = ns.Trim(value)
		if text == "" then
			return false
		end
		local id = tonumber(text)
		if id then
			return Call(C_UnitAuras.GetPlayerAuraBySpellID, id) ~= nil
		end
		return Call(C_UnitAuras.GetAuraDataBySpellName, "player", text, "HELPFUL") ~= nil
			or Call(C_UnitAuras.GetAuraDataBySpellName, "player", text, "HARMFUL") ~= nil
	end,
})

local function SpecCount()
	local info = C_SpecializationInfo
	if not (info and info.GetSpecializationInfo and info.GetNumSpecializationsForClassID) then
		return 0
	end
	local _, _, classID = UnitClass("player")
	return Call(info.GetNumSpecializationsForClassID, classID) or 0
end

Define({
	key = "spec",
	title = L["Specialization"],
	value = "list",
	values = function()
		local list = {}
		for index = 1, SpecCount() do
			local _, name = Call(C_SpecializationInfo.GetSpecializationInfo, index)
			if name then
				list[#list + 1] = { value = index, text = name }
			end
		end
		return list
	end,
	default = 1,
	available = function()
		return SpecCount() > 1
	end,
	events = { "PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED" },
	check = function(value)
		return Call(C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) == value
	end,
})

Define({
	key = "group",
	title = L["Group"],
	value = "list",
	values = function()
		return {
			{ value = "solo", text = L["alone"] },
			{ value = "party", text = L["in a party"] },
			{ value = "raid", text = L["in a raid"] },
		}
	end,
	default = "party",
	events = { "GROUP_ROSTER_UPDATE" },
	check = function(value)
		local kind = IsInRaid() and "raid" or (IsInGroup() and "party" or "solo")
		return kind == value
	end,
})

Define({
	key = "pvp",
	title = L["PvP flag on"],
	events = { "PLAYER_FLAGS_CHANGED" },
	unitEvents = { "UNIT_FACTION" },
	check = function()
		return UnitIsPVP("player") and true or false
	end,
})

Define({
	key = "profession",
	title = L["Profession window open"],
	events = { "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "CRAFT_SHOW", "CRAFT_CLOSE" },
	check = function()
		return Conditions.state.profession
	end,
})

Define({
	key = "housing",
	title = L["At home (house or plot)"],
	available = function()
		return C_Housing ~= nil and C_Housing.IsInsideHouseOrPlot ~= nil
	end,
	events = { "HOUSE_PLOT_ENTERED", "HOUSE_PLOT_EXITED", "ZONE_CHANGED_NEW_AREA" },
	check = function()
		return Call(C_Housing and C_Housing.IsInsideHouseOrPlot) == true
	end,
})

------------------------------------------------------------------------
-- Use
------------------------------------------------------------------------

function Conditions:Get(key)
	return self.byKey[key]
end

function Conditions:IsAvailable(kind)
	if not kind.available then
		return true
	end
	local ok, result = pcall(kind.available)
	return ok and result and true or false
end

-- The kinds for the menu: those that make sense here, and the one a rule already uses.
function Conditions:MenuEntries(current)
	local entries = {}
	for _, kind in ipairs(self.types) do
		if kind.key == current or self:IsAvailable(kind) then
			entries[#entries + 1] = { value = kind.key, text = kind.title }
		end
	end
	return entries
end

function Conditions:DefaultValue(kind)
	if kind.value == "text" then
		return ""
	end
	return kind.default
end

-- Whether a condition of a rule holds now, negation applied. Unknown kinds never hold.
function Conditions:Holds(condition)
	local kind = self.byKey[condition.type]
	if not kind then
		return false
	end
	local ok, result = pcall(kind.check, condition.value)
	result = ok and result == true
	if condition.negate then
		return not result
	end
	return result
end

function Conditions:ValueText(condition)
	local kind = self.byKey[condition.type]
	if not kind or not kind.value then
		return nil
	end
	if kind.value == "text" then
		local text = ns.Trim(condition.value)
		return text ~= "" and text or nil
	end
	local ok, values = pcall(kind.values)
	if ok then
		for _, entry in ipairs(values or {}) do
			if entry.value == condition.value then
				return entry.text
			end
		end
	end
	return condition.value ~= nil and tostring(condition.value) or nil
end

-- "Mounted", "not Flying", "Zone: Orgrimmar".
function Conditions:Describe(condition)
	local kind = self.byKey[condition.type]
	local text = kind and kind.title or ("?" .. tostring(condition.type))
	local value = self:ValueText(condition)
	if value then
		text = text .. ": " .. value
	end
	if condition.negate then
		text = L["not"] .. " " .. text
	end
	return text
end

-- Every event any kind wants, for the engine to listen to.
function Conditions:Events()
	local events, unitEvents, seenE, seenU = {}, {}, {}, {}
	for _, kind in ipairs(self.types) do
		for _, event in ipairs(kind.events or {}) do
			if not seenE[event] then
				seenE[event] = true
				events[#events + 1] = event
			end
		end
		for _, event in ipairs(kind.unitEvents or {}) do
			if not seenU[event] then
				seenU[event] = true
				unitEvents[#unitEvents + 1] = event
			end
		end
	end
	return events, unitEvents
end

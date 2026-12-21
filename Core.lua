--[[
	dOutfits by Danpiel
	Puts on the game's equipment sets by itself when something happens in the game: a mount, a
	fishing pole in the hands, water, a city, a dungeon... and takes them back off. Sets that are
	not needed on the road go to the bank and come back with one click. The sets themselves are
	made by the player in the game's equipment manager or by other addons: dOutfits only uses them.
]]

local ADDON, ns = ...
_G.dOutfits = ns

local L = ns.L

local tocversion = select(4, GetBuildInfo())
ns.tocversion = tocversion
ns.isForever = (WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT)
	or (tocversion >= 16000 and tocversion < 20000)
ns.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "dev"

-- The equipment slots a set covers: head (1) to tabard (19).
ns.FIRST_SLOT, ns.LAST_SLOT = 1, 19
-- The order slots are changed in: weapons first, so a two-handed weapon and the off hand settle
-- before anything else.
ns.SLOT_ORDER = { 16, 17, 18, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 19 }

ns.ICON = "Interface\\AddOns\\dOutfits\\Media\\icon"

------------------------------------------------------------------------
-- Utilities
------------------------------------------------------------------------

function ns:Print(...)
	print("|cFF33BBFFdOutfits|r:", ...)
end

-- Errors in handlers go to the chat, each once: with the game's script errors off (the default)
-- they are silent, and a broken click would just do nothing.
local reported = {}
local function Report(err)
	local message = tostring(err)
	if not reported[message] then
		reported[message] = true
		ns:Print("|cFFFF4444" .. L["error, please report it:"] .. "|r " .. message)
	end
	return message
end
ns.Report = Report

function ns.Guard(handler)
	return function(...)
		local count, args = select("#", ...), { ... }
		xpcall(function()
			handler(unpack(args, 1, count))
		end, Report)
	end
end

-- A value the client hides from addons (12.x "secret" values) cannot be compared: nil instead.
function ns.Plain(value)
	if issecretvalue and issecretvalue(value) then
		return nil
	end
	return value
end

-- Lower case for comparing names. string.lower is only sure about ASCII, so the capitals of
-- Cyrillic and of accented Latin are folded by hand (their UTF-8 bytes, lead byte 208 or 195).
function ns.Fold(text)
	text = tostring(text or ""):lower()
	text = text:gsub("\208([\144-\159])", function(byte) -- А-П
		return "\208" .. string.char(byte:byte() + 32)
	end)
	text = text:gsub("\208([\160-\175])", function(byte) -- Р-Я
		return "\209" .. string.char(byte:byte() - 32)
	end)
	text = text:gsub("\208\129", "\209\145") -- Ё
	text = text:gsub("\195([\128-\158])", function(byte) -- À-Þ
		return "\195" .. string.char(byte:byte() + 32)
	end)
	return text
end

-- A name in quotes: "Fishing" in English, «Рыбалка» in Russian.
function ns.Quote(text)
	return string.format(L["\"%s\""], tostring(text or "?"))
end

function ns.Trim(text)
	return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function ns.CopyTable(src)
	if type(src) ~= "table" then
		return src
	end
	local dst = {}
	for k, v in pairs(src) do
		dst[k] = ns.CopyTable(v)
	end
	return dst
end

------------------------------------------------------------------------
-- Saved variables
------------------------------------------------------------------------
-- dOutfitsDB = { version, style, chars = { ["Name-Realm"] = char } }
-- style is the look the player chose ("ellesmere" or "flat"); without it Options picks
-- one itself. char holds the rules and the state of one character (see CHAR_DEFAULTS).

local DB_VERSION = 1

local CHAR_DEFAULTS = {
	enabled = true, -- rules change sets by themselves
	announce = true, -- a chat line for every change a rule makes
	bankList = true, -- the list of sets opens at the banker
	transmog = true, -- sets change the transmog outfit chosen for them (Transmog.lua)
	nextRuleID = 1,
}

-- A rule: a set and the conditions under which it is worn. Conditions all have to hold.
function ns.NewRule(char)
	local rule = {
		id = char.nextRuleID,
		enabled = true,
		setID = nil, -- the game's equipment set ID
		setName = nil, -- its name, to find the set again if the ID changes
		restore = true, -- put back what the set replaced once the conditions stop holding
		conditions = {},
	}
	char.nextRuleID = char.nextRuleID + 1
	return rule
end

local function SanitizeCondition(condition)
	if type(condition) ~= "table" or type(condition.type) ~= "string" then
		return nil
	end
	local value = condition.value
	if type(value) ~= "string" and type(value) ~= "number" then
		value = nil
	end
	return { type = condition.type, negate = condition.negate == true, value = value }
end

local function SanitizeRule(rule, char)
	if type(rule) ~= "table" then
		return nil
	end
	local clean = {
		id = tonumber(rule.id),
		enabled = rule.enabled ~= false,
		setID = tonumber(rule.setID),
		setName = type(rule.setName) == "string" and rule.setName or nil,
		restore = rule.restore ~= false,
		conditions = {},
	}
	if not clean.id or clean.id < 1 then
		clean.id = char.nextRuleID
	end
	char.nextRuleID = math.max(char.nextRuleID, clean.id + 1)
	if type(rule.conditions) == "table" then
		for _, condition in ipairs(rule.conditions) do
			local c = SanitizeCondition(condition)
			if c then
				clean.conditions[#clean.conditions + 1] = c
			end
		end
	end
	return clean
end
ns.SanitizeRule = SanitizeRule

-- The snapshot keeps what the rules replaced, slot by slot, to put it back:
-- { base = { [slot] = { guid =, link = } or { empty = true } },
--   put = { [slot] = { guid = } or { empty = true }, with rule = rule ID } }
local function SanitizeSnapshot(snapshot)
	if type(snapshot) ~= "table" or type(snapshot.base) ~= "table" or type(snapshot.put) ~= "table" then
		return nil
	end
	local clean = { base = {}, put = {} }
	local any = false
	for slot = ns.FIRST_SLOT, ns.LAST_SLOT do
		local base, put = snapshot.base[slot], snapshot.put[slot]
		if type(base) == "table" and (base.empty == true or type(base.guid) == "string") then
			clean.base[slot] = { empty = base.empty == true or nil, guid = base.guid, link = base.link }
			any = true
			if type(put) == "table" and (put.empty == true or type(put.guid) == "string") then
				clean.put[slot] = { empty = put.empty == true or nil, guid = put.guid, rule = tonumber(put.rule) }
			end
		end
	end
	return any and clean or nil
end

-- The outfits of the sets: { { setID, setName, outfitID, outfitName } }, outfitID 0 is the gear
-- itself.
local function SanitizeOutfits(outfits)
	local clean = {}
	if type(outfits) ~= "table" then
		return clean
	end
	for _, entry in ipairs(outfits) do
		if type(entry) == "table" and tonumber(entry.outfitID) and tonumber(entry.outfitID) >= 0
			and (type(entry.setName) == "string" or tonumber(entry.setID)) then
			clean[#clean + 1] = {
				setID = tonumber(entry.setID),
				setName = type(entry.setName) == "string" and entry.setName or nil,
				outfitID = tonumber(entry.outfitID),
				outfitName = type(entry.outfitName) == "string" and entry.outfitName or nil,
			}
		end
	end
	return clean
end

-- The outfit the rules put on and the one before it: { base, put, rule }.
local function SanitizeOutfitState(state)
	if type(state) ~= "table" or not tonumber(state.base) or not tonumber(state.put) then
		return nil
	end
	return { base = tonumber(state.base), put = tonumber(state.put), rule = tonumber(state.rule) }
end

local function SanitizeChar(char)
	if type(char) ~= "table" then
		char = {}
	end
	local clean = {}
	for key, default in pairs(CHAR_DEFAULTS) do
		clean[key] = (type(char[key]) == type(default)) and char[key] or default
	end
	clean.rules = {}
	local seen = {}
	if type(char.rules) == "table" then
		for _, rule in ipairs(char.rules) do
			local r = SanitizeRule(rule, clean)
			if r then
				if seen[r.id] then
					r.id = clean.nextRuleID
					clean.nextRuleID = clean.nextRuleID + 1
				end
				seen[r.id] = true
				clean.rules[#clean.rules + 1] = r
			end
		end
	end
	clean.banked = {}
	if type(char.banked) == "table" then
		for name, value in pairs(char.banked) do
			if type(name) == "string" and value then
				clean.banked[name] = true
			end
		end
	end
	clean.snapshot = SanitizeSnapshot(char.snapshot)
	clean.outfits = SanitizeOutfits(char.outfits)
	clean.outfit = SanitizeOutfitState(char.outfit)
	if type(char.panel) == "table" and type(char.panel.point) == "string" and tonumber(char.panel.x) and tonumber(char.panel.y) then
		clean.panel = { point = char.panel.point, x = tonumber(char.panel.x), y = tonumber(char.panel.y) }
	end
	return clean
end

local function CharKey()
	local name, realm = UnitFullName("player")
	if not realm or realm == "" then
		realm = GetRealmName and GetRealmName() or "?"
	end
	return (name or "?") .. "-" .. (realm or "?")
end

function ns:InitDB()
	local db = _G.dOutfitsDB
	if type(db) ~= "table" then
		db = {}
	end
	db.version = DB_VERSION
	if type(db.chars) ~= "table" then
		db.chars = {}
	end
	if db.style == "blizzard" then db.style = "flat" end
	if db.style ~= "ellesmere" and db.style ~= "flat" then
		db.style = nil
	end
	_G.dOutfitsDB = db
	self.db = db
	local key = CharKey()
	db.chars[key] = SanitizeChar(db.chars[key])
	self.char = db.chars[key]
end

------------------------------------------------------------------------
-- Slash commands and addon compartment
------------------------------------------------------------------------

-- The game reads the list of an addon's files when it starts. After an update that adds files
-- /reload still loads the old list, so the new files are missing until the game is restarted.
local function Incomplete()
	if ns.Engine and ns.Transmog and ns.Share and ns.Panel and ns.Options and ns.Ellesmere then
		return false
	end
	ns:Print(L["The addon was updated while the game was running. Restart the game to finish: /reload does not load new files."])
	return true
end
ns.Incomplete = Incomplete

local function FindSetByName(name)
	local wanted = ns.Fold(ns.Trim(name))
	for _, set in ipairs(ns.Inventory.Sets()) do
		if ns.Fold(set.name) == wanted then
			return set
		end
	end
end

local function HandleSlash(msg)
	if Incomplete() or not ns.char then
		return
	end
	local command, argument = ns.Trim(msg):match("^(%S*)%s*(.-)$")
	command = (command or ""):lower()
	if command == "" then
		ns.Panel:Toggle()
	elseif command == "config" or command == "options" or command == "rules" then
		ns.Options:Open()
	elseif command == "share" or command == "export" or command == "import" then
		ns.Options:OpenShare()
	elseif command == "on" or command == "off" then
		ns.Engine:SetEnabled(command == "on")
	elseif command == "status" then
		ns.Engine:PrintStatus()
	elseif command == "equip" or command == "bank" or command == "unbank" then
		local set = FindSetByName(argument)
		if not set then
			ns:Print(string.format(L["No equipment set called \"%s\"."], argument))
		elseif command == "equip" then
			ns.Engine:EquipSet(set.id)
		elseif command == "bank" then
			ns.Bank:Deposit(set.id)
		else
			ns.Bank:Withdraw(set.id)
		end
	else
		ns:Print(L["Commands:"])
		print("  /dof - " .. L["show the list of sets"])
		print("  /dof rules - " .. L["open the rules"])
		print("  /dof share - " .. L["copy the rules as text or paste them"])
		print("  /dof on | off - " .. L["turn the automatic changes on or off"])
		print("  /dof equip " .. L["<set>"] .. " - " .. L["put a set on"])
		print("  /dof bank " .. L["<set>"] .. " - " .. L["put a set into the open bank"])
		print("  /dof unbank " .. L["<set>"] .. " - " .. L["take a set out of the open bank"])
		print("  /dof status - " .. L["which rules hold now"])
	end
end

SLASH_DOUTFITS1 = "/dof"
SLASH_DOUTFITS2 = "/doutfits"
SlashCmdList.DOUTFITS = ns.Guard(HandleSlash)

function dOutfits_OnAddonCompartmentClick(_, button)
	if Incomplete() or not ns.char then
		return
	end
	if button == "RightButton" then
		ns.Options:Open()
	else
		ns.Panel:Toggle()
	end
end

function dOutfits_OnAddonCompartmentEnter(_, menuButtonFrame)
	GameTooltip:SetOwner(menuButtonFrame, "ANCHOR_LEFT")
	GameTooltip:SetText("dOutfits")
	GameTooltip:AddLine(L["Click: the list of sets"], 1, 1, 1)
	GameTooltip:AddLine(L["Right click: rules"], 1, 1, 1)
	GameTooltip:Show()
end

function dOutfits_OnAddonCompartmentLeave()
	GameTooltip:Hide()
end

------------------------------------------------------------------------
-- Startup
------------------------------------------------------------------------

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(_, event, name)
	if event == "ADDON_LOADED" then
		if name == ADDON and not Incomplete() then
			ns.Options:Init()
		end
	elseif event == "PLAYER_LOGIN" then
		if Incomplete() then
			return
		end
		ns:InitDB()
		ns.Inventory:Init()
		ns.Transmog:Init()
		ns.Engine:Init()
		ns.Panel:Init()
		-- Every addon is loaded by now, EllesmereUI included if it is installed.
		ns.Ellesmere:Init()
	end
end)

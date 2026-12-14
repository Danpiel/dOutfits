-- Transmog outfits that go with the sets. A set can have one of the outfits the player made at
-- the transmogrifier (or "your own gear", no transmog): when the set goes on, the outfit goes on
-- too. The choice belongs to the set, so every rule with that set shares it, and so do the list of
-- sets and the game's equipment manager. When a rule stops holding, the outfit worn before it comes
-- back (Engine.lua keeps that in char.outfit, the way it keeps the items).
--
-- The game shows an outfit through C_TransmogOutfitInfo (WoW Forever 1.60 and Retail 12.x), the
-- same call its spellbook and /outfit use. A change is a spell with a short cooldown, so a change
-- that does not come through is tried again a few times. If the game ever refuses it to addons
-- (ADDON_ACTION_BLOCKED), sets stop changing the transmog until the next /reload.

local ADDON, ns = ...
local L = ns.L

local Transmog = {}
ns.Transmog = Transmog

local Inventory = ns.Inventory
local Guard = ns.Guard

Transmog.GEAR = 0 -- the outfit ID the game reports when no outfit is shown: the gear itself
Transmog.KEEP = -1 -- in the menu: this set leaves the transmog alone

local RETRY_EVERY, RETRY_LIMIT = 2, 5

------------------------------------------------------------------------
-- The game's outfits
------------------------------------------------------------------------

local function API()
	return C_TransmogOutfitInfo
end

-- True when outfits can be changed: the game has them, transmog is on, and the game has not
-- refused the change to addons.
function Transmog:IsAvailable()
	local api = API()
	if self.blocked or not api or not api.ChangeDisplayedOutfit or not api.GetOutfitsInfo then
		return false
	end
	if api.IsTransmogEnabled then
		local ok, enabled = pcall(api.IsTransmogEnabled)
		if ok and enabled == false then
			return false
		end
	end
	return true
end

-- The outfits the player made, in the game's order: { id, name, icon, disabled }. Trial of Style
-- outfits are left out: they only exist during the event.
function Transmog:Outfits()
	local list = {}
	local api = API()
	if not api or not api.GetOutfitsInfo then
		return list
	end
	local ok, infos = pcall(api.GetOutfitsInfo)
	if not ok or type(infos) ~= "table" then
		return list
	end
	for _, info in ipairs(infos) do
		if type(info) == "table" and info.outfitID and not info.isEventOutfit then
			list[#list + 1] = {
				id = info.outfitID,
				name = info.name or tostring(info.outfitID),
				icon = info.icon,
				disabled = info.isDisabled and true or false,
			}
		end
	end
	return list
end

local function OutfitInfo(outfitID)
	local api = API()
	if api and api.GetOutfitInfo and outfitID then
		local ok, info = pcall(api.GetOutfitInfo, outfitID)
		if ok and type(info) == "table" then
			return info
		end
	end
end

local function OutfitInfoByName(name)
	local api = API()
	if api and api.GetOutfitInfoByName and name then
		local ok, info = pcall(api.GetOutfitInfoByName, name)
		if ok and type(info) == "table" then
			return info
		end
	end
end

function Transmog:Name(outfitID)
	if outfitID == self.GEAR then
		return L["your own gear"]
	end
	local info = OutfitInfo(outfitID)
	return info and info.name or nil
end

-- For the chat: the outfit's name in quotes, or "your own gear".
function Transmog:Label(outfitID)
	if outfitID == self.GEAR then
		return L["your own gear"]
	end
	return ns.Quote(self:Name(outfitID) or "?")
end

-- The outfit shown now (GEAR when none).
function Transmog:Active()
	local api = API()
	if api and api.GetActiveOutfitID then
		local ok, outfitID = pcall(api.GetActiveOutfitID)
		if ok and type(outfitID) == "number" then
			return outfitID
		end
	end
	return self.GEAR
end

------------------------------------------------------------------------
-- The outfit of a set
------------------------------------------------------------------------
-- char.outfits = { { setID, setName, outfitID, outfitName }, ... }. A set is found by its name
-- first, as the rules find theirs: a set deleted and made again gets a new ID. An outfit is found
-- by its ID, then by its name.

local function Entry(setID)
	local outfits = ns.char and ns.char.outfits
	if not outfits or not setID then
		return nil
	end
	local name = Inventory.SetName(setID)
	if name then
		for index, entry in ipairs(outfits) do
			if entry.setName == name then
				entry.setID = setID
				return entry, index
			end
		end
	end
	for index, entry in ipairs(outfits) do
		if entry.setID == setID then
			entry.setName = name or entry.setName
			return entry, index
		end
	end
end

-- The outfit chosen for a set, or nil when the set leaves the transmog alone (or its outfit is
-- gone).
function Transmog:ForSet(setID)
	local entry = Entry(setID)
	if not entry then
		return nil
	end
	if entry.outfitID == self.GEAR then
		return self.GEAR
	end
	local info = OutfitInfo(entry.outfitID)
	if info then
		entry.outfitName = info.name -- renamed at the transmogrifier
		return entry.outfitID
	end
	info = OutfitInfoByName(entry.outfitName)
	if info and info.outfitID then
		entry.outfitID = info.outfitID
		return info.outfitID
	end
	return nil
end

-- The choice in the menu: an outfit ID, GEAR or KEEP.
function Transmog:Choice(setID)
	local entry = Entry(setID)
	return entry and entry.outfitID or self.KEEP
end

function Transmog:SetForSet(setID, outfitID)
	if not setID or not ns.char then
		return
	end
	local entry, index = Entry(setID)
	if outfitID == nil or outfitID == self.KEEP then
		if index then
			table.remove(ns.char.outfits, index)
		end
		return
	end
	if not entry then
		entry = {}
		table.insert(ns.char.outfits, entry)
	end
	entry.setID, entry.setName = setID, Inventory.SetName(setID)
	entry.outfitID, entry.outfitName = outfitID, outfitID ~= self.GEAR and self:Name(outfitID) or nil
end

-- The entries of the menu in the rule editor.
function Transmog:MenuEntries()
	local entries = { { text = L["no change"], value = self.KEEP } }
	if not self:IsAvailable() then
		entries[2] = { text = self.blocked and L["the game does not let addons change it"] or L["transmog is not available"],
			value = -2, disabled = true }
		return entries
	end
	entries[2] = { text = L["your own gear (no transmog)"], value = self.GEAR }
	for _, outfit in ipairs(self:Outfits()) do
		entries[#entries + 1] = { text = outfit.name, value = outfit.id, disabled = outfit.disabled }
	end
	if #entries == 2 then
		entries[3] = { text = L["no outfits yet: make them at the transmogrifier"], value = -2, disabled = true }
	end
	return entries
end

------------------------------------------------------------------------
-- Changing
------------------------------------------------------------------------

-- Asks the game for an outfit (GEAR: the gear itself). False when it cannot be asked now.
function Transmog:Change(outfitID)
	local api = API()
	if not self:IsAvailable() or InCombatLockdown() then
		return false
	end
	local enum = Enum and Enum.TransmogSituationTrigger
	local trigger = enum and enum.Manual or 1
	local ok
	if outfitID == self.GEAR then
		if not api.ClearDisplayedOutfit then
			return false
		end
		ok = pcall(api.ClearDisplayedOutfit, trigger, false)
	else
		-- allowRemoveOutfit false: asking for the outfit already shown keeps it on.
		ok = pcall(api.ChangeDisplayedOutfit, outfitID, trigger, false, false)
	end
	return ok
end

-- The outfit to show: asked for now and again every few seconds until the game shows it (the
-- change has a cooldown and does not happen in combat).
function Transmog:Want(outfitID)
	if outfitID == nil or self:Active() == outfitID then
		self:Cancel()
		return
	end
	self.wanted, self.tries, self.nextTry = outfitID, 0, 0
	self:Tick()
end

-- Stops asking for an outfit that has not come yet.
function Transmog:Cancel()
	self.wanted = nil
end

function Transmog:Tick()
	local wanted = self.wanted
	if wanted == nil then
		return
	end
	if self:Active() == wanted or not self:IsAvailable() then
		self.wanted = nil
		return
	end
	if InCombatLockdown() or UnitIsDeadOrGhost("player") or GetTime() < self.nextTry then
		return
	end
	if self.tries >= RETRY_LIMIT then
		self.wanted = nil
		if ns.char and ns.char.announce then
			ns:Print(string.format(L["The transmog did not change to %s."], self:Label(wanted)))
		end
		return
	end
	self.tries, self.nextTry = self.tries + 1, GetTime() + RETRY_EVERY
	self:Change(wanted)
end

-- A set the player put on: its outfit goes on with it.
function Transmog:OnSetEquipped(setID)
	if ns.char and ns.char.transmog then
		self:Want(self:ForSet(setID))
	end
end

------------------------------------------------------------------------
-- Startup
------------------------------------------------------------------------

function Transmog:OnBlocked(addon, func)
	if addon ~= ADDON or not tostring(func or ""):find("Outfit", 1, true) or self.blocked then
		return
	end
	self.blocked, self.wanted = true, nil
	ns:Print(L["The game does not let addons change the transmog outfit, so sets leave it alone until the next /reload."])
	if ns.Options then
		ns.Options:Refresh()
	end
end

function Transmog:Init()
	local frame = CreateFrame("Frame")
	for _, event in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "TRANSMOG_OUTFITS_CHANGED" }) do
		pcall(frame.RegisterEvent, frame, event)
	end
	frame:SetScript("OnEvent", Guard(function(_, event, ...)
		if event == "TRANSMOG_OUTFITS_CHANGED" then
			if ns.Options then
				ns.Options:Refresh()
			end
		else
			Transmog:OnBlocked(...)
		end
	end))
	self.frame = frame
end

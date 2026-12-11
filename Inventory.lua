-- Where things are: the game's equipment sets, the items of a set, the bags, the bank and the
-- items worn. Items are followed by their GUID, which stays the same wherever the item moves.

local _, ns = ...

local Inventory = {}
ns.Inventory = Inventory

-- C_EquipmentSet.GetItemLocations: these values instead of a location.
local LOCATION_MISSING = _G.EQUIPMENT_SET_ITEM_MISSING or -1
local LOCATION_EMPTY = _G.EQUIPMENT_SET_EMPTY_SLOT or 0
local LOCATION_IGNORED = _G.EQUIPMENT_SET_IGNORED_SLOT or 1

-- The flags of a location (ITEM_INVENTORY_LOCATION_* of the game's constants).
local FLAG_PLAYER = _G.ITEM_INVENTORY_LOCATION_PLAYER or 0x00100000
local FLAG_BAGS = _G.ITEM_INVENTORY_LOCATION_BAGS or 0x00200000
local FLAG_BANK = _G.ITEM_INVENTORY_LOCATION_BANK or 0x00400000
local BAG_SHIFT = 2 ^ (_G.ITEM_INVENTORY_BAG_BIT_OFFSET or 8)

local WEAPON_CLASS = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
local FISHING_POLE = (Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole) or 20

Inventory.bankOpen = false

function Inventory:Init()
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("BANKFRAME_OPENED")
	frame:RegisterEvent("BANKFRAME_CLOSED")
	frame:SetScript("OnEvent", ns.Guard(function(_, event)
		Inventory.bankOpen = (event == "BANKFRAME_OPENED")
		if ns.Panel then
			ns.Panel:OnBank(Inventory.bankOpen)
		end
	end))
end

------------------------------------------------------------------------
-- Containers
------------------------------------------------------------------------

local function NumSlots(bag)
	return (C_Container.GetContainerNumSlots(bag)) or 0
end

-- The bags the character carries that take any item: the backpack and the bag slots. The reagent
-- bag and the keyring take no gear.
function Inventory.BagIDs()
	local ids = { _G.BACKPACK_CONTAINER or 0 }
	for bag = 1, _G.NUM_BAG_SLOTS or 4 do
		ids[#ids + 1] = bag
	end
	return ids
end

-- The containers of the character's bank: the tabs bought, else the old bank and its bags. The
-- warband bank is left out: gear there is often kept for another character.
function Inventory.BankBagIDs()
	local ids = {}
	if C_Bank and C_Bank.FetchPurchasedBankTabIDs and Enum and Enum.BankType then
		local ok, tabs = pcall(C_Bank.FetchPurchasedBankTabIDs, Enum.BankType.Character)
		if ok and type(tabs) == "table" then
			for _, id in ipairs(tabs) do
				ids[#ids + 1] = id
			end
		end
		if #ids > 0 then
			return ids
		end
	end
	local index = Enum and Enum.BagIndex
	if index and index.CharacterBankTab_1 then
		for i = 1, 6 do
			if index["CharacterBankTab_" .. i] then
				ids[#ids + 1] = index["CharacterBankTab_" .. i]
			end
		end
		return ids
	end
	ids[1] = _G.BANK_CONTAINER or -1
	local last = _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS or _G.NUM_BAG_SLOTS or 4
	for bag = last + 1, last + (_G.NUM_BANKBAGSLOTS or 7) do
		ids[#ids + 1] = bag
	end
	return ids
end

function Inventory.IsBankBag(bag)
	for _, id in ipairs(Inventory.BankBagIDs()) do
		if id == bag then
			return true
		end
	end
	return false
end

-- A bag that takes gear: no profession bag (its family is not 0).
local function TakesGear(bag)
	local _, family = C_Container.GetContainerNumFreeSlots(bag)
	return family == nil or family == 0
end

local function SlotInfo(bag, slot)
	return C_Container.GetContainerItemInfo(bag, slot)
end

function Inventory.IsBagSlotLocked(bag, slot)
	local info = SlotInfo(bag, slot)
	return info and info.isLocked and true or false
end

-- The first empty slot of the given bags that takes gear, or nil.
function Inventory.FreeSlot(bags)
	for _, bag in ipairs(bags) do
		if TakesGear(bag) then
			for slot = 1, NumSlots(bag) do
				if not SlotInfo(bag, slot) then
					return bag, slot
				end
			end
		end
	end
end

function Inventory.CountFree(bags)
	local count = 0
	for _, bag in ipairs(bags) do
		if TakesGear(bag) then
			for slot = 1, NumSlots(bag) do
				if not SlotInfo(bag, slot) then
					count = count + 1
				end
			end
		end
	end
	return count
end

------------------------------------------------------------------------
-- Items
------------------------------------------------------------------------

local function GUIDAt(location)
	if not location then
		return nil
	end
	local ok, exists = pcall(C_Item.DoesItemExist, location)
	if not ok or not exists then
		return nil
	end
	local ok2, guid = pcall(C_Item.GetItemGUID, location)
	if ok2 then
		return ns.Plain(guid)
	end
end

function Inventory.EquippedGUID(slot)
	return GUIDAt(ItemLocation:CreateFromEquipmentSlot(slot))
end

function Inventory.BagGUID(bag, slot)
	return GUIDAt(ItemLocation:CreateFromBagAndSlot(bag, slot))
end

function Inventory.IsSlotEmpty(slot)
	return GetInventoryItemID("player", slot) == nil
end

function Inventory.IsSlotLocked(slot)
	return IsInventoryItemLocked(slot) and true or false
end

-- Where an item is: "equip", slot / "bag", bag, slot / "bank", bag, slot, or nil. The bank is
-- searched only while it is open.
function Inventory.Find(guid)
	if not guid then
		return nil
	end
	for slot = ns.FIRST_SLOT, ns.LAST_SLOT do
		if Inventory.EquippedGUID(slot) == guid then
			return "equip", slot
		end
	end
	for _, bag in ipairs(Inventory.BagIDs()) do
		for slot = 1, NumSlots(bag) do
			if Inventory.BagGUID(bag, slot) == guid then
				return "bag", bag, slot
			end
		end
	end
	if Inventory.bankOpen then
		for _, bag in ipairs(Inventory.BankBagIDs()) do
			for slot = 1, NumSlots(bag) do
				if Inventory.BagGUID(bag, slot) == guid then
					return "bank", bag, slot
				end
			end
		end
	end
	return nil
end

-- Any item worn or in the bags (or the open bank) that waits for the server.
function Inventory.AnyLocked()
	for slot = ns.FIRST_SLOT, ns.LAST_SLOT do
		if IsInventoryItemLocked(slot) then
			return true
		end
	end
	local bags = Inventory.BagIDs()
	if Inventory.bankOpen then
		for _, bag in ipairs(Inventory.BankBagIDs()) do
			bags[#bags + 1] = bag
		end
	end
	for _, bag in ipairs(bags) do
		for slot = 1, NumSlots(bag) do
			local info = SlotInfo(bag, slot)
			if info and info.isLocked then
				return true
			end
		end
	end
	return false
end

function Inventory.ItemIDOfGUID(guid)
	if guid and C_Item.GetItemIDByGUID then
		local ok, id = pcall(C_Item.GetItemIDByGUID, guid)
		if ok then
			return ns.Plain(id)
		end
	end
end

function Inventory.LinkOfGUID(guid)
	if guid and C_Item.GetItemLinkByGUID then
		local ok, link = pcall(C_Item.GetItemLinkByGUID, guid)
		if ok then
			return ns.Plain(link)
		end
	end
end

function Inventory.IsTwoHanded(itemID)
	if not itemID then
		return false
	end
	local _, _, _, equipLoc = C_Item.GetItemInfoInstant(itemID)
	return equipLoc == "INVTYPE_2HWEAPON"
end

function Inventory.IsFishingPole(itemID)
	if not itemID then
		return false
	end
	local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
	return classID == WEAPON_CLASS and subClassID == FISHING_POLE
end

------------------------------------------------------------------------
-- Equipment sets
------------------------------------------------------------------------

-- A location of C_EquipmentSet.GetItemLocations: { player =, bags =, bank =, bag =, slot = }, or
-- nil for the values that are not a place.
function Inventory.Decode(location)
	if type(location) ~= "number" or location < FLAG_PLAYER then
		return nil
	end
	local isPlayer = math.floor(location / FLAG_PLAYER) % 2 == 1
	local isBags = math.floor(location / FLAG_BAGS) % 2 == 1
	local isBank = math.floor(location / FLAG_BANK) % 2 == 1
	local rest = location % FLAG_PLAYER
	if isBags then
		local bag = math.floor(rest / BAG_SHIFT)
		local slot = rest % BAG_SHIFT
		if isBank then
			bag = bag + (_G.ITEM_INVENTORY_BANK_BAG_OFFSET or _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS or _G.NUM_BAG_SLOTS or 4)
		end
		return { player = isPlayer, bags = true, bank = isBank, bag = bag, slot = slot }
	end
	if isBank then
		return { bank = true, slot = rest }
	end
	return { player = true, slot = rest }
end

-- The sets of the character, in the game's order: { id, name, icon, equipped }.
function Inventory.Sets()
	local sets = {}
	if not (C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs) then
		return sets
	end
	for _, id in ipairs(C_EquipmentSet.GetEquipmentSetIDs() or {}) do
		local name, icon, setID, isEquipped = C_EquipmentSet.GetEquipmentSetInfo(id)
		if name then
			sets[#sets + 1] = { id = setID or id, name = name, icon = icon, equipped = isEquipped and true or false }
		end
	end
	return sets
end

function Inventory.SetName(setID)
	if setID and C_EquipmentSet then
		local name = C_EquipmentSet.GetEquipmentSetInfo(setID)
		return name
	end
end

function Inventory.SetIcon(setID)
	if setID and C_EquipmentSet then
		local _, icon = C_EquipmentSet.GetEquipmentSetInfo(setID)
		return icon
	end
end

-- The items of a set, by slot; ignored slots are left out. Each entry:
--   { state = "empty" }                            the set wants the slot empty
--   { state = "missing", itemID }                  the game cannot find the item
--   { state = "item", itemID, guid, where, bag, slot }
-- where is "equip" (slot is the equipment slot it is worn in), "bag" or "bank". guid is nil for
-- an item in the closed bank.
function Inventory.SetItems(setID)
	local items = {}
	if not setID then
		return items
	end
	local locations = C_EquipmentSet.GetItemLocations(setID) or {}
	local itemIDs = C_EquipmentSet.GetItemIDs(setID) or {}
	local ignored = C_EquipmentSet.GetIgnoredSlots and C_EquipmentSet.GetIgnoredSlots(setID) or {}
	for slot = ns.FIRST_SLOT, ns.LAST_SLOT do
		local location = locations[slot]
		if not ignored[slot] and location ~= nil and location ~= LOCATION_IGNORED then
			local itemID = itemIDs[slot]
			if location == LOCATION_EMPTY then
				items[slot] = { state = "empty" }
			elseif location == LOCATION_MISSING then
				items[slot] = { state = "missing", itemID = itemID }
			else
				local data = Inventory.Decode(location)
				local entry = { state = "missing", itemID = itemID }
				if data and data.bags then
					entry.state = "item"
					entry.where = data.bank and "bank" or "bag"
					entry.bag, entry.slot = data.bag, data.slot
					if not data.bank or Inventory.bankOpen then
						entry.guid = Inventory.BagGUID(data.bag, data.slot)
					end
				elseif data and data.bank then
					entry.state, entry.where = "item", "bank"
				elseif data then
					entry.state, entry.where, entry.slot = "item", "equip", data.slot
					entry.guid = Inventory.EquippedGUID(data.slot)
				end
				if entry.state == "item" and entry.where ~= "bank" and not entry.guid then
					entry.state = "missing"
				end
				items[slot] = entry
			end
		end
	end
	return items
end

-- Counts for the list: how many items a set has and where they are.
function Inventory.SetCounts(setID)
	local counts = { total = 0, equip = 0, bag = 0, bank = 0, missing = 0 }
	for _, entry in pairs(Inventory.SetItems(setID)) do
		if entry.state == "item" then
			counts.total = counts.total + 1
			counts[entry.where] = counts[entry.where] + 1
		elseif entry.state == "missing" then
			counts.total = counts.total + 1
			counts.missing = counts.missing + 1
		end
	end
	return counts
end

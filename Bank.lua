-- Sets in the bank. "To the bank" moves the items of a set from the bags into the character's
-- bank, "Take" moves them back into the bags. Both work only while the bank is open. Items worn
-- stay on, and so do items another set needs that is not in the bank (a trinket two sets share):
-- with Shift held they go too. A set put away is remembered by name, so the list can tell.

local _, ns = ...
local L = ns.L

local Bank = {}
ns.Bank = Bank

local Inventory = ns.Inventory
local Queue = ns.Queue

function Bank:IsBanked(name)
	return ns.char and name and ns.char.banked[name] == true or false
end

local function Check(name)
	if not Inventory.bankOpen then
		ns:Print(L["Open your bank first: talk to a banker."])
		return false
	end
	if InCombatLockdown() then
		ns:Print(L["Not in combat."])
		return false
	end
	if Queue:IsBusy() then
		ns:Print(L["Still moving items, a moment please."])
		return false
	end
	if not name then
		ns:Print(L["That set is gone."])
		return false
	end
	return true
end

-- The items other sets need that stay with the character: the sets not put into the bank.
local function KeptByOthers(setID)
	local kept = {}
	for _, set in ipairs(Inventory.Sets()) do
		if set.id ~= setID and not Bank:IsBanked(set.name) then
			for _, item in pairs(Inventory.SetItems(set.id)) do
				if item.guid and not kept[item.guid] then
					kept[item.guid] = set.name
				end
			end
		end
	end
	return kept
end

local function Summary(job)
	local moved, failures = 0, {}
	for _, result in ipairs(job.results) do
		if result.ok then
			moved = moved + 1
		else
			local reason = result.reason or "?"
			failures[reason] = (failures[reason] or 0) + 1
		end
	end
	return moved, failures
end

local function PrintFailures(failures)
	for reason, count in pairs(failures) do
		ns:Print(string.format(L["%d item(s) not moved: %s."], count, Queue.REASONS[reason] or reason))
	end
end

-- Puts the set's items from the bags into the bank. all: also the items other sets need.
function Bank:Deposit(setID, all)
	local name = Inventory.SetName(setID)
	if not Check(name) then
		return
	end
	local kept = all and {} or KeptByOthers(setID)
	local actions, worn, shared, seen = {}, 0, {}, {}
	for _, item in pairs(Inventory.SetItems(setID)) do
		if item.state == "item" and item.guid and not seen[item.guid] then
			seen[item.guid] = true
			if item.where == "equip" then
				worn = worn + 1
			elseif item.where == "bag" then
				if kept[item.guid] then
					shared[kept[item.guid]] = (shared[kept[item.guid]] or 0) + 1
				else
					actions[#actions + 1] = { kind = "move", guid = item.guid, to = "bank" }
				end
			end
		end
	end
	if worn > 0 then
		ns:Print(string.format(L["%s: %d item(s) are worn and stay on. Put another set on first to bank them too."], ns.Quote(name), worn))
	end
	for other, count in pairs(shared) do
		ns:Print(string.format(L["%s: %d item(s) stay in the bags for the set %s (Shift-click to bank them anyway)."], ns.Quote(name), count, ns.Quote(other)))
	end
	if #actions == 0 then
		if worn == 0 and next(shared) == nil then
			ns.char.banked[name] = true
			ns:Print(string.format(L["%s: nothing to put away, it is in the bank."], ns.Quote(name)))
			self:Refresh()
		end
		return
	end
	Queue:Start(actions, {
		owner = "bank",
		onFinish = function(job)
			local moved, failures = Summary(job)
			if moved > 0 then
				ns.char.banked[name] = true
				ns:Print(string.format(L["%s: %d item(s) put into the bank."], ns.Quote(name), moved))
			end
			PrintFailures(failures)
			Bank:Refresh()
		end,
	})
end

-- Takes the set's items from the bank into the bags.
function Bank:Withdraw(setID)
	local name = Inventory.SetName(setID)
	if not Check(name) then
		return
	end
	local actions, seen = {}, {}
	for _, item in pairs(Inventory.SetItems(setID)) do
		if item.state == "item" and item.where == "bank" and item.guid and not seen[item.guid] then
			seen[item.guid] = true
			actions[#actions + 1] = { kind = "move", guid = item.guid, to = "bags" }
		end
	end
	if #actions == 0 then
		ns.char.banked[name] = nil
		ns:Print(string.format(L["%s: nothing in the bank."], ns.Quote(name)))
		self:Refresh()
		return
	end
	local free = Inventory.CountFree(Inventory.BagIDs())
	if free < #actions then
		ns:Print(string.format(L["%s needs %d free bag slots, you have %d: what fits comes out."], ns.Quote(name), #actions, free))
	end
	Queue:Start(actions, {
		owner = "bank",
		onFinish = function(job)
			local moved, failures = Summary(job)
			if next(failures) == nil then
				ns.char.banked[name] = nil
			end
			if moved > 0 then
				ns:Print(string.format(L["%s: %d item(s) taken from the bank."], ns.Quote(name), moved))
			end
			PrintFailures(failures)
			Bank:Refresh()
		end,
	})
end

function Bank:Refresh()
	if ns.Panel then
		ns.Panel:Refresh()
	end
end

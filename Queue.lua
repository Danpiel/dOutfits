-- Moves items one at a time, the way the game's own equipment manager does: pick an item up with
-- the cursor and put it down where it goes, then wait until the server has moved it (the item is
-- locked until then) before the next one. Items are followed by GUID and looked up again right
-- before each move, so earlier moves of the same run cannot confuse later ones.
--
-- An action is one of
--   { kind = "equip", guid, slot }     put an item into an equipment slot
--   { kind = "unequip", slot }         take off what the slot holds, into the bags
--   { kind = "move", guid, to }        "bank" or "bags", while the bank is open
-- and may carry before(action) (runs right before the move) and after(action, ok, reason).

local _, ns = ...
local L = ns.L

local Queue = {}
ns.Queue = Queue

local Inventory = ns.Inventory

local STEP = 0.1 -- seconds between checks
local SETTLE = 0.15 -- a move is not checked before this
local TIMEOUT = 3 -- a move the server has not finished by then is checked anyway
local WAIT_LIMIT = 45 -- an action that waits longer (a long cast) is given up
local TRIES = 2

Queue.actions = nil

local function CursorFree()
	return not CursorHasItem() and not (GetCursorInfo and GetCursorInfo())
end

local function CanGoInSlot(slot)
	if C_PaperDollInfo and C_PaperDollInfo.CursorCanGoInSlot then
		return C_PaperDollInfo.CursorCanGoInSlot(slot)
	end
	return true
end

-- Whatever is left on the cursor goes back where it came from.
local function Drop()
	if CursorHasItem() then
		ClearCursor()
	end
end

------------------------------------------------------------------------
-- Actions. Each returns "done" (nothing to do), "sent" (moved, to be checked), "wait" (try again
-- later) or "fail" with a reason.
------------------------------------------------------------------------

local Run, Check = {}, {}

function Run.equip(action)
	local slot = action.slot
	if Inventory.EquippedGUID(slot) == action.guid then
		return "done"
	end
	local where, a, b = Inventory.Find(action.guid)
	if not where then
		return "fail", "missing"
	end
	if Inventory.IsSlotLocked(slot) then
		return "wait"
	end
	if where == "equip" then
		if Inventory.IsSlotLocked(a) then
			return "wait"
		end
		if action.before then
			action.before(action)
		end
		ClearCursor()
		PickupInventoryItem(a)
	else
		if Inventory.IsBagSlotLocked(a, b) then
			return "wait"
		end
		if action.before then
			action.before(action)
		end
		ClearCursor()
		C_Container.PickupContainerItem(a, b)
	end
	if not CursorHasItem() then
		Drop()
		return "wait"
	end
	if not CanGoInSlot(slot) then
		Drop()
		return "fail", "slot"
	end
	PickupInventoryItem(slot)
	if CursorHasItem() then
		-- The game asks first (an item that binds when worn): that is the player's decision.
		Drop()
		return "fail", "bind"
	end
	return "sent"
end

function Check.equip(action)
	return Inventory.EquippedGUID(action.slot) == action.guid
end

function Run.unequip(action)
	local slot = action.slot
	if Inventory.IsSlotEmpty(slot) then
		return "done"
	end
	if Inventory.IsSlotLocked(slot) then
		return "wait"
	end
	local bag, bagSlot = Inventory.FreeSlot(Inventory.BagIDs())
	if not bag then
		return "fail", "bagsfull"
	end
	if action.before then
		action.before(action)
	end
	ClearCursor()
	PickupInventoryItem(slot)
	if not CursorHasItem() then
		Drop()
		return "wait"
	end
	C_Container.PickupContainerItem(bag, bagSlot)
	if CursorHasItem() then
		Drop()
		return "fail", "bagsfull"
	end
	return "sent"
end

function Check.unequip(action)
	return Inventory.IsSlotEmpty(action.slot)
end

function Run.move(action)
	if not Inventory.bankOpen then
		return "fail", "bankclosed"
	end
	local where, bag, slot = Inventory.Find(action.guid)
	if not where then
		return "fail", "missing"
	end
	if (action.to == "bank" and where == "bank") or (action.to == "bags" and where == "bag") then
		return "done"
	end
	if where == "equip" then
		return "fail", "equipped"
	end
	if Inventory.IsBagSlotLocked(bag, slot) then
		return "wait"
	end
	local toBank = action.to == "bank"
	local freeBag, freeSlot = Inventory.FreeSlot(toBank and Inventory.BankBagIDs() or Inventory.BagIDs())
	if not freeBag then
		return "fail", toBank and "bankfull" or "bagsfull"
	end
	if action.before then
		action.before(action)
	end
	ClearCursor()
	C_Container.PickupContainerItem(bag, slot)
	if not CursorHasItem() then
		Drop()
		return "wait"
	end
	C_Container.PickupContainerItem(freeBag, freeSlot)
	if CursorHasItem() then
		Drop()
		return "fail", "nomove"
	end
	return "sent"
end

function Check.move(action)
	local where = Inventory.Find(action.guid)
	if action.to == "bank" then
		return where == "bank"
	end
	return where == "bag"
end

Queue.REASONS = {
	missing = L["the item is not in the bags"],
	slot = L["it does not fit that slot"],
	bind = L["it binds when worn: put it on yourself once"],
	bagsfull = L["the bags are full"],
	bankfull = L["the bank is full"],
	bankclosed = L["the bank is closed"],
	equipped = L["it is worn"],
	nomove = L["the game did not move it"],
	timeout = L["the game did not finish in time"],
	combat = L["combat started"],
	dead = L["you are dead"],
	stopped = L["stopped"],
}

------------------------------------------------------------------------
-- Running
------------------------------------------------------------------------

local frame = CreateFrame("Frame")
frame:Hide()
Queue.frame = frame

function Queue:IsBusy()
	return self.actions ~= nil
end

-- Runs a list of actions. job = { owner = name, onFinish = function(job) }; job.results gets one
-- { action, ok, reason } per action, job.aborted the reason when the whole run stopped.
function Queue:Start(actions, job)
	if self.actions then
		self:Stop("stopped")
	end
	job = job or {}
	job.results = {}
	self.actions, self.index, self.job = actions, 1, job
	self.sentAt, self.waitingSince, self.tries = nil, nil, 0
	self.elapsed = STEP
	frame:Show()
	self:Step()
end

local function Finish(self, aborted)
	local job = self.job
	self.actions, self.job = nil, nil
	frame:Hide()
	Drop()
	if job then
		job.aborted = aborted
		if job.onFinish then
			job.onFinish(job)
		end
	end
end

local function Result(self, action, ok, reason)
	self.job.results[#self.job.results + 1] = { action = action, ok = ok, reason = reason }
	if action.after then
		action.after(action, ok, reason)
	end
	self.index = self.index + 1
	self.sentAt, self.waitingSince, self.tries = nil, nil, 0
end

-- Stops the run; the actions not done yet are reported as failed with the reason. A move already
-- made counts if the item is where it was sent.
function Queue:Stop(reason)
	if not self.actions then
		return
	end
	for i = self.index, #self.actions do
		local action = self.actions[i]
		local ok = i == self.index and self.sentAt ~= nil and Check[action.kind](action)
		self.job.results[#self.job.results + 1] = { action = action, ok = ok, reason = not ok and reason or nil }
		if action.after then
			action.after(action, ok, not ok and reason or nil)
		end
	end
	Finish(self, reason)
end

function Queue:Step()
	if not self.actions then
		frame:Hide()
		return
	end
	if InCombatLockdown() then
		self:Stop("combat")
		return
	end
	if UnitIsDeadOrGhost("player") then
		self:Stop("dead")
		return
	end
	local action = self.actions[self.index]
	if not action then
		Finish(self)
		return
	end
	local now = GetTime()

	-- A move was made: wait until the server has done it, then check it.
	if self.sentAt then
		if now - self.sentAt < SETTLE or (Inventory.AnyLocked() and now - self.sentAt < TIMEOUT) then
			return
		end
		if Check[action.kind](action) then
			Result(self, action, true)
		elseif self.tries < TRIES then
			self.sentAt = nil -- try again
		else
			Result(self, action, false, "timeout")
		end
		return
	end

	-- Nothing moves while the player casts (fishing among others) or holds something.
	if UnitCastingInfo("player") or UnitChannelInfo("player") or not CursorFree() then
		self.waitingSince = self.waitingSince or now
		if now - self.waitingSince > WAIT_LIMIT then
			Result(self, action, false, "timeout")
		end
		return
	end

	local status, reason = Run[action.kind](action)
	if status == "done" then
		Result(self, action, true)
	elseif status == "sent" then
		self.sentAt = now
		self.tries = self.tries + 1
	elseif status == "fail" then
		Result(self, action, false, reason)
	else
		self.waitingSince = self.waitingSince or now
		if now - self.waitingSince > WAIT_LIMIT then
			Result(self, action, false, "timeout")
		end
	end
end

frame:SetScript("OnUpdate", function(_, elapsed)
	Queue.elapsed = (Queue.elapsed or 0) + elapsed
	if Queue.elapsed < STEP then
		return
	end
	Queue.elapsed = 0
	xpcall(function()
		Queue:Step()
	end, function(err)
		Queue.actions, Queue.job = nil, nil
		frame:Hide()
		return ns.Report(err)
	end)
end)

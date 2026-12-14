-- The rules at work. Twice a second, and right after the events the conditions name, the engine
-- looks which rules hold. When that changes it works out what to wear, slot by slot:
--   * every slot a holding rule's set covers takes the item of the topmost such rule (rules higher
--     in the list win; a set that ignores a slot leaves it to the rules below);
--   * a slot no holding rule covers any more gets back what was in it before the rules changed it,
--     if it still holds what the rule put there: a slot the player changed by hand is left alone.
-- What the rules replaced is kept in the snapshot (saved, so a /reload in the saddle still
-- dismounts into the old gear). A set the player puts on (the game's equipment manager, this
-- addon's list, a specialization change) wins: the snapshot is dropped and the rules that hold at
-- that moment rest until their conditions stop holding.
-- The transmog follows the same way: the outfit of the topmost holding rule whose set has one
-- (Transmog.lua), and the outfit worn before the rules once none of them wants one any more.

local _, ns = ...
local L = ns.L

local Engine = {}
ns.Engine = Engine

local Inventory = ns.Inventory
local Queue = ns.Queue
local Conditions = ns.Conditions
local Transmog = ns.Transmog
local Guard = ns.Guard

local TICK = 0.5
local LOOP_WINDOW, LOOP_LIMIT, LOOP_PAUSE = 20, 8, 30

Engine.suspended = {}
Engine.matching = {}
Engine.held = {}
Engine.dirty = true

------------------------------------------------------------------------
-- Rules
------------------------------------------------------------------------

function Engine:Rules()
	return ns.char and ns.char.rules or {}
end

function Engine:RuleByID(id)
	for _, rule in ipairs(self:Rules()) do
		if rule.id == id then
			return rule
		end
	end
end

-- The set of a rule, or nil when it is gone. The name is tried first: a set deleted and made again
-- gets a new ID. A set renamed keeps its ID, and the rule takes the new name.
function Engine:RuleSetID(rule, sets)
	sets = sets or Inventory.Sets()
	if rule.setName then
		for _, set in ipairs(sets) do
			if set.name == rule.setName then
				rule.setID = set.id
				return set.id
			end
		end
	end
	if rule.setID then
		for _, set in ipairs(sets) do
			if set.id == rule.setID then
				rule.setName = set.name
				return set.id
			end
		end
	end
	return nil
end

function Engine:ConditionsHold(rule)
	if #rule.conditions == 0 then
		return false
	end
	for _, condition in ipairs(rule.conditions) do
		if not Conditions:Holds(condition) then
			return false
		end
	end
	return true
end

-- The rules that hold now and are not resting, in priority order.
function Engine:Compute()
	local sets = Inventory.Sets()
	local list, held = {}, {}
	for _, rule in ipairs(self:Rules()) do
		local holds = rule.enabled and self:RuleSetID(rule, sets) ~= nil and self:ConditionsHold(rule)
		held[rule.id] = holds
		if not holds then
			self.suspended[rule.id] = nil
		elseif not self.suspended[rule.id] then
			list[#list + 1] = rule
		end
	end
	self.held = held
	return list
end

-- "active", "resting" (holds, but the player put a set on), "idle", "off" or "noset".
function Engine:RuleState(rule)
	if not rule.enabled then
		return "off"
	end
	if not self:RuleSetID(rule) then
		return "noset"
	end
	if self.held[rule.id] then
		return self.suspended[rule.id] and "resting" or "active"
	end
	return "idle"
end

local function Signature(rules)
	local ids = {}
	for index, rule in ipairs(rules) do
		ids[index] = rule.id
	end
	return table.concat(ids, ",")
end

------------------------------------------------------------------------
-- Snapshot
------------------------------------------------------------------------

local function Snapshot()
	local snapshot = ns.char.snapshot
	if not snapshot then
		snapshot = { base = {}, put = {} }
		ns.char.snapshot = snapshot
	end
	return snapshot
end

local function Prune()
	local snapshot = ns.char.snapshot
	if snapshot and next(snapshot.base) == nil then
		ns.char.snapshot = nil
	end
end

local function CurrentState(slot)
	local guid = Inventory.EquippedGUID(slot)
	if guid then
		return { guid = guid, link = GetInventoryItemLink("player", slot) }
	end
	if Inventory.IsSlotEmpty(slot) then
		return { empty = true }
	end
	return nil -- something is there, but the game does not say what yet
end

local function RecordBase(slot)
	local snapshot = Snapshot()
	if not snapshot.base[slot] then
		snapshot.base[slot] = CurrentState(slot)
		snapshot.put[slot] = nil
	end
end

local function RecordPut(slot, put)
	local snapshot = Snapshot()
	if snapshot.base[slot] then
		snapshot.put[slot] = put
	end
end

local function Forget(slot)
	local snapshot = ns.char.snapshot
	if snapshot then
		snapshot.base[slot], snapshot.put[slot] = nil, nil
		Prune()
	end
end

-- A run that stopped for these reasons is tried again: the snapshot stays.
local RETRY = { combat = true, dead = true, stopped = true, timeout = true }

------------------------------------------------------------------------
-- Planning
------------------------------------------------------------------------

-- The actions that dress the character for the rules given. notes.applied lists the rules that
-- change something, notes.restored is true when old items come back.
function Engine:Plan(rules)
	local snapshot = ns.char.snapshot or { base = {}, put = {} }
	local targets, assigned = {}, {}
	for _, rule in ipairs(rules) do
		local items = Inventory.SetItems(self:RuleSetID(rule))
		for slot, item in pairs(items) do
			if not targets[slot] then
				if item.state == "empty" then
					targets[slot] = { empty = true, rule = rule }
				elseif item.state == "item" and item.guid and not assigned[item.guid] then
					targets[slot] = { guid = item.guid, rule = rule }
					assigned[item.guid] = true
				end
				-- An item the game cannot find (or one in the bank) leaves the slot to the rules below.
			end
		end
	end

	local actions = {}
	local notes = { applied = {}, restored = false }
	local function Applied(rule)
		for _, r in ipairs(notes.applied) do
			if r == rule then
				return
			end
		end
		notes.applied[#notes.applied + 1] = rule
	end

	for _, slot in ipairs(ns.SLOT_ORDER) do
		local target = targets[slot]
		if target then
			local ruleID = target.rule.id
			if target.empty then
				if not Inventory.IsSlotEmpty(slot) then
					actions[#actions + 1] = {
						kind = "unequip",
						slot = slot,
						before = function()
							RecordBase(slot)
						end,
						after = function(_, ok)
							if ok then
								RecordPut(slot, { empty = true, rule = ruleID })
							end
						end,
					}
					Applied(target.rule)
				elseif snapshot.base[slot] then
					-- Emptied already by a rule (perhaps by a run that stopped before it could note
					-- it): the rule that wants it empty now owns it.
					snapshot.put[slot] = { empty = true, rule = ruleID }
				end
			elseif Inventory.EquippedGUID(slot) ~= target.guid then
				local guid = target.guid
				-- A two-handed weapon takes the off hand off with it: that is put back later too.
				local offHand = slot == 16 and not targets[17] and not Inventory.IsSlotEmpty(17)
					and Inventory.IsTwoHanded(Inventory.ItemIDOfGUID(guid))
				actions[#actions + 1] = {
					kind = "equip",
					guid = guid,
					slot = slot,
					before = function()
						RecordBase(slot)
						if offHand then
							RecordBase(17)
						end
					end,
					after = function(_, ok)
						if ok then
							RecordPut(slot, { guid = guid, rule = ruleID })
							if offHand and Inventory.IsSlotEmpty(17) then
								RecordPut(17, { empty = true, rule = ruleID })
							end
						end
					end,
				}
				Applied(target.rule)
			elseif snapshot.base[slot] then
				-- Worn already, put there by a rule before (perhaps by a run that stopped before it
				-- could note it): the rule that wants it now owns it.
				snapshot.put[slot] = { guid = target.guid, rule = ruleID }
			end
		elseif snapshot.base[slot] then
			local base, put = snapshot.base[slot], snapshot.put[slot]
			local current = Inventory.EquippedGUID(slot)
			local ours = put and ((put.empty and Inventory.IsSlotEmpty(slot)) or (put.guid ~= nil and put.guid == current))
			local owner = put and self:RuleByID(put.rule)
			local restore = ours and (not owner or owner.restore) and not (base.guid and assigned[base.guid])
			local function After(_, ok, reason)
				if ok or not RETRY[reason] then
					Forget(slot)
				end
			end
			if not restore then
				Forget(slot)
			elseif base.empty then
				if Inventory.IsSlotEmpty(slot) then
					Forget(slot)
				else
					actions[#actions + 1] = { kind = "unequip", slot = slot, after = After }
					notes.restored = true
				end
			elseif base.guid ~= current then
				actions[#actions + 1] = { kind = "equip", guid = base.guid, slot = slot, after = After }
				notes.restored = true
			else
				Forget(slot)
			end
		end
	end
	return actions, notes
end

-- The transmog for the rules given: the outfit of the topmost rule whose set has one. When no
-- rule wants one any more, the outfit worn before the rules comes back, unless the player changed
-- it by hand in the meantime or the rule that put it on does not put things back. What it was is
-- kept in char.outfit = { base = outfit before the rules, put = outfit they wanted, rule = rule ID }.
-- Returns the outfit asked for, if any.
function Engine:DressOutfit(rules)
	local state = ns.char.outfit
	if not ns.char.transmog or not Transmog:IsAvailable() then
		ns.char.outfit = nil
		return nil
	end
	local active = Transmog:Active()
	for _, rule in ipairs(rules) do
		local outfitID = Transmog:ForSet(self:RuleSetID(rule))
		if outfitID then
			if not state then
				state = { base = active }
				ns.char.outfit = state
			end
			state.put, state.rule = outfitID, rule.id
			if active ~= outfitID then
				Transmog:Want(outfitID)
				return outfitID
			end
			return nil
		end
	end
	if not state then
		return nil
	end
	ns.char.outfit = nil
	if Transmog.wanted == state.put then
		Transmog:Cancel() -- it has not come yet, and it is not wanted any more
	end
	local owner = self:RuleByID(state.rule)
	if active == state.put and active ~= state.base and (not owner or owner.restore) then
		Transmog:Want(state.base)
		return state.base
	end
	return nil
end

------------------------------------------------------------------------
-- Running
------------------------------------------------------------------------

local function SetLabel(rule)
	return ns.Quote(rule.setName or "?")
end
Engine.SetLabel = SetLabel

function Engine:Announce(notes)
	if not ns.char.announce then
		return
	end
	if #notes.applied > 0 then
		local parts = {}
		for _, rule in ipairs(notes.applied) do
			local why = {}
			for _, condition in ipairs(rule.conditions) do
				why[#why + 1] = Conditions:Describe(condition)
			end
			parts[#parts + 1] = SetLabel(rule) .. " (" .. table.concat(why, ", ") .. ")"
		end
		ns:Print(table.concat(parts, "; "))
	elseif notes.restored then
		ns:Print(L["putting back what the rules replaced"])
	end
	if notes.outfit then
		ns:Print(string.format(L["Transmog: %s."], Transmog:Label(notes.outfit)))
	end
end

function Engine:LoopGuard()
	local now = GetTime()
	local log = self.planLog or {}
	self.planLog = log
	log[#log + 1] = now
	while log[1] and now - log[1] > LOOP_WINDOW do
		table.remove(log, 1)
	end
	if #log > LOOP_LIMIT then
		self.pausedUntil = now + LOOP_PAUSE
		self.planLog = {}
		self.dirty = true
		ns:Print(L["The rules keep changing the gear back and forth, so they rest for 30 seconds. Look for a rule whose set changes what its own conditions look at (a fishing pole, a form)."])
		return true
	end
	return false
end

function Engine:OnFinish(job)
	if job.aborted and RETRY[job.aborted] then
		self.dirty = true
	end
	if ns.char.announce then
		local failures = {}
		for _, result in ipairs(job.results) do
			local reason = result.reason
			if not result.ok and reason and not RETRY[reason] then
				failures[reason] = (failures[reason] or 0) + 1
			end
		end
		for reason, count in pairs(failures) do
			ns:Print(string.format(L["%d item(s) not changed: %s."], count, Queue.REASONS[reason] or reason))
		end
	end
	self:RefreshUI()
	self:Schedule()
end

-- Looks at the rules and, when what holds has changed, dresses for them. force: plan even if
-- nothing changed (after combat, after a change to the rules).
function Engine:Evaluate(force)
	if not ns.char or not self.ready then
		return
	end
	local rules = self:Compute()
	self.matching = rules
	local signature = Signature(rules)
	if signature ~= self.shownSignature then
		self.shownSignature = signature
		self:RefreshUI()
	end
	if not ns.char.enabled then
		return
	end
	if not force and not self.dirty and signature == self.lastSignature then
		return
	end
	if Queue:IsBusy() or InCombatLockdown() or UnitIsDeadOrGhost("player")
		or (self.pausedUntil and GetTime() < self.pausedUntil) then
		self.dirty = true
		return
	end
	local actions, notes = self:Plan(rules)
	self.lastSignature, self.dirty = signature, false
	Prune()
	notes.outfit = self:DressOutfit(rules)
	if #actions == 0 or self:LoopGuard() then
		if notes.outfit then
			self:Announce(notes)
		end
		return
	end
	self:Announce(notes)
	Queue:Start(actions, {
		owner = "engine",
		onFinish = function(job)
			Engine:OnFinish(job)
		end,
	})
end

function Engine:Schedule()
	if self.scheduled then
		return
	end
	self.scheduled = true
	C_Timer.After(0.1, Guard(function()
		Engine.scheduled = false
		Engine:Evaluate()
	end))
end

-- After a change to the rules: plan again.
function Engine:RulesChanged()
	self.dirty = true
	self:Schedule()
	self:RefreshUI()
end

function Engine:RefreshUI()
	if self.uiQueued then
		return
	end
	self.uiQueued = true
	C_Timer.After(0.2, Guard(function()
		Engine.uiQueued = false
		if ns.Panel then
			ns.Panel:Refresh()
		end
		if ns.Options then
			ns.Options:Refresh()
		end
	end))
end

------------------------------------------------------------------------
-- The player's own choices
------------------------------------------------------------------------

-- A set the player put on: it is the new starting point.
function Engine:OnManualSet()
	if not ns.char then
		return
	end
	ns.char.snapshot = nil
	ns.char.outfit = nil
	Transmog:Cancel()
	for _, rule in ipairs(self.matching) do
		self.suspended[rule.id] = true
	end
	self.matching = {}
	self.lastSignature = ""
	self.dirty = false
	self:RefreshUI()
end

-- Puts a set on, as the game's equipment manager does. In combat it waits for the end of it.
function Engine:EquipSet(setID)
	if not setID then
		return
	end
	if InCombatLockdown() then
		self.pendingSet = setID
		ns:Print(L["The set goes on after combat."])
		return
	end
	if Queue:IsBusy() then
		Queue:Stop("stopped")
	end
	self.pendingSet = nil
	C_EquipmentSet.UseEquipmentSet(setID)
end

function Engine:SetEnabled(on)
	ns.char.enabled = on and true or false
	if on then
		self.lastSignature = nil
		self.dirty = true
		self:Schedule()
		ns:Print(L["Automatic changes are on."])
	else
		if Queue:IsBusy() and Queue.job and Queue.job.owner == "engine" then
			Queue:Stop("stopped")
		end
		ns:Print(L["Automatic changes are off."])
	end
	self:RefreshUI()
end

local STATE_TEXT = {
	active = "|cFF33DD33" .. L["holds"] .. "|r",
	resting = "|cFFFFCC33" .. L["holds, resting: you put a set on yourself"] .. "|r",
	idle = "|cFF999999" .. L["does not hold"] .. "|r",
	off = "|cFF999999" .. L["turned off"] .. "|r",
	noset = "|cFFFF4444" .. L["its set is gone"] .. "|r",
}
Engine.STATE_TEXT = STATE_TEXT

function Engine:Describe(rule)
	local parts = {}
	for _, condition in ipairs(rule.conditions) do
		parts[#parts + 1] = Conditions:Describe(condition)
	end
	if #parts == 0 then
		return L["no conditions yet"]
	end
	return table.concat(parts, ", ")
end

function Engine:PrintStatus()
	self:Compute()
	ns:Print(ns.char.enabled and L["Automatic changes are on."] or L["Automatic changes are off."])
	local rules = self:Rules()
	if #rules == 0 then
		print("  " .. L["No rules yet: /dof rules."])
	end
	for index, rule in ipairs(rules) do
		print(string.format("  %d. %s: %s - %s", index, SetLabel(rule), self:Describe(rule), STATE_TEXT[self:RuleState(rule)]))
	end
	local snapshot = ns.char.snapshot
	local count = 0
	for _ in pairs(snapshot and snapshot.base or {}) do
		count = count + 1
	end
	if count > 0 then
		print("  " .. string.format(L["Slots to put back later: %d."], count))
	end
end

------------------------------------------------------------------------
-- Startup
------------------------------------------------------------------------

function Engine:OnEvent(event, ...)
	if event == "EQUIPMENT_SWAP_FINISHED" then
		local result, setID = ...
		if result then
			self:OnManualSet()
			Transmog:OnSetEquipped(setID)
		end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if self.pendingSet then
			self:EquipSet(self.pendingSet)
		else
			self.dirty = true
			self:Schedule()
		end
		self:RefreshUI()
	elseif event == "EQUIPMENT_SETS_CHANGED" or event == "BAG_UPDATE_DELAYED" or event == "PLAYER_EQUIPMENT_CHANGED" then
		self:RefreshUI()
		self:Schedule()
	else
		self:Schedule()
	end
end

function Engine:Init()
	local frame = CreateFrame("Frame")
	self.frame = frame
	local events, unitEvents = Conditions:Events()
	for _, event in ipairs({ "PLAYER_REGEN_ENABLED", "EQUIPMENT_SWAP_FINISHED", "EQUIPMENT_SETS_CHANGED",
		"PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED" }) do
		events[#events + 1] = event
	end
	for _, event in ipairs(events) do
		pcall(frame.RegisterEvent, frame, event)
	end
	for _, event in ipairs(unitEvents) do
		pcall(frame.RegisterUnitEvent, frame, event, "player")
	end
	frame:SetScript("OnEvent", Guard(function(_, event, ...)
		Engine:OnEvent(event, ...)
	end))
	self.ticker = C_Timer.NewTicker(TICK, Guard(function()
		Engine:Evaluate()
		Transmog:Tick()
	end))
	-- Item data is not all there at login: the first look waits a little.
	C_Timer.After(3, Guard(function()
		Engine.ready = true
		Engine:Evaluate(true)
	end))
end

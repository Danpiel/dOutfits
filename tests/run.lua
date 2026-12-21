-- Tests for dOutfits under plain Lua 5.1, with the game mocked by tests/wowmock.lua.
-- Run from the repository root: lua5.1 tests/run.lua
package.path = "./tests/?.lua;" .. package.path
local M = require("wowmock")

local ROOT = arg and arg[1] or "."

-- The addon's files, in the order of the TOC.
local FILES = {}
for line in io.lines(ROOT .. "/dOutfits.toc") do
	line = line:gsub("\r$", "")
	if line:match("%.lua$") then
		FILES[#FILES + 1] = line
	end
end

local env, ns, g

-- Starts the game: a new world (or the same one after a /reload), the addon loaded, logged in.
local function Boot(options)
	options = options or {}
	if options.reload then
		M.events, M.unitEvents, M.timers, M.tickers, M.frames = {}, {}, {}, {}, {}
		M.chat = {}
	else
		M.Reset(options)
	end
	env = setmetatable({}, { __index = _G })
	env._G = env
	M.Install(env)
	if options.eui then
		M.InstallEllesmere(env)
	end
	if not options.reload then
		g = (options.setup or function() end)() or g
	end
	env.dOutfitsDB = options.db
	ns = {}
	for _, file in ipairs(FILES) do
		local chunk = assert(loadfile(ROOT .. "/" .. file))
		setfenv(chunk, env)
		chunk("dOutfits", ns)
	end
	M.Fire("ADDON_LOADED", "dOutfits")
	M.Fire("PLAYER_LOGIN")
	M.Advance(3.5)
	return ns
end

-- The character most tests start with: the main gear on, the travel and fishing gear in the bags.
local function Character()
	M.AddBag(0, 16)
	M.AddBag(1, 10)
	M.AddBag(6, 20)
	M.AddBag(7, 20)
	local c = {}
	c.helm = M.Item({ id = 101, name = "Helm", loc = "INVTYPE_HEAD" })
	c.boots = M.Item({ id = 108, name = "Boots", loc = "INVTYPE_FEET" })
	c.trinket = M.Item({ id = 113, name = "Trinket", loc = "INVTYPE_TRINKET" })
	c.sword = M.Item({ id = 116, name = "Sword", loc = "INVTYPE_WEAPON", class = 2, subclass = 7 })
	c.shield = M.Item({ id = 117, name = "Shield", loc = "INVTYPE_SHIELD" })
	c.ridingBoots = M.Item({ id = 208, name = "Riding Boots", loc = "INVTYPE_FEET" })
	c.carrot = M.Item({ id = 213, name = "Carrot on a Stick", loc = "INVTYPE_TRINKET" })
	c.pole = M.Item({ id = 316, name = "Fishing Pole", loc = "INVTYPE_2HWEAPON", class = 2, subclass = 20 })
	c.hat = M.Item({ id = 301, name = "Fishing Hat", loc = "INVTYPE_HEAD" })
	M.Place(c.helm, { "e", 1 })
	M.Place(c.boots, { "e", 8 })
	M.Place(c.trinket, { "e", 13 })
	M.Place(c.sword, { "e", 16 })
	M.Place(c.shield, { "e", 17 })
	M.Place(c.ridingBoots, { "b", 0, 1 })
	M.Place(c.carrot, { "b", 0, 2 })
	M.Place(c.pole, { "b", 0, 3 })
	M.Place(c.hat, { "b", 0, 4 })
	c.main = M.NewSet("Main", { [1] = c.helm, [8] = c.boots, [13] = c.trinket, [16] = c.sword, [17] = c.shield })
	c.travel = M.NewSet("Travel", { [8] = c.ridingBoots, [13] = c.carrot })
	c.fishing = M.NewSet("Fishing", { [1] = c.hat, [16] = c.pole, [17] = "empty" })
	return c
end

local function Rule(setID, conditions, options)
	options = options or {}
	local rule = ns.NewRule(ns.char)
	rule.setID, rule.setName = setID, ns.Inventory.SetName(setID)
	rule.conditions = conditions
	rule.restore = options.restore ~= false
	table.insert(ns.char.rules, rule)
	ns.Engine:RulesChanged()
	return rule
end

local function Mount(on)
	M.state.mounted = on
	M.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
end

local function Said(text)
	for _, line in ipairs(M.chat) do
		if line:find(text, 1, true) then
			return true
		end
	end
	return false
end

local function Slash(text)
	env.SlashCmdList.DOUTFITS(text)
end

------------------------------------------------------------------------
-- Runner
------------------------------------------------------------------------

local tests, current, failed, checks = {}, nil, 0, 0

local function test(name, fn)
	tests[#tests + 1] = { name = name, fn = fn }
end

local function check(condition, message)
	checks = checks + 1
	if not condition then
		failed = failed + 1
		print("FAIL [" .. current .. "] " .. message)
	end
	return condition
end

------------------------------------------------------------------------
-- Tests
------------------------------------------------------------------------

test("loads and logs in", function()
	Boot({ setup = Character })
	check(env.SlashCmdList.DOUTFITS ~= nil, "slash command")
	check(#M.categories == 0 and ns.DanpielUI.actions["dOutfits"], "shared settings only")
	check(ns.char and ns.char.enabled and #ns.char.rules == 0, "character defaults")
	local tab = env.dOutfitsSheetTab
	check(tab ~= nil and tab:GetParent() == env.CharacterFrameModeTabs and tab.native, "a tab in the character window's row")
	check(ns.Engine.ready, "engine ready")
	check(M.moves == 0, "nothing moved without rules")
end)

test("mount: the travel set goes on, dismount: the old gear comes back", function()
	Boot({ setup = Character })
	Rule(g.travel, { { type = "mounted" } })
	M.Advance(1)
	check(M.moves == 0, "nothing on foot")
	Mount(true)
	M.Advance(3)
	check(M.Worn(8) == g.ridingBoots and M.Worn(13) == g.carrot, "travel items on")
	check(M.Worn(1) == g.helm and M.Worn(16) == g.sword, "other slots untouched")
	check(ns.char.snapshot and ns.char.snapshot.base[8].guid == g.boots, "the old boots are remembered")
	check(Said("\"Travel\" (Mounted)"), "announced in the chat")
	Mount(false)
	M.Advance(3)
	check(M.Worn(8) == g.boots and M.Worn(13) == g.trinket, "old items back")
	check(M.Where(g.ridingBoots) == "bag" and M.Where(g.carrot) == "bag", "travel items back in the bags")
	check(ns.char.snapshot == nil, "snapshot cleared")
	local moves = M.moves
	M.Advance(5)
	check(M.moves == moves, "and then it rests")
end)

test("a slot the player changed by hand is left alone", function()
	Boot({ setup = Character })
	local other = M.Item({ id = 413, name = "Other Trinket", loc = "INVTYPE_TRINKET" })
	M.Place(other, { "b", 1, 1 })
	Rule(g.travel, { { type = "mounted" } })
	Mount(true)
	M.Advance(3)
	M.HandEquip(other, 13)
	M.Advance(2)
	check(M.Worn(13) == other, "the engine does not fight the player while the rule holds")
	Mount(false)
	M.Advance(3)
	check(M.Worn(8) == g.boots, "the boots come back")
	check(M.Worn(13) == other, "the trinket the player chose stays")
end)

test("restore off: the set stays on", function()
	Boot({ setup = Character })
	Rule(g.travel, { { type = "mounted" } }, { restore = false })
	Mount(true)
	M.Advance(3)
	Mount(false)
	M.Advance(3)
	check(M.Worn(8) == g.ridingBoots and M.Worn(13) == g.carrot, "travel set stays on")
	check(ns.char.snapshot == nil, "nothing to put back is kept")
end)

test("a fishing pole in the hands puts the fishing set on", function()
	Boot({ setup = Character })
	Rule(g.fishing, { { type = "fishingPole" } })
	M.HandEquip(g.pole, 16)
	M.Advance(3)
	check(M.Worn(1) == g.hat and M.Worn(16) == g.pole and M.Worn(17) == nil, "fishing set on")
	M.HandEquip(g.sword, 16)
	M.Advance(3)
	check(M.Worn(1) == g.helm, "the helm comes back when the pole is put away")
end)

test("casting Fishing: the set goes on after the cast and comes off later", function()
	Boot({ setup = Character })
	local hatOnly = M.NewSet("Hat", { [1] = g.hat })
	Rule(hatOnly, { { type = "fishing" } })
	M.state.channel = { name = "Fishing", id = 131474 }
	M.Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-1", 131474)
	M.Advance(2)
	check(M.Worn(1) == g.helm, "nothing moves during the channel")
	M.state.channel = nil
	M.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Cast-1", 131474)
	M.Advance(2)
	check(M.Worn(1) == g.hat, "the hat goes on after the cast")
	M.Advance(60)
	check(M.Worn(1) == g.hat, "still fishing a minute later")
	M.Advance(40)
	check(M.Worn(1) == g.helm, "90 seconds after the last cast the helm is back")
	M.Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-2", 7620)
	M.Advance(2)
	check(M.Worn(1) == g.hat, "another cast (another rank's spell ID)")
	Mount(true)
	M.Advance(3)
	check(M.Worn(1) == g.helm, "mounting ends the fishing")
end)

test("the higher rule wins the slots both sets cover", function()
	Boot({ setup = Character })
	local fast = M.Item({ id = 508, name = "Fast Boots", loc = "INVTYPE_FEET" })
	M.Place(fast, { "b", 1, 2 })
	local speed = M.NewSet("Speed", { [8] = fast })
	local first = Rule(g.travel, { { type = "mounted" } })
	local second = Rule(speed, { { type = "mounted" } })
	Mount(true)
	M.Advance(3)
	check(M.Worn(8) == g.ridingBoots and M.Worn(13) == g.carrot, "travel is first")
	ns.Options:MoveRule(second, -1)
	check(ns.char.rules[1] == second and ns.char.rules[2] == first, "moved up")
	M.Advance(3)
	check(M.Worn(8) == fast and M.Worn(13) == g.carrot, "speed boots win, travel keeps the trinket")
	Mount(false)
	M.Advance(3)
	check(M.Worn(8) == g.boots and M.Worn(13) == g.trinket, "both restored to the gear before the rules")
	check(ns.char.snapshot == nil, "snapshot cleared")
end)

test("combat: the change waits for the end of combat", function()
	Boot({ setup = Character })
	Rule(g.travel, { { type = "mounted" } })
	M.state.combat = true
	Mount(true)
	M.Advance(2)
	check(M.Worn(8) == g.boots, "nothing in combat")
	M.state.combat = false
	M.Fire("PLAYER_REGEN_ENABLED")
	M.Advance(2)
	check(M.Worn(8) == g.ridingBoots and M.Worn(13) == g.carrot, "after combat")
end)

test("combat in the middle of a change: it is finished after combat", function()
	Boot({ setup = Character })
	Rule(g.travel, { { type = "mounted" } })
	Mount(true)
	M.Advance(0.1)
	M.state.combat = true
	M.Advance(2)
	check(not ns.Queue:IsBusy(), "the run stopped")
	M.state.combat = false
	M.Fire("PLAYER_REGEN_ENABLED")
	M.Advance(3)
	check(M.Worn(8) == g.ridingBoots and M.Worn(13) == g.carrot, "finished after combat")
	Mount(false)
	M.Advance(3)
	check(M.Worn(8) == g.boots and M.Worn(13) == g.trinket, "and restored correctly")
end)

test("a set the player puts on wins until the conditions change", function()
	Boot({ setup = Character })
	local rule = Rule(g.travel, { { type = "mounted" } })
	Mount(true)
	M.Advance(3)
	ns.Panel:Toggle()
	local row = ns.Panel.frame.rows[1]
	check(row.set.id == g.main, "first row is Main")
	M.Click(row)
	M.Advance(3)
	check(M.usedSet == g.main and M.Worn(8) == g.boots and M.Worn(13) == g.trinket, "main set on")
	check(ns.Engine:RuleState(rule) == "resting", "the rule rests")
	check(ns.char.snapshot == nil, "snapshot dropped")
	M.Advance(3)
	check(M.Worn(8) == g.boots, "the rule does not take it back")
	Mount(false)
	M.Advance(2)
	check(M.Worn(8) == g.boots, "dismount changes nothing")
	Mount(true)
	M.Advance(3)
	check(M.Worn(8) == g.ridingBoots, "the next mount puts the travel set on again")
end)

test("a set put on in combat goes on after it", function()
	Boot({ setup = Character })
	M.HandEquip(g.ridingBoots, 8)
	M.state.combat = true
	ns.Engine:EquipSet(g.main)
	check(M.usedSet == nil and Said("after combat"), "waits")
	M.state.combat = false
	M.Fire("PLAYER_REGEN_ENABLED")
	M.Advance(1)
	check(M.usedSet == g.main and M.Worn(8) == g.boots, "put on after combat")
end)

test("bank: put a set away and take it back", function()
	Boot({ setup = Character })
	M.OpenBank()
	local frame = ns.Panel.frame
	check(frame and frame:IsShown(), "the list opens at the banker")
	local row
	for _, r in ipairs(frame.rows) do
		if r.set and r.set.id == g.travel then row = r end
	end
	check(row.deposit:IsShown() and row.deposit:IsEnabled() and not row.take:IsEnabled(), "To bank is offered")
	M.Click(row.deposit)
	M.Advance(3)
	check(M.Where(g.ridingBoots) == "bank" and M.Where(g.carrot) == "bank", "items in the bank")
	check(ns.Bank:IsBanked("Travel"), "the set counts as banked")
	check(Said("2 item(s) put into the bank"), "summary in the chat")
	check(row.sub:GetText():find("in the bank", 1, true) ~= nil, "the list says so")
	M.CloseBank()
	check(not frame:IsShown(), "the list closes with the bank")
	Rule(g.travel, { { type = "mounted" } })
	Mount(true)
	M.Advance(3)
	check(M.Worn(8) == g.boots and M.moves == 2, "a set in the bank is not put on")
	Mount(false)
	M.OpenBank()
	M.Click(row.take)
	M.Advance(3)
	check(M.Where(g.ridingBoots) == "bag" and M.Where(g.carrot) == "bag", "items back in the bags")
	check(not ns.Bank:IsBanked("Travel"), "no longer banked")
end)

test("bank: Put on swaps sets, then the one taken off goes away", function()
	Boot({ setup = Character })
	ns.Panel:Toggle()
	local frame = ns.Panel.frame
	local rows = {}
	for _, r in ipairs(frame.rows) do
		if r.set then rows[r.set.id] = r end
	end
	local narrow = frame:GetWidth()
	check(not rows[g.travel].equip:IsShown(), "away from the banker: no Put on button")
	M.OpenBank()
	check(frame:GetWidth() > narrow, "the window grows for the third button")
	check(rows[g.travel].equip:IsShown() and rows[g.travel].equip:IsEnabled(), "Put on is offered")
	check(not rows[g.main].equip:IsEnabled(), "not for the set already worn")
	M.Click(rows[g.travel].equip)
	M.Advance(3)
	check(M.usedSet == g.travel and M.Worn(8) == g.ridingBoots and M.Worn(13) == g.carrot, "the travel set is on")
	check(not rows[g.travel].equip:IsEnabled() and rows[g.main].equip:IsEnabled(), "the buttons follow")
	M.Click(rows[g.main].deposit)
	M.Advance(3)
	check(M.Where(g.boots) == "bank" and M.Where(g.trinket) == "bank", "the old boots and trinket go to the bank")
	M.CloseBank()
	check(frame:IsShown() and frame:GetWidth() == narrow, "opened by hand, the list stays and narrows back")
	check(not rows[g.travel].equip:IsShown(), "no Put on button without the bank")
end)

test("bank: worn items and items other sets need stay", function()
	Boot({ setup = Character })
	M.NewSet("Carrot", { [13] = g.carrot })
	M.OpenBank()
	ns.Bank:Deposit(g.travel)
	M.Advance(3)
	check(M.Where(g.ridingBoots) == "bank" and M.Where(g.carrot) == "bag", "the shared carrot stays")
	check(Said("stay in the bags for the set \"Carrot\""), "and the chat says why")
	ns.Bank:Withdraw(g.travel)
	M.Advance(3)
	ns.Bank:Deposit(g.travel, true)
	M.Advance(3)
	check(M.Where(g.carrot) == "bank", "with Shift it goes too")
	ns.Bank:Deposit(g.main)
	M.Advance(1)
	check(M.Where(g.boots) == "equip" and Said("are worn and stay on"), "worn items stay on")
	M.CloseBank()
	ns.Bank:Deposit(g.fishing)
	check(Said("Open your bank first"), "the bank must be open")
end)

test("two-handed weapon: the off hand comes back too", function()
	Boot({ setup = Character })
	local staff = M.Item({ id = 616, name = "Staff", loc = "INVTYPE_2HWEAPON", class = 2, subclass = 10 })
	M.Place(staff, { "b", 1, 3 })
	local staffSet = M.NewSet("Staff", { [16] = staff })
	Rule(staffSet, { { type = "mounted" } })
	Mount(true)
	M.Advance(3)
	check(M.Worn(16) == staff and M.Worn(17) == nil, "staff in both hands")
	Mount(false)
	M.Advance(4)
	check(M.Worn(16) == g.sword and M.Worn(17) == g.shield, "sword and shield back")
end)

test("an item that binds when worn is left to the player", function()
	Boot({ setup = Character })
	local boe = M.Item({ id = 713, name = "New Trinket", loc = "INVTYPE_TRINKET", boe = true })
	M.Place(boe, { "b", 1, 4 })
	local set = M.NewSet("Shiny", { [8] = g.ridingBoots, [13] = boe })
	Rule(set, { { type = "mounted" } })
	Mount(true)
	M.Advance(3)
	check(M.Worn(8) == g.ridingBoots and M.Worn(13) == g.trinket, "the rest goes on")
	check(Said("binds when worn"), "the chat says why")
	check(not env.CursorHasItem(), "nothing left on the cursor")
	local moves = M.moves
	M.Advance(5)
	check(M.moves == moves, "no endless retries")
end)

test("full bags: what cannot be taken off stays on", function()
	Boot({ setup = function()
		M.AddBag(0, 1)
		local c = {}
		c.tabard = M.Item({ id = 819, name = "Tabard", loc = "INVTYPE_TABARD" })
		c.junk = M.Item({ id = 900, name = "Junk", loc = "INVTYPE_FEET" })
		M.Place(c.tabard, { "e", 19 })
		M.Place(c.junk, { "b", 0, 1 })
		c.bare = M.NewSet("Bare", { [19] = "empty" })
		return c
	end })
	Rule(g.bare, { { type = "resting" } })
	M.state.resting = true
	M.Advance(3)
	check(M.Worn(19) == g.tabard and Said("the bags are full"), "the tabard stays and the chat says why")
end)

test("rules that undo themselves are paused", function()
	Boot({ setup = Character })
	Rule(g.fishing, { { type = "fishingPole", negate = true } })
	for _ = 1, 30 do
		if ns.Engine.pausedUntil then break end
		M.Advance(1)
	end
	check(ns.Engine.pausedUntil ~= nil, "paused")
	check(Said("back and forth"), "the chat explains")
	M.Advance(1)
	local moves = M.moves
	M.Advance(20)
	check(M.moves == moves, "nothing moves while paused")
end)

test("/reload in the saddle still dismounts into the old gear", function()
	Boot({ setup = Character })
	Rule(g.travel, { { type = "mounted" } })
	Mount(true)
	M.Advance(3)
	local db = env.dOutfitsDB
	Boot({ reload = true, db = db })
	M.Advance(2)
	check(M.Worn(8) == g.ridingBoots, "still on after the reload")
	Mount(false)
	M.Advance(3)
	check(M.Worn(8) == g.boots and M.Worn(13) == g.trinket, "restored after the reload")
end)

test("export and import of the rules", function()
	Boot({ setup = Character })
	Rule(g.travel, { { type = "mounted", negate = false }, { type = "zone", value = "Штормград, Dalaran", negate = true } }, { restore = false })
	Rule(g.fishing, { { type = "fishingPole", negate = false } })
	ns.char.rules[2].enabled = false
	local Share = ns.Share
	local text = Share.Export()
	check(text:find("^!DOF1![rz][%w%+/=]+$") ~= nil, "a text to copy")
	local rules = Share.Parse(" " .. text:sub(1, 30) .. "\n" .. text:sub(31) .. "\n")
	check(rules and #rules == 2 and rules[1].conditions[2].value == "Штормград, Dalaran" and rules[1].conditions[2].negate == true
		and rules[1].restore == false and rules[2].enabled == false, "read back as it was, line breaks and all")
	for _, broken in ipairs({ "", "hello", "!DOF1!", "!DOF1!r", "!DOF1!x" .. text:sub(8), text:sub(1, -9), text .. "AAAA", "!DOF1!r!!!!", "!SF1!" .. text:sub(7) }) do
		check(Share.Parse(broken) == nil, "refused: " .. broken:sub(1, 20))
	end

	-- the page
	Slash("share")
	local page = ns.Options.pages.flat
	check(page.share:IsVisible() and not page.main:IsShown() and page.shareBox:GetInputText() == text, "/dof share: the rules as a text")
	M.Click(page.shareAdd)
	check(#ns.char.rules == 4 and ns.char.rules[3].id ~= ns.char.rules[1].id and ns.char.rules[4].id ~= ns.char.rules[3].id
		and ns.Engine:RuleSetID(ns.char.rules[3]) == g.travel, "added under the rules, the sets found by name")
	M.lastPopup = nil
	M.Click(page.shareReplace)
	check(#ns.char.rules == 4 and M.lastPopup ~= nil, "replacing asks first")
	M.lastPopup.data()
	check(#ns.char.rules == 2 and ns.char.rules[1].restore == false, "replaced")
	page.shareBox:SetText("nonsense")
	M.Click(page.shareAdd)
	check(#ns.char.rules == 2, "nothing taken from a text that is not one")
	M.Click(page.shareBack)
	check(page.main:IsVisible() and not page.share:IsShown(), "back to the rules")

	-- a set the other character lacks, and escape sequences in a name
	ns.char.rules[1].setID, ns.char.rules[1].setName = nil, "|cffff0000Other|r"
	local count, missing = Share.Take(Share.Parse(Share.Export()), true)
	check(count == 2 and #missing == 1 and missing[1] == "cffff0000Otherr" and ns.Engine:RuleState(ns.char.rules[1]) == "noset", "a set that is not here is named")
end)

test("conditions", function()
	Boot({ setup = Character })
	local C = ns.Conditions
	local S = M.state
	S.zone, S.subzone = "Orgrimmar", "Valley of Strength"
	check(C:Holds({ type = "zone", value = "orgrimmar, Dalaran" }), "zone, any case")
	check(C:Holds({ type = "zone", value = "valley of strength" }), "subzone")
	check(not C:Holds({ type = "zone", value = "" }), "an empty zone list never holds")
	S.zone, S.subzone = "Оргриммар", ""
	check(C:Holds({ type = "zone", value = "оргриммар" }), "Cyrillic capitals folded")
	check(C:Holds({ type = "instance", value = "none" }) and not C:Holds({ type = "instance", value = "party" }), "instance")
	S.instance = "party"
	check(C:Holds({ type = "instance", value = "party" }), "dungeon")
	check(C:Holds({ type = "group", value = "solo" }), "solo")
	S.group = "raid"
	check(C:Holds({ type = "group", value = "raid" }) and not C:Holds({ type = "group", value = "party" }), "raid")
	check(C:Holds({ type = "swimming", negate = true }), "negated")
	S.forms = { { id = 768 }, { id = 5487 } }
	S.form = 2
	check(C:Holds({ type = "form", value = 5487 }) and not C:Holds({ type = "form", value = 768 }), "form")
	check(C:Holds({ type = "form", value = 0 }), "any form")
	S.auras = { [1234] = "Blessing" }
	check(C:Holds({ type = "aura", value = "Blessing" }) and C:Holds({ type = "aura", value = "1234" }), "aura by name and ID")
	check(not C:Holds({ type = "nonsense" }), "unknown kinds never hold")
	check(C:Describe({ type = "zone", value = "Dalaran", negate = true }) == "not Zone: Dalaran", "description")
	M.Fire("TRADE_SKILL_SHOW")
	check(C:Holds({ type = "profession" }), "profession window")
	M.Fire("TRADE_SKILL_CLOSE")
	check(not C:Holds({ type = "profession" }), "closed")
	local keys = {}
	for _, entry in ipairs(C:MenuEntries()) do keys[entry.value] = true end
	check(keys.mounted and keys.fishingPole and not keys.spec and not keys.housing, "menu: what makes sense here")
end)

test("a rule turned off or without conditions does nothing", function()
	Boot({ setup = Character })
	local rule = Rule(g.travel, { { type = "mounted" } })
	rule.enabled = false
	Rule(g.fishing, {})
	Mount(true)
	M.Advance(3)
	check(M.moves == 0, "nothing")
	check(ns.Engine:RuleState(rule) == "off", "off")
end)

test("the list and the rules page", function()
	Boot({ setup = Character })
	M.MouseUp(env.dOutfitsSheetTab, "LeftButton")
	local frame = ns.Panel.frame
	check(frame:IsShown(), "the tab opens the list")
	local shown = 0
	for _, row in ipairs(frame.rows) do
		if row:IsShown() then shown = shown + 1 end
	end
	check(shown == 3, "three sets")
	check(frame.rows[1].sub:GetText():find("worn", 1, true) ~= nil, "Main is worn")
	frame.rows[2].__scripts.OnClick(frame.rows[2], "RightButton")
	local menu = M.lastMenu
	check(menu and menu.items[1].text == "Travel", "context menu")
	for _, e in ipairs(menu.items) do
		if e.text == "Put into the bank" then check(not e.enabled, "bank entries off without the bank") end
	end
	M.Choose(menu, "New rule for this set")
	M.Advance(0.1)
	local Options = ns.Options
	local page = Options.pages.flat
	local ui = ns.DanpielUI
	check(page and page.frame:IsVisible() and ui.frame:IsShown() and ui.active == "dOutfits", "the rules open in the shared settings window")
	local rule = ns.char.rules[1]
	check(rule and rule.setName == "Travel" and Options.selected == rule, "a new rule for the set, selected")
	check(#page.list.__rows == 1, "one rule in the list")
	page.setDropdown:GenerateMenu()
	M.Choose(page.setDropdown.__lastMenu, "Fishing")
	check(rule.setName == "Fishing" and rule.setID == g.fishing, "set chosen")
	M.Click(page.addCondition)
	check(#rule.conditions == 2, "condition added")
	local row = page.conditionRows[2]
	check(row:IsShown(), "its row shows")
	row.type:GenerateMenu()
	M.Choose(row.type.__lastMenu, "Zone")
	check(rule.conditions[2].type == "zone" and row.box:IsShown() and not row.list:IsShown(), "zone takes text")
	M.state.zone, M.state.subzone = "Elwynn Forest", "Goldshire"
	M.Click(row.here)
	check(rule.conditions[2].value == "Goldshire", "the current zone")
	row.box:SetFocus()
	row.box:SetText("Goldshire, Stormwind")
	row.box:ClearFocus()
	check(rule.conditions[2].value == "Goldshire, Stormwind", "typed zones")
	row.type:GenerateMenu()
	M.Choose(row.type.__lastMenu, "Location type")
	check(rule.conditions[2].value == "party" and row.list:IsShown() and not row.box:IsShown(), "list value with a default")
	row.list:GenerateMenu()
	M.Choose(row.list.__lastMenu, "raid")
	check(rule.conditions[2].value == "raid", "value chosen")
	M.Click(row.negate)
	check(rule.conditions[2].negate == true, "negated")
	M.Click(row.remove)
	check(#rule.conditions == 1, "removed")
	M.Click(page.restoreCheck)
	check(rule.restore == false, "restore off")
	M.Click(page.enabledCheck)
	check(rule.enabled == false, "rule off")
	M.Click(page.autoCheck)
	check(ns.char.enabled == false, "automatic changes off")
	M.Click(page.autoCheck)
	check(ns.char.enabled == true, "and on")
	M.Click(page.deleteButton)
	check(#ns.char.rules == 0 and Options.selected == nil, "deleted")
	check(page.emptyText:IsShown() and not page.editor:IsShown(), "empty list")
	page.styleDropdown:GenerateMenu()
	local entries = page.styleDropdown.__lastMenu.items
	check(entries[1].text:find("not installed", 1, true) and not entries[1].enabled, "EllesmereUI greyed out")
	check(#entries == 2 and not env.SettingsPanel:IsShown(), "only custom settings")
	do
		local host = env.CreateFrame("Frame", nil, env.UIParent)
		ns.DanpielUI.actions["dOutfits"].run(host)
		check(page.frame:GetParent() == host, "editor in shared settings")
		Options:ShowWindow()
		check(page.frame:GetParent() == Options.window, "editor back in standalone window")
	end
	Options:SetStyle("blizzard")
	check(Options:Style() == "flat" and env.dOutfitsRulesFrame:IsShown(), "unsupported style ignored")
end)

test("the tab joins the row of the character window", function()
	Boot({ setup = Character })
	local sheet, row, Panel = env.CharacterFrame, env.CharacterFrameModeTabs, ns.Panel
	local tab = env.dOutfitsSheetTab
	local function Anchor()
		local point, relative, relativePoint, x, y = tab:GetPoint(1)
		return point, relative, relativePoint, x, y
	end
	local point, relative, relativePoint, x, y = Anchor()
	check(relative == env.CharacterFrameModeTab6 and point == "TOPLEFT" and relativePoint == "BOTTOMLEFT" and x == 0 and y == -2,
		"after the last tab, with the game's gap")
	check(tab.Icon:GetTexture() == ns.ICON and tab.__fill == 50 and tab:GetHeight() == 55, "the game's side tab with our icon")
	check(not tab.flat and not tab.horizontal, "down the side")

	-- A tab the game hides: ours moves up after the row is laid out again.
	env.CharacterFrameModeTab6:Hide()
	sheet:UpdateTabLayout()
	M.Advance(0.1)
	check(select(2, Anchor()) == env.CharacterFrameModeTab5, "after the last tab shown")

	-- GearSetImprover's tab hung after the row: ours goes after it, and never in a loop.
	local gsi = M.newWidget("Frame", "CharacterFrameModeTabGSI", row)
	gsi:SetSize(43, 55)
	gsi:SetPoint("TOPLEFT", env.CharacterFrameModeTab5, "BOTTOMLEFT", 0, -2)
	Panel:PlaceTab()
	check(select(2, Anchor()) == gsi, "after another addon's tab")
	gsi:ClearAllPoints()
	gsi:SetPoint("TOPLEFT", tab, "BOTTOMLEFT", 0, -2)
	Panel:PlaceTab()
	check(select(2, Anchor()) == env.CharacterFrameModeTab5, "that tab moved after ours: no loop")

	-- The list beside the window keeps clear of the side tabs.
	sheet:Show()
	M.Advance(0.1)
	sheet.__right, tab.__right, gsi.__right = 500, 548, 546
	M.MouseUp(tab, "LeftButton")
	local frame = Panel.frame
	check(frame:IsShown() and Panel.docked, "left click: the list, docked")
	check(select(4, frame:GetPoint(1)) == 52, "past the side tabs")
	check(tab:GetChecked() and tab.SelectedTexture:IsShown(), "the tab is selected")
	check(tab.Icon:GetTexture() == ns.ICON, "our icon stays when the game checks the tab")
	check(M.sound == 841, "the tab's sound")
	M.MouseUp(tab, "LeftButton")
	check(not frame:IsShown() and not tab:GetChecked(), "again: closed")
	M.MouseUp(tab, "RightButton")
	check(ns.Options:IsShown(), "right click: the rules")
	check(not frame:IsShown(), "and the list is left alone")
	sheet:Hide()
end)

test("EllesmereUI's bottom row: a flat tab with a label", function()
	Boot({ setup = Character })
	local sheet, row, Panel = env.CharacterFrame, env.CharacterFrameModeTabs, ns.Panel
	local tab = env.dOutfitsSheetTab
	-- What EllesmereUI does: the row under the window, every tab from the row's corner.
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", sheet, "BOTTOMLEFT", 12, 0)
	row:SetPoint("TOPRIGHT", sheet, "BOTTOMRIGHT", -12, 0)
	for i, other in ipairs(row.Tabs) do
		other:SetSize(80, 30)
		other:ClearAllPoints()
		other:SetPoint("TOPLEFT", row, "TOPLEFT", (i - 1) * 81, 0)
	end
	row.__scripts.OnSizeChanged(row)
	M.Advance(0.1)
	local point, relative, relativePoint, x, y = tab:GetPoint(1)
	check(tab.horizontal and tab.flat, "across, flat")
	check(relative == env.CharacterFrameModeTab6 and point == "TOPLEFT" and relativePoint == "TOPRIGHT" and x == 1 and y == 0,
		"after the last tab, with the row's gap")
	check(tab:GetHeight() == 30 and not tab.Background:IsShown() and tab.flatBack:IsShown(), "as high as the row, no side-tab art")
	check(not tab.flatLabel:IsShown() and tab:GetWidth() == 36, "no room past the window: the icon alone")
	row.__right = 1000
	Panel:PlaceTab()
	check(tab.flatLabel:IsShown() and tab.flatLabel:GetText() == "dOutfits" and tab:GetWidth() > 36, "room: icon and label")
	sheet:Show()
	sheet.__right, tab.__right = 500, 1000
	M.MouseUp(tab, "LeftButton")
	check(Panel.frame:IsShown() and select(4, Panel.frame:GetPoint(1)) == 4, "the list right by the window: the tabs are below it")
	check(tab.flatLine:IsShown() and not tab.SelectedTexture:IsShown(), "selected: the underline")
	sheet:Hide()
end)

test("EllesmereUI: the rules are a section of its panel", function()
	-- (without a choice: the shared window, and no section in EllesmereUI's panel)
	Boot({ setup = Character, eui = true })
	check(ns.Options:Style() == "flat" and M.euiRegistered == nil, "the shared window by default, with EllesmereUI too")
	Slash("rules")
	local ui = ns.DanpielUI
	check(ui.frame and ui.frame:IsShown() and ui.active == "dOutfits" and not M.euiPanel:IsShown(), "/dof rules opens the shared settings window")
	-- EllesmereUI's look chosen
	Boot({ setup = Character, eui = true, db = { style = "ellesmere" } })
	check(ns.Options:Style() == "ellesmere" and M.euiRegistered == 1, "EllesmereUI's look: registered at login")
	Slash("rules")
	check(M.euiPanel:IsShown(), "/dof rules opens EllesmereUI's panel")
	local page = ns.Options.pages.flat
	check(page and page.frame:GetParent() == ns.Ellesmere.host and page.frame:IsVisible(), "the page is in its tab")
	local r, gr, b = ns.Skin:AccentColor()
	check(math.abs(r - 0.86) < 0.01 and math.abs(gr - 0.65) < 0.01 and math.abs(b - 0.5) < 0.01, "EllesmereUI's accent color")
	M.state.combat = true
	M.euiPanel:Hide()
	ns.Options:Open()
	check(env.dOutfitsRulesFrame and env.dOutfitsRulesFrame:IsShown(), "in combat the addon's own window")
end)

test("saved variables are cleaned", function()
	Boot({ setup = Character, db = { style = "weird", chars = { ["Danpiel-Forever"] = {
		enabled = "yes",
		rules = { { id = "x", setName = 3, conditions = { { type = 5 }, { type = "mounted", value = {} } } }, "junk",
			{ id = 1, setName = "Travel", conditions = {} } },
		snapshot = { base = { [8] = { guid = 5 } }, put = {} },
		banked = { Travel = true, [3] = true },
		transmog = "yes",
		outfits = { { setName = "Travel", outfitID = 4, outfitName = "Riding" }, { setName = "Main", outfitID = "x" },
			"junk", { setID = 2, outfitID = -1 }, { outfitID = 5 }, { setID = 3, outfitID = 0, outfitName = 7 } },
		outfit = { base = "a", put = 4 },
	} } } })
	check(ns.db.style == nil, "unknown look dropped")
	check(ns.char.enabled == true, "bad flag back to the default")
	check(#ns.char.rules == 2, "two usable rules")
	local first = ns.char.rules[1] or { conditions = {} }
	check(first.setName == nil and #first.conditions == 1 and first.conditions[1].value == nil, "bad fields dropped")
	check(first.id ~= ns.char.rules[2].id, "IDs unique")
	check(ns.char.snapshot == nil, "broken snapshot dropped")
	check(ns.char.banked.Travel and ns.char.banked[3] == nil, "banked names")
	check(ns.char.transmog == true, "transmog flag back to the default")
	local outfits = ns.char.outfits
	check(#outfits == 2 and outfits[1].setName == "Travel" and outfits[2].setID == 3 and outfits[2].outfitID == 0
		and outfits[2].outfitName == nil, "usable set outfits kept")
	check(ns.char.outfit == nil, "broken outfit state dropped")
end)

test("slash commands", function()
	Boot({ setup = Character })
	Rule(g.travel, { { type = "mounted" } })
	Slash("status")
	check(Said("Automatic changes are on.") and Said("1. \"Travel\": Mounted"), "status")
	Slash("equip travel")
	M.Advance(1)
	check(M.usedSet == g.travel, "equip by name, any case")
	Slash("equip nothing")
	check(Said("No equipment set called \"nothing\""), "unknown set")
	Slash("bank Travel")
	check(Said("Open your bank first"), "bank needs the banker")
	Slash("off")
	check(ns.char.enabled == false, "off")
	Mount(true)
	M.HandEquip(g.boots, 8)
	M.Advance(3)
	check(M.Worn(8) == g.boots, "nothing changes while off")
	Slash("on")
	M.Advance(3)
	check(M.Worn(8) == g.ridingBoots, "on again: the rule works")
	Slash("")
	check(ns.Panel.frame:IsShown(), "/dof shows the list")
	Slash("help")
	check(Said("Commands:"), "help")
end)

-- The character with two transmog outfits, "City" shown.
local function Outfits()
	local c = Character()
	c.riding = M.NewOutfit("Riding")
	c.city = M.NewOutfit("City")
	M.HandOutfit(c.city)
	return c
end

test("transmog: the set's outfit goes on with it and the old one comes back", function()
	Boot({ setup = Outfits })
	check(ns.char.transmog == true, "on by default")
	Rule(g.travel, { { type = "mounted" } })
	ns.Transmog:SetForSet(g.travel, g.riding)
	M.Advance(1)
	check(M.outfitCalls == 0, "nothing on foot")
	Mount(true)
	M.Advance(3)
	check(M.W.activeOutfit == g.riding, "the riding outfit is shown")
	check(M.Worn(8) == g.ridingBoots, "and the travel set is on")
	check(Said("Transmog: \"Riding\"."), "said in the chat")
	check(ns.char.outfit and ns.char.outfit.base == g.city and ns.char.outfit.put == g.riding, "the old outfit is remembered")
	Mount(false)
	M.Advance(3)
	check(M.W.activeOutfit == g.city, "dismount: the old outfit is back")
	check(M.Worn(8) == g.boots, "and the old boots")
	check(ns.char.outfit == nil, "nothing more to put back")
	local calls = M.outfitCalls
	M.Advance(10)
	check(M.outfitCalls == calls, "and then it rests")
end)

test("transmog: an outfit the player changes by hand is left alone", function()
	Boot({ setup = Outfits })
	local festive = M.NewOutfit("Festive")
	Rule(g.travel, { { type = "mounted" } })
	ns.Transmog:SetForSet(g.travel, g.riding)
	Mount(true)
	M.Advance(3)
	M.HandOutfit(festive)
	M.Advance(3)
	check(M.W.activeOutfit == festive, "not taken back while the rule holds")
	Mount(false)
	M.Advance(3)
	check(M.W.activeOutfit == festive, "and not on dismount either")
	check(ns.char.outfit == nil, "forgotten")
end)

test("transmog: restore off, the gear itself, the higher rule", function()
	Boot({ setup = Outfits })
	local hat = M.NewSet("Hat", { [1] = g.hat })
	Rule(g.travel, { { type = "mounted" } })
	local swim = Rule(hat, { { type = "swimming" } }, { restore = false })
	ns.Transmog:SetForSet(g.travel, g.riding)
	ns.Transmog:SetForSet(hat, ns.Transmog.GEAR)
	Mount(true)
	M.Advance(3)
	check(M.W.activeOutfit == g.riding, "riding")
	M.state.swimming = true
	M.Fire("MIRROR_TIMER_START")
	M.Advance(3)
	check(M.W.activeOutfit == g.riding, "the swim rule is lower: its outfit waits")
	ns.Options:MoveRule(swim, -1)
	M.Advance(3)
	check(M.W.activeOutfit == 0 and Said("Transmog: your own gear."), "moved up: the gear itself")
	Mount(false)
	M.state.swimming = false
	M.Fire("MIRROR_TIMER_STOP")
	M.Advance(3)
	check(M.W.activeOutfit == 0, "the swim rule does not put things back: no outfit stays")
end)

test("transmog: a set put on from the list brings its outfit", function()
	Boot({ setup = Outfits })
	ns.Transmog:SetForSet(g.main, g.riding)
	ns.Panel:Toggle()
	M.Click(ns.Panel.frame.rows[1])
	M.Advance(3)
	check(M.usedSet == g.main and M.W.activeOutfit == g.riding, "set and outfit")
	ns.char.transmog = false
	M.HandOutfit(g.city)
	ns.Engine:EquipSet(g.main)
	M.Advance(3)
	check(M.W.activeOutfit == g.city, "the setting off: the outfit stays")
end)

test("transmog: on cooldown or in combat it waits, then comes", function()
	Boot({ setup = Outfits })
	Rule(g.travel, { { type = "mounted" } })
	ns.Transmog:SetForSet(g.travel, g.riding)
	M.outfitReady = M.now + 3
	Mount(true)
	M.Advance(1)
	check(M.W.activeOutfit == g.city, "on cooldown: not yet")
	M.Advance(5)
	check(M.W.activeOutfit == g.riding, "tried again")
	Mount(false)
	M.Advance(3)
	check(M.W.activeOutfit == g.city, "back")
	M.state.combat = true
	Mount(true)
	M.Advance(3)
	check(M.W.activeOutfit == g.city and M.outfitCallsInCombat == 0, "nothing asked in combat")
	M.state.combat = false
	M.Fire("PLAYER_REGEN_ENABLED")
	M.Advance(3)
	check(M.W.activeOutfit == g.riding, "after combat")
	Mount(false)
	M.Advance(3)
	check(M.W.activeOutfit == g.city, "back again")
	M.outfitReady = M.now + 2
	Mount(true)
	M.Advance(0.6)
	M.state.combat = true
	M.Advance(6)
	check(M.W.activeOutfit == g.city and M.outfitCallsInCombat == 0, "a change waiting on the cooldown is not asked in combat")
	M.state.combat = false
	M.Fire("PLAYER_REGEN_ENABLED")
	M.Advance(3)
	check(M.W.activeOutfit == g.riding, "it comes after combat")
	M.outfitReady = M.now + 1000
	Mount(false)
	M.Advance(15)
	check(Said("The transmog did not change to \"City\"."), "gives up after a few tries and says so")
	check(M.W.activeOutfit == g.riding, "the outfit stays")
end)

test("transmog: the game refuses it to addons", function()
	Boot({ setup = Outfits })
	Rule(g.travel, { { type = "mounted" } })
	ns.Transmog:SetForSet(g.travel, g.riding)
	M.state.outfitBlocked = true
	Mount(true)
	M.Advance(3)
	check(ns.Transmog.blocked and Said("does not let addons change the transmog"), "noticed and said")
	check(M.Worn(8) == g.ridingBoots, "the set still goes on")
	local calls = M.outfitCalls
	Mount(false)
	M.Advance(3)
	Mount(true)
	M.Advance(10)
	check(M.outfitCalls == calls, "not asked again")
	ns.Options:Open()
	local page = ns.Options.pages.flat
	page.outfitDropdown:GenerateMenu()
	local items = page.outfitDropdown.__lastMenu.items
	check(items[2] and not items[2].enabled and items[2].text:find("does not let addons", 1, true), "the menu says why")
	check(not page.transmogCheck:IsEnabled(), "the setting is greyed out")
end)

test("transmog: chosen on the rules page", function()
	Boot({ setup = Outfits })
	M.NewOutfit("Trial", { event = true })
	local rule = Rule(g.travel, { { type = "mounted" } })
	Mount(true)
	M.Advance(3)
	check(M.W.activeOutfit == g.city and M.outfitCalls == 0, "no outfit chosen: the transmog is left alone")
	ns.Options:Open()
	ns.Options:Select(rule)
	local page = ns.Options.pages.flat
	local dropdown = page.outfitDropdown
	check(dropdown:IsShown() and dropdown:IsEnabled(), "the transmog menu of the rule")
	dropdown:GenerateMenu()
	local texts = {}
	for _, e in ipairs(dropdown.__lastMenu.items) do texts[#texts + 1] = e.text end
	check(table.concat(texts, "|") == "no change|your own gear (no transmog)|Riding|City", "the outfits, without Trial of Style")
	check(dropdown.__lastMenu.items[1].selected, "no change chosen")
	M.Choose(dropdown.__lastMenu, "Riding")
	check(ns.Transmog:Choice(g.travel) == g.riding and ns.char.outfits[1].setName == "Travel", "stored for the set")
	M.Advance(3)
	check(M.W.activeOutfit == g.riding, "the rule holds: it goes on at once")
	local other = Rule(g.travel, { { type = "swimming" } })
	ns.Options:Select(other)
	dropdown:GenerateMenu()
	local riding
	for _, e in ipairs(dropdown.__lastMenu.items) do
		if e.text == "Riding" then riding = e end
	end
	check(riding and riding.selected, "another rule with the set shows the same outfit")
	M.Click(page.transmogCheck)
	check(ns.char.transmog == false and ns.char.outfit == nil, "the setting off")
	check(page.outfitNote:GetText():find("off in the settings below", 1, true), "the rule says it is off")
	M.Click(page.transmogCheck)
	check(ns.char.transmog == true, "on again")
	dropdown:GenerateMenu()
	M.Choose(dropdown.__lastMenu, "no change")
	check(#ns.char.outfits == 0 and ns.Transmog:ForSet(g.travel) == nil, "no change: the choice is removed")
	ns.char.rules[1].setID, ns.char.rules[1].setName = nil, nil
	ns.char.rules[2].setID, ns.char.rules[2].setName = nil, nil
	ns.Options:Select(other)
	check(not dropdown:IsEnabled(), "a rule without a set has no transmog to choose")
end)

test("transmog: outfits renamed or made again are still found", function()
	Boot({ setup = Outfits })
	ns.Transmog:SetForSet(g.travel, g.riding)
	M.W.outfits[1].name = "Riding Gear"
	check(ns.Transmog:ForSet(g.travel) == g.riding and ns.char.outfits[1].outfitName == "Riding Gear", "renamed: same ID")
	table.remove(M.W.outfits, 1)
	local again = M.NewOutfit("Riding Gear")
	check(ns.Transmog:ForSet(g.travel) == again, "deleted and made again: found by name")
	table.remove(M.W.outfits, 2)
	check(ns.Transmog:ForSet(g.travel) == nil, "gone: the set leaves the transmog alone")
	M.state.transmog = false
	check(not ns.Transmog:IsAvailable(), "transmog off in the game")
end)

test("ruRU", function()
	Boot({ setup = Character, locale = "ruRU" })
	check(ns.Quote("Рыбалка") == "«Рыбалка»", "quotes")
	check(ns.Engine.STATE_TEXT.idle:find("не выполняется", 1, true) ~= nil, "texts")
	check(ns.Fold("ОРГРИММАР Ёж") == "оргриммар ёж", "fold")
	Rule(g.travel, { { type = "mounted" } })
	Mount(true)
	M.Advance(3)
	check(Said("«Travel» (Верхом)"), "announce in Russian")
end)

test("Retail client", function()
	Boot({ setup = Character, toc = 120100 })
	check(not ns.isForever, "not Forever")
	Rule(g.travel, { { type = "mounted" } })
	Mount(true)
	M.Advance(3)
	check(M.Worn(8) == g.ridingBoots, "works the same")
	local tab = env.dOutfitsSheetTab
	local _, relative, relativePoint = tab:GetPoint(1)
	check(tab and not tab.native and relative == env.CharacterFrame and relativePoint == "TOPRIGHT", "no row of tabs: a tab beside the window")
	tab.__scripts.OnClick(tab, "LeftButton")
	check(ns.Panel.frame:IsShown() and tab:GetChecked(), "it opens the list")
end)

------------------------------------------------------------------------

for _, t in ipairs(tests) do
	current = t.name
	local ok, err = xpcall(t.fn, debug.traceback)
	if not ok then
		failed = failed + 1
		print("ERROR [" .. t.name .. "] " .. tostring(err))
	end
	for _, line in ipairs(M.chat or {}) do
		if line:find("error, please report it", 1, true) or line:find("ошибка, сообщите", 1, true) then
			failed = failed + 1
			print("ADDON ERROR [" .. t.name .. "] " .. line)
		end
	end
end

print(string.format("%d tests, %d checks, %d failed", #tests, checks, failed))
os.exit(failed == 0 and 0 or 1)

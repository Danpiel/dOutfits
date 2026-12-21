-- The rules as a text to copy: for another character or another player. A rule goes with the name of
-- its set (a set's ID belongs to one character), its conditions and its switches; the transmog
-- outfits stay behind, they are the character's own.
--
-- The text is "!DOF1!", how the rest is packed ("z" compressed, "r" not) and Base64 of a small
-- self-describing format. Nothing in it is ever run as code, and every rule read from it goes
-- through the same checks as the saved ones (ns.SanitizeRule).

local _, ns = ...
local L = ns.L

local Share = {}
ns.Share = Share

local HEADER = "!DOF1!"
local MAX_DEPTH, MAX_NODES = 8, 20000
local MAX_RULES = 200

------------------------------------------------------------------------
-- Values as text
------------------------------------------------------------------------

local function Write(out, value)
	local kind = type(value)
	if kind == "string" then
		out[#out + 1] = "s" .. #value .. ":" .. value
	elseif kind == "number" then
		out[#out + 1] = string.format("n%.14g;", value)
	elseif kind == "boolean" then
		out[#out + 1] = value and "T" or "F"
	elseif kind == "table" then
		out[#out + 1] = "t"
		for key, item in pairs(value) do
			Write(out, key)
			Write(out, item)
		end
		out[#out + 1] = "}"
	else
		error("not a value to share: " .. kind)
	end
end

-- Reads one value of the text at state.pos; an error for anything out of place.
local function Read(state, depth)
	state.nodes = state.nodes + 1
	assert(state.nodes <= MAX_NODES and depth <= MAX_DEPTH, "too much data")
	local data, pos = state.data, state.pos
	local tag = data:sub(pos, pos)
	if tag == "s" then
		local length, start = data:match("^(%d+):()", pos + 1)
		length = tonumber(length)
		assert(length and start + length - 1 <= #data, "malformed string")
		state.pos = start + length
		return data:sub(start, start + length - 1)
	elseif tag == "n" then
		local number, after = data:match("^([%-%d%.e%+]+);()", pos + 1)
		state.pos = after
		return assert(tonumber(number), "malformed number")
	elseif tag == "T" or tag == "F" then
		state.pos = pos + 1
		return tag == "T"
	elseif tag == "t" then
		state.pos = pos + 1
		local result = {}
		while data:sub(state.pos, state.pos) ~= "}" do
			local key = Read(state, depth + 1)
			assert(type(key) == "string" or type(key) == "number", "malformed key")
			result[key] = Read(state, depth + 1)
		end
		state.pos = state.pos + 1
		return result
	end
	error("unexpected data")
end

------------------------------------------------------------------------
-- Base64, for a client without C_EncodingUtil
------------------------------------------------------------------------

local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function ToBase64(data)
	if C_EncodingUtil and C_EncodingUtil.EncodeBase64 then
		return C_EncodingUtil.EncodeBase64(data)
	end
	local out = {}
	for i = 1, #data, 3 do
		local a, b, c = data:byte(i, i + 2)
		local n = a * 65536 + (b or 0) * 256 + (c or 0)
		for j = 0, 3 do
			local index = math.floor(n / 64 ^ (3 - j)) % 64 + 1
			out[#out + 1] = (j == 2 and not b or j == 3 and not c) and "=" or ALPHABET:sub(index, index)
		end
	end
	return table.concat(out)
end

local function FromBase64(text)
	if C_EncodingUtil and C_EncodingUtil.DecodeBase64 then
		return C_EncodingUtil.DecodeBase64(text)
	end
	assert(#text % 4 == 0 and text:find("^[%w%+/]*=?=?$"), "broken Base64")
	local out = {}
	for i = 1, #text, 4 do
		local n, padding = 0, 0
		for j = i, i + 3 do
			local char = text:sub(j, j)
			padding = padding + (char == "=" and 1 or 0)
			n = n * 64 + (char == "=" and 0 or ALPHABET:find(char, 1, true) - 1)
		end
		out[#out + 1] = string.char(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256):sub(1, 3 - padding)
	end
	return table.concat(out)
end

------------------------------------------------------------------------
-- Rules
------------------------------------------------------------------------

-- The character's rules as a text.
function Share.Export()
	local rules = {}
	for index, rule in ipairs(ns.Engine:Rules()) do
		ns.Engine:RuleSetID(rule) -- the set may have a new name by now
		local conditions = {}
		for i, condition in ipairs(rule.conditions) do
			conditions[i] = { type = condition.type, negate = condition.negate, value = condition.value }
		end
		rules[index] = { setName = rule.setName, enabled = rule.enabled, restore = rule.restore, conditions = conditions }
	end
	local out = {}
	Write(out, { addon = "dOutfits", rules = rules })
	local data, mode = table.concat(out), "r"
	if C_EncodingUtil and C_EncodingUtil.CompressString and C_EncodingUtil.DecompressString then
		local ok, compressed = pcall(C_EncodingUtil.CompressString, data)
		if ok and type(compressed) == "string" then
			data, mode = compressed, "z"
		end
	end
	return HEADER .. mode .. ToBase64(data)
end

-- A name from the text goes on screen: no escape sequences, no line breaks, not endless.
local function CleanText(text)
	return type(text) == "string" and text:gsub("[%c|]", ""):sub(1, 300) or text
end

-- The rules of a text, as they are in the text, or nil and what is wrong with it.
function Share.Parse(text)
	text = tostring(text or ""):gsub("%s", "")
	if text:sub(1, #HEADER) ~= HEADER then
		return nil, L["The text does not contain dOutfits rules."]
	end
	local ok, data = pcall(function()
		local mode = text:sub(#HEADER + 1, #HEADER + 1)
		local payload = FromBase64(text:sub(#HEADER + 2))
		if mode == "z" then
			payload = C_EncodingUtil.DecompressString(payload)
		else
			assert(mode == "r", "unknown packing")
		end
		local state = { data = payload, pos = 1, nodes = 0 }
		local value = Read(state, 0)
		assert(state.pos == #payload + 1, "trailing data")
		return value
	end)
	if not ok then
		return nil, L["The text is damaged or incomplete."]
	end
	if type(data) ~= "table" or data.addon ~= "dOutfits" or type(data.rules) ~= "table" or #data.rules == 0 then
		return nil, L["The text does not contain dOutfits rules."]
	end
	local rules = {}
	for index = 1, math.min(#data.rules, MAX_RULES) do
		local rule = data.rules[index]
		if type(rule) == "table" then
			local conditions = {}
			for _, condition in ipairs(type(rule.conditions) == "table" and rule.conditions or {}) do
				if type(condition) == "table" then
					conditions[#conditions + 1] = { type = condition.type, negate = condition.negate, value = CleanText(condition.value) }
				end
			end
			rules[#rules + 1] = { setName = CleanText(rule.setName), enabled = rule.enabled, restore = rule.restore, conditions = conditions }
		end
	end
	return rules
end

-- Takes parsed rules over: under the rules that are there, or in their place. Returns how many
-- they are and the names of the sets this character does not have.
function Share.Take(rules, replace)
	local char = ns.char
	if replace then
		for _, rule in ipairs(char.rules) do
			ns.Engine.suspended[rule.id] = nil
		end
		char.rules = {}
	end
	local missing, seen, first = {}, {}, nil
	for _, rule in ipairs(rules) do
		local new = ns.SanitizeRule(rule, char)
		char.rules[#char.rules + 1] = new
		first = first or new
		if new.setName and not ns.Engine:RuleSetID(new) and not seen[new.setName] then
			seen[new.setName] = true
			missing[#missing + 1] = new.setName
		end
	end
	ns.Options.selected = first
	ns.Engine:RulesChanged()
	ns.Options:Refresh()
	return #rules, missing
end

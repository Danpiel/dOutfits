-- EllesmereUI integration. In the EllesmereUI look (the default with EllesmereUI installed) the
-- rules are a section of EllesmereUI's settings panel, added through its plugin API
-- (EllesmereUI/PLUGINS_API.md): one module with one tab. The tab shows the same page frame as the
-- addon's own window; the frame moves into the tab when the tab is shown and back when the window
-- opens. EllesmereUI's panel does not open in combat: Options falls back to the window then. In
-- the other looks the section is not added; a section added before the look was changed stays
-- until the interface reloads and keeps working. The list of sets takes EllesmereUI's accent color
-- and font through Skin.lua. Calls into EllesmereUI are wrapped in pcall: a change there must not
-- break the addon.

local _, ns = ...
local L = ns.L

local Ellesmere = {}
ns.Ellesmere = Ellesmere

local Page = ns.Page

local PLUGIN_ID = "dOutfits"
local MODULE_KEY = "rules"
-- EllesmereUI's panel draws one unit per screen pixel and sizes its text for that; the page is
-- laid out for the normal UI scale, so the tab shows it enlarged to match EllesmereUI's text.
local SCALE = 1.25

local function GetAPI()
	local eui = _G.EllesmereUI
	if type(eui) == "table" and type(eui.RegisterPlugin) == "function" then
		return eui
	end
end

-- EllesmereUI is installed and takes plugins.
function Ellesmere:IsAvailable()
	return GetAPI() ~= nil
end

-- Shows the page in the tab, called whenever EllesmereUI shows the tab.
function Ellesmere:ShowHost(host)
	if host:IsVisible() and ns.char then
		ns.Options:ShowEmbedded(host)
	end
end

-- Builds the tab: the page, enlarged and centered.
function Ellesmere:BuildPage(parent, yOffset)
	yOffset = yOffset or 0
	local height = Page.HEIGHT * SCALE - yOffset + 12
	local api = GetAPI()
	if api and type(api.IsSearchPrebuild) == "function" and api.IsSearchPrebuild() then
		return height -- the search's hidden pass: nothing of ours to index
	end

	local host = CreateFrame("Frame", nil, parent)
	host:SetScale(SCALE)
	host:SetSize(Page.WIDTH, Page.HEIGHT)
	host:SetPoint("TOP", parent, "TOP", 0, yOffset / SCALE)
	host:SetScript("OnShow", ns.Guard(function(frame)
		Ellesmere:ShowHost(frame)
	end))
	self.host = host
	self:ShowHost(host)
	return height
end

-- Adds the section to EllesmereUI's panel, once. False without EllesmereUI or if it refuses.
function Ellesmere:Register()
	if self.registered then
		return true
	end
	local api = GetAPI()
	if not api then
		return false
	end
	local ok, registered = pcall(api.RegisterPlugin, PLUGIN_ID, {
		label = "dOutfits",
		modules = {
			{
				key = MODULE_KEY,
				title = L["Outfits"],
				description = L["Equipment sets that go on by themselves: on a mount, with a fishing pole, in water, in a dungeon."]
					.. "  |cFF999999" .. ns.version .. "|r",
				pages = { L["Rules"] },
				buildPage = function(_, parent, yOffset)
					return Ellesmere:BuildPage(parent, yOffset)
				end,
				onPageCacheRestore = function()
					if Ellesmere.host then
						Ellesmere:ShowHost(Ellesmere.host)
					end
				end,
				-- The page is the addon's own frame, not EllesmereUI widgets: nothing to index.
				searchPrebuild = false,
			},
		},
	})
	self.registered = (ok and registered == true) or false
	return self.registered
end

-- At login, when every addon is loaded.
function Ellesmere:Init()
	if ns.Options:Style() == "ellesmere" then
		self:Register()
	end
end

-- Opens EllesmereUI's panel on the rules; false when it is not there or cannot open (combat).
function Ellesmere:Open()
	local api = GetAPI()
	if not api or type(api.OpenPlugin) ~= "function" or InCombatLockdown() or not self:Register() then
		return false
	end
	local ok, opened = pcall(api.OpenPlugin, PLUGIN_ID, MODULE_KEY)
	return ok and opened == true
end

-- Closes EllesmereUI's panel if it shows the rules.
function Ellesmere:Close()
	local api, host = GetAPI(), self.host
	if api and host and host:IsVisible() and type(api.Hide) == "function" then
		pcall(api.Hide, api)
	end
end

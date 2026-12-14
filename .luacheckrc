-- luacheck for dOutfits (Lua 5.1). Run from the repository root: luacheck .
std = "lua51"
max_line_length = false
exclude_files = { "tests/", "tools/", ".release/" }
-- Style only: unused arguments, shadowed upvalues
ignore = { "212", "431", "432" }

-- What the addon defines: slash commands, the addon compartment, its namespace and saved variables.
globals = {
	"dOutfitsDB", "SLASH_DOUTFITS1", "SLASH_DOUTFITS2", "SlashCmdList", "UISpecialFrames",
	"dOutfits_OnAddonCompartmentClick", "dOutfits_OnAddonCompartmentEnter", "dOutfits_OnAddonCompartmentLeave",
	"_G",
}

-- The game's API the addon uses. Every one of them exists on WoW Forever 1.60 and on Retail 12.x;
-- InterfaceOptions* are fallbacks for clients without the Settings panel.
read_globals = {
	"BackdropTemplateMixin", "C_AddOns", "C_Bank", "C_Container", "C_EquipmentSet", "C_Housing", "C_Item",
	"C_PaperDollInfo", "C_SpecializationInfo", "C_Spell", "C_Timer", "C_UnitAuras", "ClearCursor",
	"CreateDataProvider", "CreateFont", "CreateFrame", "CreateScrollBoxListLinearView", "CursorHasItem", "Enum",
	"GameTooltip", "GetBuildInfo", "GetCursorInfo", "GetInventoryItemID", "GetInventoryItemLink", "GetLocale",
	"GetMinimapZoneText", "GetNumShapeshiftForms", "GetRealZoneText", "GetRealmName", "GetShapeshiftForm",
	"GetShapeshiftFormInfo", "GetSubZoneText", "GetTime", "GetZoneText", "HideUIPanel", "InCombatLockdown",
	"InterfaceOptionsFrame", "InterfaceOptionsFrame_OpenToCategory", "InterfaceOptions_AddCategory", "IsFlying",
	"IsInGroup", "IsInInstance", "IsInRaid", "IsIndoors", "IsInventoryItemLocked", "IsMounted", "IsResting",
	"IsShiftKeyDown", "IsStealthed", "IsSubmerged", "IsSwimming", "ItemLocation", "MenuUtil", "Mixin",
	"PickupInventoryItem", "STANDARD_TEXT_FONT", "ScrollBoxConstants", "ScrollUtil", "Settings", "SettingsPanel",
	"UIParent", "UnitCastingInfo", "UnitChannelInfo", "UnitClass", "UnitFullName", "UnitIsDeadOrGhost",
	"UnitIsPVP", "UnitOnTaxi", "WOW_PROJECT_CAMELOT", "WOW_PROJECT_ID", "issecretvalue", "tinsert",
	"CharacterFrame", "EllesmereUI", "C_XMLUtil", "PlaySound", "SOUNDKIT", "hooksecurefunc", "C_TransmogOutfitInfo",
	"NUM_BAG_SLOTS", "NUM_TOTAL_EQUIPPED_BAG_SLOTS", "NUM_BANKBAGSLOTS", "BACKPACK_CONTAINER", "KEYRING_CONTAINER",
}

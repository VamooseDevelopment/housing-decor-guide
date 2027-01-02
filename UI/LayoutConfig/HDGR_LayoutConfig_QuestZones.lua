-- HDGR_LayoutConfig_QuestZones.lua
-- ============================================================================
-- Decor Quests, By Zone: what the third view puts in the grid of HDGR_LayoutConfig_DecorQuests.lua.
--   decorQuestsListPanel      (its) the zones and their map button; the search, the filters and the count serve all three
--   questZonesPagePanel       the zone's name, its map with a pin to each giver, its decor in pictures
--   questZonesBoxPanel        at the right: who to go to, nearest first, and the quests they give
--   questZonesPickPanel       along the foot: the picked quest, and the decor it leads to
-- What shows when, and the sizes that move, are UI/HDGR_Selectors_QuestZones.lua.

HDG = HDG or {}
local LC  = HDG.LayoutConfig
local C   = HDG.Constants
local P   = C.QUEST_STAGE
local S   = C.ZONE_STAGE
local Kit = HDG.StageLayout
local _section, _button, _label = Kit.Section, Kit.Button, Kit.Label

local _panel = Kit.PanelsOf("decorQuests")
_panel("questZonesPagePanel", "page", 14, "decorQuests.hasZone")
_panel("questZonesBoxPanel",  "box",  24, "decorQuests.hasZone")
_panel("questZonesPickPanel", "foot", 24, "decorQuests.hasZonePick")

-- ===== The side ==============================================================

LC.widgets["decorQuestsListPanel.zoneList"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "dq.list",
    binding = "decorQuests.zoneRows", rowKind = "questZoneListRow", spacing = 1, order = 3,
    visible = "decorQuests.isViewMode_zone",
}
_button("decorQuestsListPanel.mapZonesBtn", "dq.sideFoot", 11, {
    tooltip = { recipe = "DqMapZones" }, font = "small", width = "fill",
    binding = { text = "decorQuests.mapZonesLabel" }, visible = "decorQuests.hasZonePlaces",
})

-- ===== The page ==============================================================

_section("dz.page",      "questZonesPagePanel", 10, { layout = "vertical", gap = "sm", padding = { top = 17, right = 16, bottom = S.TILES_FOOT, left = 16 } })
_section("dz.pageName",  "dz.page", 10, { layout = "horizontal", height = 26, gap = 6, padding = { top = 0, right = 4, bottom = 0, left = 8 } })
_section("dz.pageWords", "dz.page", 20, { layout = "vertical", height = 38, gap = "sm", padding = { top = 0, right = P.BOX_WIDTH, bottom = 0, left = 8 } })
_section("dz.mapRow",    "dz.page", 30, { layout = "horizontal", height = S.MAP_HEIGHT, padding = { top = 0, right = 0, bottom = 0, left = 4 } })
_section("dz.tiles",     "dz.page", 40, { layout = "horizontal", visible = "decorQuests.hasZonePick", padding = { top = 2, right = 0, bottom = 0, left = 4 } })
_label("questZonesPagePanel.title", "dz.pageName", 10, {
    font = "title", role = "HeadingOnPicture", width = "fill", height = 26, wrap = false, shrink = 12, binding = "decorQuests.zoneName",
})
_button("questZonesPagePanel.mapAllBtn", "dz.pageName", 20, {
    tooltip = { recipe = "DqMapZone" }, binding = { text = "decorQuests.mapZoneText" }, visible = "decorQuests.canMapZone",
})
_label("questZonesPagePanel.continent", "dz.pageWords", 10, {
    font = "body", role = "TextOnPicture", width = "fill", height = 16, wrap = false, binding = "decorQuests.zoneContinent",
})
_label("questZonesPagePanel.collected", "dz.pageWords", 20, {
    font = "body", role = "TextOnPicture", width = "fill", height = 18, wrap = false, binding = "decorQuests.zoneCollected",
})
LC.widgets["questZonesPagePanel.map"] = {
    tooltip = false,
    kind = "zoneMap", ["in"] = "dz.mapRow", width = S.MAP_WIDTH, height = S.MAP_HEIGHT, order = 10,
    binding = { zone = "decorQuests.zoneMap" },
}
LC.widgets["questZonesPagePanel.tiles"] = {
    tooltip = false,
    kind = "cardGrid", ["in"] = "dz.tiles", skin = "Bare", cellKind = "questZoneTile",
    width = P.TILES_WIDTH, height = "fill",
    cellSize = 150, cellHeight = S.TILE_MIN, cellSpacing = S.TILE_GAP, rowSpacing = S.TILE_GAP, fixedGutter = true,
    order = 10,
    binding = { items = "decorQuests.zoneTiles", cellSize = "decorQuests.zoneTileWidth",
                cellHeight = "decorQuests.zoneTileHeight", columns = "decorQuests.zoneTileColumns" },
}

-- ===== The box at the right ==================================================

Kit.Overlay("dz.box", "questZonesBoxPanel", "plaque", {})
_section("dz.boxBody", "dz.box",     10, { layout = "vertical", gap = "sm", padding = { top = 9, right = 7, bottom = 10, left = 9 } })
_section("dz.boxHead", "dz.boxBody", 10, { layout = "horizontal", height = 24 })
_label("questZonesBoxPanel.title", "dz.boxHead", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 24, wrap = false, binding = "decorQuests.zoneBoxTitle",
})
LC.widgets["questZonesBoxPanel.rows"] = {
    tooltip = false,
    kind = "scrollbox", ["in"] = "dz.boxBody", skin = "Bare",
    binding = "decorQuests.zoneBoxRows", rowKind = "questZoneBoxRow", spacing = 0, order = 20,
    width = "fill", height = "fill", zebra = false,
}

-- ===== The box along the foot ================================================

Kit.Overlay("dz.pick", "questZonesPickPanel", "plaque", { padding = { top = 0, right = 16, bottom = 15, left = 16 } })
_section("dz.pickOpen", "dz.pick", 10, { layout = "horizontal", padding = 13, gap = 14 })
LC.widgets["questZonesPickPanel.picture"] = {
    tooltip = false,
    kind = "pictureWall", ["in"] = "dz.pickOpen", cellKind = "questZonePicture", gap = 0,
    width = S.PICTURE_WIDTH, height = S.PICTURE, order = 10,
    binding = "decorQuests.zonePictures",
}
_section("dz.pickBody",    "dz.pickOpen", 20, { layout = "vertical", gap = "sm" })
_section("dz.pickActions", "dz.pickBody", 30, { layout = "horizontal", height = 24, gap = 5 })
_label("questZonesPickPanel.title", "dz.pickBody", 10, {
    font = "subheading", role = "TextHeading", width = "fill", height = 22, wrap = false, shrink = 11, binding = "decorQuests.zoneFootTitle",
})
_label("questZonesPickPanel.text", "dz.pickBody", 20, {
    font = "body", justifyV = "TOP", wrap = true, width = "fill", height = "fill", binding = "decorQuests.zoneFootText",
})
_button("questZonesPickPanel.waypointBtn", "dz.pickActions", 10, {
    tooltip = false, font = "small", width = "fill", variant = "primary", binding = { text = "decorQuests.zoneWayText" }, visible = "decorQuests.hasZoneWay",
})
_button("questZonesPickPanel.mapBtn", "dz.pickActions", 20, {
    tooltip = false, font = "small", width = "fill", text = "locale:COMMON_MAP", visible = "decorQuests.hasZoneSpot",
})
_button("questZonesPickPanel.trackBtn", "dz.pickActions", 30, {
    tooltip = false, font = "small", width = "fill", binding = { text = "decorQuests.zoneTrackText", active = "decorQuests.zoneTrackOn" }, visible = "decorQuests.canTrackZone",
})

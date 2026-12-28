HDG = HDG or {}
HDG.Constants = {
    ADDON_NAME = "HousingDecorGuide",
    -- HDG->HDGR migration schema. Bumps force the migration to RE-RUN (its steps
    -- are idempotent + self-repairing): v2 = per-char professions skillLevels->skillLines
    -- + name/realm parse; v3 = craft/lumber history ordered oldest-first (newest renders
    -- at top, matching the live *_HISTORY_PUSH append-at-end convention);
    -- v4 = collections transformed to the HDGR style model (curatedItems->items array,
    -- snapshot->snapshot type, query-only->smartset, crates dropped);
    -- v5 = re-key migrated snapshots/smartsets to the "snapshot:"/"smartset:" id prefix
    -- (the landing + Detail route by id prefix, not def.type);
    -- v6 = drop library-type collections (empty curated templates + player saves);
    -- v7 = Furnishings model: crates -> sets, version.rooms -> account.rooms +
    --      layout placements (docs/crate-redesign/10-FINAL-MODEL.md);
    -- v9 = account.recipes retired: learned state is each character's knownRecipes
    --      (docs/LEARNED_STATE_SSOT_PLAN_2026-10-25.md).
    -- v10 = Decor Quests: a ladder's pick is the quest picked, not its place; the tracker's
    --      shown flag is per character (docs/DECOR_QUESTS_UX_REVIEW_2026-10-29.md B1, R2).
    SCHEMA_VERSION = 10,
    -- 12.2 housing (PTR): decor copy/paste and its HOUSING_DECOR_PASTE_SUCCESS exist only on
    -- build >= 120200. Paste capture gates on this; false on live 12.1.7, so nothing of it
    -- registers there. Remove the gate when 12.2 is live.
    IS_122 = (select(4, GetBuildInfo())) >= 120200,  -- exception(boundary): client build read at file load
    -- Seconds after letting go of pasted copies before HDG checks which still exist (12.2;
    -- the probe saw every copy standing at this wait, 2026-12-19).
    PASTE_CHECK_DELAY = 0.5,
    -- Standard icon crop (trims the baked border off square item icons).
    -- Consumed via SetTexCoord(unpack(HDG.Constants.ICON_CROP)) (hygiene A6).
    ICON_CROP = { 0.08, 0.92, 0.08, 0.92 },
    -- The player character measured in HDGR_PetSizeDB's units. The pet tooltip
    -- states a height against it, because a number in model units means nothing
    -- until it has something a player already has an eye for beside it.
    PET_CHARACTER_HEIGHT = 2.242,
    -- Generic bullet/blip dot glyph (tone varies per site; the atlas never does).
    BULLET_DOT_ATLAS = "PlayerPartyBlip",
    FAVORITE_ATLAS   = "delves-scenario-heart-icon",   -- ships pre-tinted red
    BLUEPRINT_REQUEST_TIMEOUT = 30,  -- s; big manifests take 5-10s, and some requests are silently dropped (no event at all)
    -- Currencies shown inline on the detail cost badge before "+N more". The
    -- badge shares a 22px band with the fit verdict, and a real build priced in
    -- 11 currencies ran off the panel's right edge; the hover tooltip carries
    -- the full list, so the badge only needs enough to read as "a price".
    BLUEPRINT_COST_BADGE_MAX = 3,
    -- Library (design 2026-09-11): one table drives the chip widgets, the chip
    -- selectors and the controller clicks; likewise for the sortable columns.
    -- Column widths are the header-button widths AND the row anchors.
    -- `firstDir` is the direction a column sorts when it BECOMES the sort column
    -- (text reads ascending, dates newest-first). It lives here so the reducer,
    -- the header selectors and the widgets all read one declaration.
    BLUEPRINT_LIBRARY_CHIPS = {
        { value = "all",    label = "All"     },
        { value = "pasted", label = "Pasted"  },
        { value = "mine",   label = "Mine"    },
        -- "Auto saves", not "Backups": the tick box beside these chips says
        -- "Hide automatic saves" and the picker tags the rows AUTO, so the chip
        -- that shows only them says the same thing. (The picker's own group
        -- header still reads "Backups" -- that string is the server's, not ours.)
        { value = "backup", label = "Auto saves" },
    },
    -- The inspector's item list: one table for the row factory's anchors and the
    -- header labels above the list, so a heading can never drift off its column.
    -- x is from the row's left edge; `align` is the cell's justification.
    -- Need is centred with clear air before Source: right-aligned against it,
    -- the owned tick read as part of the vendor's name (in game 2026-11-15).
    BLUEPRINT_CONTENT_COLUMNS = {
        { col = "name",   label = "Item",   x = 16,  width = 250, align = "LEFT" },
        { col = "have",   label = "Have",   x = 270, width = 56,  align = "RIGHT" },
        { col = "need",   label = "Need",   x = 334, width = 44,  align = "CENTER" },
        { col = "source", label = "Source", x = 392, width = 124, align = "LEFT" },
    },
    -- Width of the select-all tick that sits in the Library's header row, ahead
    -- of the Name heading (which gives up this much plus the row's gap).
    BLUEPRINT_LIBRARY_TICK_ALL_WIDTH = 20,
    BLUEPRINT_LIBRARY_COLUMNS = {
        { col = "name",    label = "Name",    width = 320, firstDir = "asc"  },
        { col = "source",  label = "Source",  width = 64,  firstDir = "asc"  },
        { col = "type",    label = "Type",    width = 70,  firstDir = "asc"  },
        { col = "date",    label = "Date",    width = 100, firstDir = "desc" },
        -- Note earns the fifth column because it is the only field a player
        -- cannot read without selecting the row one at a time; name, source,
        -- type and date are all legible at a glance.
        { col = "note",    label = "Note",    width = 250, firstDir = "asc"  },
    },
    -- Catalog row schema version. Bump when the observer row shape changes.
    -- No migration needed -- catalog is fully re-fetched from C_HousingCatalog on every sweep.
    CATALOG_SCHEMA_VERSION = 4,   -- 4 (2026-09-13): dropped the never-read categoryIDs / subcategoryIDs / customizations / dyeIDs / variants / dataTags / dataTagsLabel row fields
    -- Seconds after HOUSE_DECOR_ADDED_TO_CHEST before checking that the decor's row
    -- turned collected. The storage entry event that flips it lands in the same
    -- burst (same second, live 12.1.5), so this leaves it room without a visible lag.
    DECOR_ARRIVAL_CHECK_DELAY = 1.0,
    -- Seconds after login (or /reload) before a zone alert loads a cold catalog:
    -- login is when every addon loads and the client is busiest (owner 2026-10-22).
    ZONE_ALERT_LOGIN_DELAY = 30,
    -- Atlas for snapshot ("All Placed Decor") cards -- the decorate-mode house glyph.
    SNAPSHOT_ICON_ATLAS = "decor-controls-decoratemode-active",
    -- Atlas for empty shopping-list cards -- the shopping-cart glyph (matches the
    -- Shopping tab header) instead of the red "?" placeholder.
    SHOPPING_LIST_ICON_ATLAS = "Perks-ShoppingCart",

    -- Default scheme name. SchemeConstants registers it; Theme:Initialize
    -- consumes it on first load. Config.scheme overrides at runtime.
    DEFAULT_SCHEME = "ColorblindSafe",

    -- Professions that produce decor recipes. Alphabetical -- order drives chip visual order.
    -- New professions appear in DecorDB -> append here.
    DECOR_PROFESSIONS = {
        "Alchemy",
        "Blacksmithing",
        "Cooking",
        "Enchanting",
        "Engineering",
        "Inscription",
        "Jewelcrafting",
        "Leatherworking",
        "Tailoring",
    },

    -- ========================================================================
    -- Expansion / Profession / Lumber master tables. DATA ONLY -- consumers
    -- build whatever index they need at their own site.
    -- ========================================================================

    -- Expansion master data. Each entry: display name, api tag, short code, color, localized aliases.
    -- IMPORTANT: DO NOT CHANGE the `abbr` values -- they're keys in cross-tab quote tables and savedvars.
    EXPANSION_DATA = {
        { display = "Classic",              api = "Classic",      abbr = "Classic", short = "CLS", color = { 0.6, 0.6, 0.6 },
          aliases = { "Klassisch", "Clasico", "Classique", "Classico", "Clássico", "Классика", "经典", "经典旧世", "經典", "经典版", "經典版", "클래식" } },
        { display = "The Burning Crusade",  api = "Outland",      abbr = "TBC",     short = "TBC", color = { 0.4, 0.7, 0.4 },
          apiTags = { "Burning Crusade", "Scherbenwelt", "Terrallende", "Outreterre", "Terre Esterne", "Terralém", "Запределье", "外域", "燃烧的远征", "燃燒的遠征", "아웃랜드", "불타는 성전" } },
        { display = "Wrath of the Lich King", api = "Northrend",  abbr = "WotLK",   short = "WLK", color = { 0.4, 0.6, 0.8 },
          aliases = { "WotLK", "Nordend", "Rasganorte", "Norfendre", "Nordania", "Nortúndria", "Нордскол", "诺森德", "巫妖王之怒", "北裂境", "노스렌드", "리치 왕의 분노" } },
        { display = "Cataclysm",            api = "Cataclysm",    abbr = "Cata",    short = "CAT", color = { 0.8, 0.5, 0.2 },
          aliases = { "Cataclysme", "Kataklysmus", "Cataclismo", "Cataclisma", "Катаклизм", "大地的裂变", "浩劫與重生", "대격변" } },
        { display = "Mists of Pandaria",    api = "Pandaria",     abbr = "MoP",     short = "MOP", color = { 0.3, 0.7, 0.5 },
          aliases = { "MoP", "Pandarie", "Pandária", "Пандария", "潘达利亚", "熊猫人之谜", "潘達利亞", "潘達利亞之謎", "판다리아", "판다리아의 안개" } },
        { display = "Warlords of Draenor",  api = "Draenor",      abbr = "WoD",     short = "WOD", color = { 0.7, 0.5, 0.3 },
          aliases = { "WoD", "Дренор", "德拉诺", "德拉诺之王", "德拉諾", "德拉諾之霸", "드레노어", "드레노어의 전쟁군주" } },
        { display = "Legion",               api = "Legion",       abbr = "Legion",  short = "LEG", color = { 0.5, 0.9, 0.3 },
          aliases = { "Légion", "Легион", "军团再临", "軍臨天下", "군단" } },
        { display = "Battle for Azeroth",   api = "BfA",          abbr = "BfA",     short = "BFA", color = { 0.8, 0.7, 0.2 },
          -- esES "Kultirano" + ptBR "Kul Tiraz" were the last Latin-European gap (the
          -- BfA faction expansionName; DB2 SharedString 960/963, wago.tools 12.0.7.68453).
          aliases = { "Kul", "Kul Tiran", "Zandalari", "Zandalar", "Kul Tiras", "Kultirano", "Kul Tiraz", "Культирас", "Кул-Тирас", "Кул-тирас", "Зандалари", "Зандалар", "库尔提拉斯", "争霸艾泽拉斯", "庫爾提拉斯", "決戰艾澤拉斯", "赞达拉", "贊達拉", "쿨 티란", "잔달라", "격전의 아제로스" } },
        { display = "Shadowlands",          api = "Shadowlands",  abbr = "SL",      short = "SL",  color = { 0.7, 0.65, 1.0 },
          aliases = { "Schattenlande", "Ombreterre", "Tierras Sombrías", "Terre Ombrose", "Terras Sombrias", "Темные Земли", "暗影国度", "暗影之境", "暗影界", "어둠땅" } },
        { display = "Dragonflight",         api = "Dragon Isles", abbr = "DF",      short = "DF",  color = { 0.2, 0.6, 1.0 },
          aliases = { "Dragon", "Dracheninseln", "Islas del Dragón", "Islas Dragón", "Îles aux Dragons", "Isole dei Draghi", "Ilhas do Dragão", "Драконьи острова", "巨龙群岛", "巨龙时代", "巨龍群島", "巨龍崛起", "용의 섬", "용군단" } },
        { display = "The War Within",       api = "Khaz Algar",   abbr = "TWW",     short = "TWW", color = { 1.0, 0.5, 0.2 },
          aliases = { "Khaz", "Каз'Алгар", "Каз-Алгар", "Каз-алгар", "Каз Алгар", "卡兹阿加", "地心之战", "卡茲阿爾加", "地心之戰", "카즈 알가르", "내부 전쟁" } },
        { display = "Midnight",             api = "Midnight",     abbr = "MN",      short = "MN",  color = { 0.85, 0.55, 1.0 },
          aliases = { "至暗之夜", "한밤" } },
    },

    -- C_HousingCatalog filter-tag groupID -> canonical category. The API's `groupName` is a
    -- LOCALIZED cstring, so matching it against English ("Expansion"/"Size"/...) empties those
    -- filters on every non-enUS client. groupID is the stable DB2 ID (same on all locales).
    -- Verified in-game 2026-06-15. (No "Faction" group in 12.0.5 -- replaced by Culture/Theme.)
    FILTER_TAG_GROUP_BY_ID = {
        [2] = "Size",
        [3] = "Culture",
        [4] = "Expansion",
        [5] = "Style",
        [6] = "Theme",
    },
    -- Alliance and Horde: tags in the Style group (tagIDs from the recorded
    -- catalog; names are localized). They say who may buy a piece, not its look.
    FACTION_TAG_IDS = { [159] = "Alliance", [160] = "Horde" },

    -- Profession master data. Each entry: name, TradeSkillLineID, 2-letter code, atlas, shortLabel.
    -- shortLabel trims the longer names for cramped strips (Goblin filter pills).
    -- First 9 are crafting professions; last 3 are gathering. "Mobile-*" atlases have transparent backgrounds.
    -- `aliases`: localized professionName forms (GetBaseProfessionInfo().professionName)
    -- across de/fr/es/it/pt/ru/ko/zh. Byte-compared against the API return (never
    -- displayed), so a non-enUS client's char.professions key (e.g. "Cocina") maps
    -- back to the stable id. Mirrors EXPANSION_DATA.aliases.
    -- source: DB2 SkillLine.DisplayName_lang, wago.tools, build 12.0.7.68453
    PROFESSION_DATA = {
        { name = "Alchemy",       shortLabel = "Alchemy",      id = 171, code = "AL", atlas = "Mobile-Alchemy",
          aliases = { "Alchemie", "Alchimie", "Alquimia", "Alchimia", "Алхимия", "연금술", "炼金术", "鍊金術" } },
        { name = "Blacksmithing", shortLabel = "Blacksmith",   id = 164, code = "BS", atlas = "Mobile-Blacksmithing",
          aliases = { "Schmiedekunst", "Forge", "Herrería", "Forgiatura", "Ferraria", "Кузнечное дело", "대장기술", "锻造", "鍛造" } },
        { name = "Cooking",       shortLabel = "Cooking",      id = 185, code = "CK", atlas = "Mobile-Cooking",
          aliases = { "Kochkunst", "Cuisine", "Cocina", "Cucina", "Culinária", "Кулинария", "요리", "烹饪", "烹飪" } },
        { name = "Enchanting",    shortLabel = "Enchanting",   id = 333, code = "EN", atlas = "Mobile-Enchanting",
          aliases = { "Verzauberkunst", "Enchantement", "Encantamiento", "Incantamento", "Encantamento", "Наложение чар", "마법부여", "附魔" } },
        { name = "Engineering",   shortLabel = "Engineering",  id = 202, code = "EG", atlas = "Mobile-Enginnering",  -- Blizzard typo preserved
          aliases = { "Ingenieurskunst", "Ingénierie", "Ingeniería", "Ingegneria", "Engenharia", "Инженерное дело", "기계공학", "工程学", "工程學" } },
        { name = "Inscription",   shortLabel = "Inscription",  id = 773, code = "IN", atlas = "Mobile-Inscription",
          aliases = { "Inschriftenkunde", "Calligraphie", "Inscripción", "Runografia", "Escrivania", "Начертание", "주문각인", "铭文", "銘文學" } },
        { name = "Jewelcrafting", shortLabel = "Jewelcraft",   id = 755, code = "JC", atlas = "Mobile-Jewelcrafting",
          aliases = { "Juwelierskunst", "Joaillerie", "Joyería", "Oreficeria", "Joalheria", "Ювелирное дело", "보석세공", "珠宝加工", "珠寶設計" } },
        { name = "Leatherworking",shortLabel = "Leatherwork",  id = 165, code = "LW", atlas = "Mobile-Leatherworking",
          aliases = { "Lederverarbeitung", "Travail du cuir", "Peletería", "Conciatura", "Couraria", "Кожевничество", "가죽세공", "制皮", "製皮" } },
        { name = "Tailoring",     shortLabel = "Tailoring",    id = 197, code = "TL", atlas = "Mobile-Tailoring",
          aliases = { "Schneiderei", "Couture", "Sastrería", "Sartoria", "Alfaiataria", "Портняжное дело", "재봉술", "裁缝", "裁縫" } },
        { name = "Herbalism",     shortLabel = "Herbalism",    id = 182, code = "HB", atlas = "Mobile-Herbalism",
          aliases = { "Kräuterkunde", "Herboristerie", "Herboristería", "Erbalismo", "Herborismo", "Травничество", "약초채집", "草药学", "草藥學" } },
        { name = "Mining",        shortLabel = "Mining",       id = 186, code = "MN", atlas = "Mobile-Mining",
          aliases = { "Bergbau", "Minage", "Minería", "Estrazione", "Mineração", "Горное дело", "채광", "采矿", "採礦" } },
        { name = "Skinning",      shortLabel = "Skinning",     id = 393, code = "SK", atlas = "Mobile-Skinning",
          aliases = { "Kürschnerei", "Dépeçage", "Desuello", "Scuoiatura", "Esfolamento", "Снятие шкур", "무두질", "剥皮", "剝皮" } },
    },

    -- Source-type brand colors. Indexed by sourceType integer ID from AllDecorDB entry[2].
    -- Consumed by Palette.source.<typeName> tokens for HouseTab sourceDonut legend swatches.
    SOURCE_TYPE_COLOR = {
        [0]   = { name = "UNKNOWN",     color = { 0.53, 0.53, 0.53 } },
        [1]   = { name = "ACHIEVEMENT", color = { 1.00, 0.82, 0.29 } },
        [2]   = { name = "QUEST",       color = { 0.45, 0.78, 0.95 } },  -- chip-canonical (SOURCE_KINDS QUEST)
        [3]   = { name = "WORLD_QUEST", color = { 0.24, 0.62, 0.90 } },
        [4]   = { name = "DROP",        color = { 0.91, 0.78, 0.36 } },  -- chip-canonical (SOURCE_KINDS DROP)
        [5]   = { name = "VENDOR",      color = { 0.36, 0.70, 0.41 } },
        [6]   = { name = "CRAFTED",     color = { 0.88, 0.39, 0.24 } },
        [7]   = { name = "LEARNED",     color = { 0.55, 0.75, 0.90 } },
        [8]   = { name = "GATHERING",   color = { 0.61, 0.48, 0.29 } },
        [9]   = { name = "TREASURE",    color = { 0.95, 0.86, 0.30 } },  -- chip-canonical (SOURCE_KINDS TREASURE)
        [10]  = { name = "PROMOTION",   color = { 0.78, 0.43, 0.75 } },
        [11]  = { name = "PROFESSION",  color = { 0.36, 0.66, 0.71 } },
        [12]  = { name = "SHOP",        color = { 0.91, 0.43, 0.62 } },
        [13]  = { name = "REP",         color = { 1.00, 0.69, 0.38 } },  -- chip-canonical; also un-hides the rep donut wedge (was source.13 -> nil)
        [14]  = { name = "EVENT",       color = { 0.30, 0.74, 0.80 } },
        [15]  = { name = "TALEBOUND",   color = { 0.66, 0.56, 0.98 } },
        [16]  = { name = "HOLIDAY",     color = { 0.94, 0.58, 0.29 } },
        [17]  = { name = "BUILDING",    color = { 0.70, 0.74, 0.88 } },
        [101] = { name = "ENDEAVOR",    color = { 0.30, 0.70, 0.62 } },
        [102] = { name = "GOLD_ONLY",   color = { 0.95, 0.78, 0.35 } },
    },

    -- Midnight initiative event-vendor NPC IDs. One per HouseTab event card widget.
    EVENT_VENDOR_NPCS = {
        ritualSites  = 255495,   -- Rae'ana (Silvermoon, Voidlight Marl)
        abyssAnglers = 260180,   -- Depthdiver Tu'nakit (Zul'Aman, Angler Pearls)
        decorDuels   = 264056,   -- Disguised Decor Duel Vendor (Silvermoon, Illusionary Coins)
    },

    -- Lumber master data. Each entry: itemID, names, expansion, mounted-harvesting achieveID.
    LUMBER_DATA = {
        { id = 245586, name = "Ironwood Lumber",     shortName = "Ironwood",    expansion = "Classic",                achieveID = 62357 },
        { id = 242691, name = "Olemba Lumber",       shortName = "Olemba",      expansion = "The Burning Crusade",    achieveID = 62358 },
        { id = 251762, name = "Coldwind Lumber",     shortName = "Coldwind",    expansion = "Wrath of the Lich King", achieveID = 62359 },
        { id = 251764, name = "Ashwood Lumber",      shortName = "Ashwood",     expansion = "Cataclysm",              achieveID = 62360 },
        { id = 251763, name = "Bamboo Lumber",       shortName = "Bamboo",      expansion = "Mists of Pandaria",      achieveID = 62361 },
        { id = 251766, name = "Shadowmoon Lumber",   shortName = "Shadowmoon",  expansion = "Warlords of Draenor",    achieveID = 62362 },
        { id = 251767, name = "Fel-Touched Lumber",  shortName = "Fel-Touched", expansion = "Legion",                 achieveID = 62363 },
        { id = 251768, name = "Darkpine Lumber",     shortName = "Darkpine",    expansion = "Battle for Azeroth",     achieveID = 62364 },
        { id = 251772, name = "Arden Lumber",        shortName = "Arden",       expansion = "Shadowlands",            achieveID = 62365 },
        { id = 251773, name = "Dragonpine Lumber",   shortName = "Dragonpine",  expansion = "Dragonflight",           achieveID = 62366 },
        { id = 248012, name = "Dornic Fir Lumber",   shortName = "Dornic Fir",  expansion = "The War Within",         achieveID = 62369 },
        { id = 256963, name = "Thalassian Lumber",   shortName = "Thalassian",  expansion = "Midnight",               achieveID = 62370 },
    },

    -- Essence of Lumber (Midnight): a Soulbound rare byproduct of lumber
    -- harvesting, spent to requisition extra crafting materials. Tracked by the
    -- chrome badge + cross-character hover -- NOT a LUMBER_DATA entry (no
    -- expansion variant, no achievement, no recipe-need math). Soulbound means
    -- it can never be Warband-banked or pooled between characters.
    ESSENCE_OF_LUMBER_ITEMID = 269010,
    ESSENCE_OF_LUMBER_ICON   = 132840,

    -- Feast of Winter Veil, every year, in UTC (Modules/HDGR_HolidayObserver).
    -- Holidays.db2 row 141 starts it Dec 15 10:00 and runs it 432 hours. Decoded
    -- the same way, Hallow's End (row 324) reads Oct 19 10:00 and was seen in game
    -- from Oct 20 04:00 AEDT (VCProbe 2026-10-24), so the DB2 clock is Pacific:
    -- Dec 15 18:00 UTC to Jan 2 18:00 UTC. A region that runs it on its own clock
    -- moves only when the theme offer first appears, by a few hours.
    WINTER_VEIL_UTC = { startMonth = 12, startDay = 15, endMonth = 1, endDay = 2, hour = 18 },

    -- Housing decor currencies. Hand-curated; iconFileIDs captured live.
    -- Expansion string must match a Palette `expansion.<name>` color key.
    HOUSING_DECOR_CURRENCY_DATA = {
        { id =  823, name = "Apexis Crystal",       icon = 1061300, expansion = "Warlords of Draenor" },
        { id =  824, name = "Garrison Resources",   icon = 1005027, expansion = "Warlords of Draenor" },
        { id = 1155, name = "Ancient Mana",         icon = 1377394, expansion = "Legion"              },
        { id = 1166, name = "Timewarped Badge",     icon =  463446, expansion = "Classic"             },
        { id = 1220, name = "Order Resources",      icon = 1397630, expansion = "Legion"              },
        { id = 1508, name = "Veiled Argunite",      icon = 1064188, expansion = "Legion"              },
        { id = 1560, name = "War Resources",        icon = 2032600, expansion = "Battle for Azeroth"  },
        { id = 1710, name = "Seafarer's Dubloon",   icon = 1604167, expansion = "Battle for Azeroth"  },
        { id = 1767, name = "Stygia",               icon = 3743739, expansion = "Shadowlands"         },
        { id = 1792, name = "Honor",                icon = 1455894, expansion = "Classic"             },
        { id = 1803, name = "Echoes of Ny'alotha",  icon = 3069889, expansion = "Battle for Azeroth"  },
        { id = 1813, name = "Reservoir Anima",      icon = 3528288, expansion = "Shadowlands"         },
        { id = 2003, name = "Dragon Isles Supplies",icon = 2065578, expansion = "Dragonflight"        },
        { id = 2118, name = "Elemental Overflow",   icon =  134388, expansion = "Dragonflight"        },
        { id = 2657, name = "Mysterious Fragment",  icon = 1362650, expansion = "Dragonflight"        },
        { id = 2803, name = "Undercoin",            icon =  133858, expansion = "Midnight"            },
        { id = 2815, name = "Resonance Crystals",   icon = 2967113, expansion = "Classic"             },
        { id = 3056, name = "Kej",                  icon = 4549280, expansion = "The War Within"      },
        { id = 3316, name = "Voidlight Marl",       icon = 7137586, expansion = "Midnight"            },
        { id = 3363, name = "Community Coupons",    icon =  134495, expansion = "Midnight"            },
        { id = 3373, name = "Angler Pearls",        icon =  348545, expansion = "Midnight"            },
        { id = 3377, name = "Unalloyed Abundance",  icon = 5041790, expansion = "Midnight"            },
        { id = 3379, name = "Brimming Arcana",      icon =  132849, expansion = "Midnight"            },
        { id = 3392, name = "Remnant of Anguish",   icon = 4554435, expansion = "Midnight"            },
        { id = 3393, name = "Illusionary Coin",     icon = 1717106, expansion = "Midnight"            },
        -- From the 12.1.5 catalog's Cost: lines (2026-10-18); name + icon from DB2 CurrencyTypes.
        { id = 3405, name = "Field Accolade",       icon = 2459456, expansion = "Midnight"            },
        { id = 3448, name = "Corrosive Coin",       icon = 8032876, expansion = "Midnight"            },
    },

    -- ===== Pets (the Decor screen's other half) =====
    PETS = {
        -- Height (PetSizeDB units, player = 2.242) -> furniture-language bucket.
        SIZE_BUCKETS = {
            { max = 0.45, key = "shelf" },
            { max = 0.95, key = "table" },
            { max = 99,   key = "floor" },
        },
        -- What a creature group likes: the "Likes" words over the picture.
        CLADE_LIKES = {
            beast     = "open floor",
            rodent    = "a shelf or branch",
            bird      = "a perch or rafter",
            -- Bats are NOT birds (owner, 2026-08-25): you hang them in a cellar, not on a
            -- garden perch.
            bat       = "a rafter somewhere dim",
            aquatic   = "water, or a pond edge",
            reptile   = "a warm flat spot",
            insect    = "a corner to explore",
            -- Arachnids split from insect (owner, 2026-08-26) on the same reasoning as bat:
            -- a spider is cobwebs and a dark corner; a butterfly is a garden.
            arachnid  = "a beam, or a quiet corner",
            construct = "a workbench or plinth",
            elemental = "open space, it hovers",
            -- Not elementals: an oozeling does not hover.
            slime     = "a damp corner",
            undead    = "somewhere dim",
            demon     = "somewhere dim",
            void      = "somewhere dim",
            humanoid  = "open floor",
            plant     = "a planter or garden",
            oddity    = "wherever it is funniest",
        },
        -- Kinds their group's words don't suit: elementals of rock and crystal stand and walk,
        -- the rest of the group hovers.
        KIND_LIKES = {
            azeriteelemental = "solid ground", crystallinemonster = "solid ground",
            earthelemental = "solid ground", earthenfury = "solid ground",
            earthspiritsmall = "solid ground", elementalearth = "solid ground",
            geode = "solid ground", giant = "solid ground", infernal = "solid ground",
            mountaingiant = "solid ground", mountaingiantcrystal = "solid ground",
        },
        -- The menus of the Filters bar, one group of ticks each (HDG.PetFilters). Size has
        -- three ticks of its own under the search. Kind is no menu: there are 712 of them,
        -- 509 with four pets or fewer, so the search offers the ones that match what is typed.
        FILTER_MENUS = {
            { id = "room",   label = "PETS_FG_ROOM", columns = 2 },
            { id = "mood",   label = "PETS_FG_MOOD" },
            { id = "clade",  label = "PETS_FG_CREATURE" },
            { id = "family", label = "PETS_FG_FAMILY" },
            { id = "does",   label = "PETS_FG_DOES" },
        },
        -- The Does menu: the moves of SHOWABLE_ANIMS a player looks for, then what is not a
        -- move (PetFacts:Does answers both).
        DOES = { "sleeps", "sits down", "eats", "talks", "waves", "dances", "laughs",
                 "cheers", "jumps", "swims", "roars", "sound", "glow", "light" },
        SORTS = { "name", "smallest", "largest" },   -- session.ui.decor.petSort
        SUGGEST_MIN_LETTERS = 2, SUGGEST_MAX = 4,    -- the kinds offered under the search
        SUITS_MAX = 4, SUITS_WEIGHT = 2,             -- the rooms and moods named over the picture, and how well one has to fit
        ALSO_MAX = 8,                                -- the "Also knows" buttons

        -- ===== the Room menu ================================================
        -- Pick a room, get the pets that suit it. This is the second attempt at
        -- "room": the first read the room's PLACED DECOR and was removed on
        -- 2026-08-27 because the game only enumerates decor per AREA, and indoors
        -- is one area -- see docs/HDGR_BY_ROOM_SPEC_2026-08-25.md section 7. The
        -- data problem is gone here: nothing is read from the world at all.
        --
        -- Keyed by KIND, not clade, because clades cannot make a shortlist. The
        -- clade table this replaces put 775 species in a kitchen (rodent + bird +
        -- insect) and 1,298 in a garden. Kinds are the fine instrument: 712 of
        -- them, 509 with four species or fewer, and roughly a dozen per room
        -- lands on the ~100 that was asked for.
        --
        -- The weight is the RANKING, and it is a person's judgement rather than a
        -- computed score: 3 = belongs here, 2 = fits, 1 = could work. The removed
        -- version summed five weak signals and produced an order nobody could
        -- argue with; a number someone chose can be disagreed with by name.
        --
        -- Order is a walk through a house, not the alphabet. Every kind here is
        -- checked against the live taxonomy by test_pets_selectors -- a typo
        -- is a pet that silently never appears.
        ROOMS = {
            { key = "greathall", label = "Great Hall", kinds = {
                tiger = 3, frostsabre = 3, bear = 2, gryphon = 2, peacock = 2,
                eagle = 2, dragonhawk = 2, boar = 1, deer = 1, raptor = 1,
                gorilla = 1, anubisath = 1, frostwolfpup = 1, phoenix = 1 } },
            { key = "lounge", label = "Lounge", kinds = {
                cat = 3, redpanda = 3, fox = 2, mistfox = 2, capybara = 2,
                otter = 2, peacock = 1, parrot = 1, raccoon = 1, rabbit = 1,
                toucan = 1 } },
            { key = "kitchen", label = "Kitchen", kinds = {
                rat = 3, cockroach = 3, chicken = 3, cat = 2, duck = 2,
                squirrel = 2, pig = 2, goat = 1, crab = 1 } },
            -- The owner's favourite, and the one room here that is a PLACE
            -- rather than a function: the small companionable animals that would
            -- sit on a counter or take the other chair. Deliberately not the
            -- Lounge's list -- no rabbits, and the birds are the talkative ones.
            { key = "coffeeshop", label = "Coffee Shop", kinds = {
                cat = 3, redpanda = 3, raccoon = 2, capybara = 2, squirrel = 2,
                parrot = 2, owl = 1, otter = 1, mistfox = 1, toucan = 1,
                prairiedog = 1, duck = 1 } },
            { key = "tavern", label = "Tavern", kinds = {
                murloc = 3, pig = 2, boar = 2, chicken = 2, rat = 2, cat = 1,
                duck = 1, koboldmale = 1, ogrepet = 1 } },
            { key = "bedroom", label = "Bedroom", kinds = {
                cat = 3, rabbit = 3, fox = 2, otter = 2, redpanda = 2,
                capybara = 2, mistfox = 1, squirrel = 1, owl = 1, raccoon = 1 } },
            { key = "nursery", label = "Nursery", kinds = {
                rabbit = 3, babyturtle = 3, babyhippo = 2, dreamfawn = 2,
                babyhyena = 2, prairiedog = 2, capybara = 1, porcupine = 1,
                beaver = 1, chicken = 1 } },
            { key = "study", label = "Study", kinds = {
                owl = 3, manafiend = 3, flyingbook = 3, manawurm = 2,
                manawyrm = 2, faeriedragon = 2, wisp = 2, cat = 1, lanternpet = 1,
                babyobserver = 1, inquisitoreye = 1, spider = 1 } },
            { key = "library", label = "Library", kinds = {
                owl = 3, flyingbook = 3, cat = 2, spider = 2, manafiend = 2,
                babyobserver = 2, lanternpet = 1, wisp = 1, moth = 1,
                faeriedragon = 1 } },
            { key = "bath", label = "Bath", kinds = {
                frog = 3, toad = 3, otter = 3, babyturtle = 2, goldfish = 2,
                waterstrider = 2, seaslug = 1, babyoctopus = 1, jellyfish = 1,
                snail = 1 } },
            { key = "cellar", label = "Cellar", kinds = {
                bat = 3, giantvampirebat = 3, spider = 3, cockroach = 2, rat = 2,
                bonespider = 1, scorpion = 1, snailrock = 1, shalespider = 1,
                cryptfiend = 1 } },
            -- The Cellar is the damp under your house; the Dungeon is a
            -- deliberate horror set-piece. Crypt fiend and bone spider are in
            -- both on purpose -- kinds belong to as many rooms as suit them,
            -- the way a cat is in the Kitchen, Bedroom, Tavern and Study.
            { key = "dungeon", label = "Dungeon", kinds = {
                abominationsmall = 3, ghoul = 3, gnomeskeleton = 3, cryptfiend = 2,
                skeletonhandpet = 2, skeletonspinepet = 2, boneguard = 2,
                fleshbeast = 2, fleshgolem = 2, minespider = 2,
                nerubianspiderling = 2, bonespider = 1, tarantula = 1, imp = 1,
                felstalker = 1, grell = 1, greaterslime = 1, maldraxxusslime = 1,
                shahaunt = 1, walker = 1, valkierpet = 1, ghostlyskullpet = 1 } },
            { key = "workshop", label = "Workshop", kinds = {
                gnomespidertank = 3, mechagonpet = 3, sapper = 3, golem = 2,
                mechanicalhandpet = 2, fuelrobot = 2, clockworkbeagle = 2,
                robotpet = 2, tripod = 1, balloon = 1, geode = 1, lanternpet = 1,
                golemdwarven = 1, toygorilla = 1, arakkoagolem = 1, encrypted = 1,
                earthelemental = 1, flyingbook = 1 } },
            { key = "laboratory", label = "Laboratory", kinds = {
                manafiend = 3, greaterslime = 3, maldraxxusslime = 2, slime = 2,
                tentacleslime = 2, geode = 2, mechagonpet = 2, babyobserver = 1,
                inquisitoreye = 1, encrypted = 1, sapper = 1, larva = 1 } },
            { key = "armory", label = "Armory", kinds = {
                anubisath = 3, golemdwarven = 3, gnomespidertank = 2, golem = 2,
                boneguard = 2, arakkoagolem = 2, skeletonhandpet = 1, gargoyle = 1,
                tripod = 1, mechagonpet = 1, frostwolfpup = 1, raptor = 1,
                tiger = 1, warpstalker = 1, felstalker = 1 } },
            { key = "garden", label = "Garden", kinds = {
                moth = 3, butterfly = 3, dragonfly = 3, lasherorchid = 2,
                podling = 2, turnippet = 2, rabbit = 2, cricket = 1,
                beecreature = 1, sporecreature = 1, snail = 1 } },
            { key = "greenhouse", label = "Greenhouse", kinds = {
                lasherorchid = 3, podling = 3, turnippet = 3, sporecreature = 2,
                moth = 2, butterfly = 2, dragonfly = 2, fungallasher = 2,
                sporeling = 1, snail = 1, cricket = 1, beecreature = 1,
                silkworm = 1 } },
            { key = "pond", label = "Pond", kinds = {
                hermitcrab = 3, deepseacrab = 3, seaeel = 2, spidercrab = 2,
                dragonturtle = 2, goldfish = 2, babyoctopus = 1, jellyfish = 1,
                seaslug = 1, otter = 1, frog = 1, babyturtle = 1 } },
            { key = "aviary", label = "Aviary", kinds = {
                parrot = 3, toucan = 3, owl = 2, peacock = 2, eagle = 2,
                carrionbird = 2, crane = 1, duck = 1, seagull = 1,
                woodpecker = 1, dragonhawk = 1, phoenix = 1 } },
            { key = "stable", label = "Stable", kinds = {
                protoram = 3, protosheep = 3, babyhorse = 3, goat = 2, boar = 2,
                pig = 2, deer = 2, frostwolfpup = 2, ram = 2, sheep = 2,
                ridinghorse = 2, mammoth2pet = 1, dreamfawn = 1, arathilynx = 1,
                raptor = 1 } },
            { key = "shrine", label = "Shrine", kinds = {
                wisp = 3, ghost = 3, elemental = 2, waterspiritsmall = 2,
                firespiritsmall = 2, forestsprite = 2, manafiend = 2,
                airelemental = 2, gargoyle = 1, crane = 1, babylich = 1,
                waterelemental = 1, wraith = 1, shade = 1, wellofsouls = 1 } },
            { key = "trophy", label = "Trophy Room", kinds = {
                raptor = 3, triceratops = 3, dragonwhelp = 2, komododragon = 2,
                crocodile = 2, mammoth2pet = 2, bear = 1, tiger = 1,
                warpstalker = 1, hydra = 1 } },
        },

        -- ===== the Mood menu ================================================
        -- The same instrument pointed at style instead of function, and the same
        -- vocabulary the Styles tab browses decor with (HDGR_FacetVocab.mood,
        -- via styles.smartset). Build a gothic room over there, come here and
        -- ask for gothic pets.
        --
        -- TWELVE of Blizzard's sixteen moods. Omitted: military, holy, festive
        -- and mysterious -- there is no honest dozen pets for any of them, and a
        -- chip that opens on four rows is worse than a chip that is not there.
        -- (`mysterious` would also just be gothic and void again.)
        --
        -- Deriving these from the clade motif pets already carry was the obvious
        -- shortcut and is the wrong answer for the same reason clades were: nine
        -- motifs over 1,935 pets means "gothic" is the entire undead clade.
        MOODS = {
            { key = "rustic", label = "Rustic", kinds = {
                chicken = 3, pig = 3, goat = 3, duck = 2, boar = 2, squirrel = 2,
                rabbit = 2, deer = 1, prairiedog = 1, beaver = 1, porcupine = 1,
                skunk = 1, protosheep = 1 } },
            { key = "cozy", label = "Cozy", kinds = {
                cat = 3, rabbit = 3, redpanda = 3, capybara = 2, otter = 2,
                mistfox = 2, raccoon = 1, babyturtle = 1, porcupine = 1,
                dreamfawn = 1, squirrel = 1 } },
            { key = "nature", label = "Nature", kinds = {
                moth = 3, butterfly = 3, dragonfly = 3, lasherorchid = 2,
                podling = 2, turnippet = 2, sporecreature = 2, cricket = 1,
                beecreature = 1, snail = 1, fox = 1, deer = 1 } },
            { key = "arcane", label = "Arcane", kinds = {
                manafiend = 3, manawurm = 3, manawyrm = 3, faeriedragon = 2,
                wisp = 2, geode = 2, babyobserver = 1, inquisitoreye = 1,
                flyingbook = 1, lanternpet = 1, elemental = 1 } },
            { key = "scholarly", label = "Scholarly", kinds = {
                owl = 3, flyingbook = 3, babyobserver = 2, manafiend = 2,
                spider = 2, cat = 1, inquisitoreye = 1, lanternpet = 1, moth = 1,
                wisp = 1 } },
            { key = "gothic", label = "Gothic", kinds = {
                bat = 3, giantvampirebat = 3, spider = 3, ghost = 2, gargoyle = 2,
                cryptfiend = 2, bonespider = 2, gnomeskeleton = 1, wraith = 1,
                shade = 1, ghostlyskullpet = 1, valkierpet = 1, scorpion = 1,
                minespider = 1, nerubianspiderling = 1, fleshgolem = 1 } },
            { key = "void", label = "Void", kinds = {
                beholder = 3, beholdereye = 3, eyeofnzothpet = 3, voidcreeper = 3,
                mercilessone = 2, babytentacleface = 2, voidterror = 2,
                voidcaller = 2, devourersmall = 1, devourerswarmer = 1,
                yoggsaron = 1, corruptedtentacle = 1 } },
            { key = "royal", label = "Royal", kinds = {
                peacock = 3, gryphon = 3, phoenix = 3, dragonhawk = 2, tiger = 2,
                frostsabre = 2, crane = 1, babyhawkstrider = 1, eagle = 1,
                anubisath = 1, faeriedragon = 1, toucan = 1 } },
            { key = "industrial", label = "Industrial", kinds = {
                gnomespidertank = 3, mechagonpet = 3, sapper = 2, fuelrobot = 2,
                robotpet = 2, tripod = 2, mechanicalhandpet = 2, golemdwarven = 1,
                clockworkbeagle = 1, encrypted = 1, geode = 1, golem = 1,
                earthelemental = 1, arakkoagolem = 1, progenitoraxolotl = 1 } },
            { key = "seafaring", label = "Seafaring", kinds = {
                murloc = 3, hermitcrab = 3, crab = 3, deepseacrab = 2, seaeel = 2,
                babyoctopus = 2, jellyfish = 1, seagull = 1, parrot = 1,
                spidercrab = 1, seaslug = 1, goldfish = 1 } },
            { key = "whimsical", label = "Whimsical", kinds = {
                toygorilla = 3, balloon = 3, elekkplushie = 3, gnometoypet = 2,
                clockworkbeagle = 2, dragonkite = 2, redpanda = 2, voodoodoll = 1,
                tuskarkite = 1, babyhippo = 1, duck = 1, capybara = 1 } },
            { key = "primitive", label = "Primitive", kinds = {
                triceratops = 3, raptor = 3, komododragon = 2, goren = 2,
                lessergronn = 2, boar = 2, wendigo = 1, ogrepet = 1,
                koboldmale = 1, gnollmelee = 1, warpstalker = 1, babydevilsaur = 1,
                hydra = 1, protoram = 1, mammoth2pet = 1, gorilla = 1 } },
        },

        -- Weight -> the heading over the pets that fit that well. Three tiers, because a
        -- curated 1-3 is as fine as a judgement call honestly goes.
        FIT = { "PETS_FIT_COULD", "PETS_FIT_FITS", "PETS_FIT_BELONGS" },
        -- What a pet can be shown on (ruled 2026-08-25): one bed, one plinth. All 10
        -- attachables stay in SceneDecorDB; these are the buttons.
        SCENE_DECOR = { 12246, 25122 },   -- Paw Pal Bed, Loyal Companion's Plinth
        -- Where a pet actually SITS on each of them, in world units.
        --
        -- The stage falls back to the decor's bounding-box top, which is only the
        -- seat when the silhouette is flat. The Paw Pal Bed's box top is the crown
        -- of its backrest (box 0.661 vs the plinth's 0.378 -- 1.75x taller than a
        -- squat pedestal, all of it backrest), so bbox-seating floats the pet above
        -- the cushion and the camera then clips it at the top edge.
        --
        -- A bounding box cannot tell us where the cushion is, so these are EYEBALLED
        -- per decor with `/hdg petseat <z>` and written down here. An entry absent
        -- from this table keeps the bbox-top fallback.
        -- Where a pet's FEET go on each scene decor, in scene units. The box top
        -- IS right for flat-topped decor -- the plinth's mesh ends at 0.378
        -- exactly, read from its M2 -- so the plinth has no entry. The bed's box
        -- top is the crown of its backrest (0.661); its mattress is the large
        -- flat vertex sheet at 0.32-0.34 in the same mesh, and 0.34 is that
        -- sheet, not an eyeball. (A 1.2 once sat here for the plinth: it was
        -- 0.378 / 0.3001, the seat pre-divided by the one pet it was calibrated
        -- with -- the stage now divides by the pet's scale itself; see
        -- _seatAndFrame.)
        SCENE_SEAT_Z = {
            [12246] = 0.34,   -- Paw Pal Bed: the mattress sheet, below the backrest crown
        },
        -- "Also knows" whitelist: anim id -> player verb. Only ids a PLAYER would
        -- click for fun belong here -- combat/movement ids are repertoire noise
        -- (Pandaren Monk carries ~40).
        -- Ids from the Emotes.db2-adjudicated ANIM_NAMES set.
        SHOWABLE_ANIMS = {
            [4] = "walks", [5] = "runs", [38] = "jumps", [42] = "swims",
            [60] = "talks", [61] = "eats", [66] = "bows", [67] = "waves",
            [68] = "cheers", [69] = "dances", [70] = "laughs", [71] = "sleeps",
            [74] = "roars", [78] = "chicken dance", [80] = "applauds",
            [82] = "flexes", [96] = "sits down", [100] = "sleeps",
        },
    },

    -- ===== My Tags (owner 2026-12-22) =========================================
    -- Tags the player puts on decor (account.myTags). HDG's own tags stay as they
    -- ship. The Smart Set rules and the Decor filter hold them under this axis,
    -- which no FacetDB axis is named.
    MY_TAGS_AXIS       = "mine",
    MY_TAG_MAX_LETTERS = 24,

    -- ===== Decor tab filter menus (2026-11 redesign) ==========================
    -- Here, not beside the selectors: LayoutConfig_Decor builds one button per menu
    -- and loads before them.
    --
    -- A GROUP is one question a decor answers with a set of values (its colours, its
    -- room, where it comes from). `from` says where the values come from:
    --   facet       HDGR_FacetDB axis `axis` (our vision pass: English on every client)
    --   tag         the game's own tags in HDG.TagData categories `cats` (localized)
    --   flag        the player's collection flags (decor.filterFlags)
    --   cost / where / source / profession    one field of the catalog row
    --   zone / seller / price                 the vendors who sell it: where they stand,
    --                whose side they are on, what they charge
    --   rep         the faction it asks a standing with
    --   mine        the player's own tags (account.myTags)
    -- allOf: every ticked value has to hold (Collection narrows, as Uncollected
    -- always did), and it narrows in both match modes.
    -- each: every ticked value is a filter of its own -- a decor carries several
    -- (three colours, two materials), and Brown + Gold + Gray asks for all three:
    -- Every filter lists the decor with all of them, Best first scores each one
    -- ("Fits 2 of 3: misses Gray"). Owner 2026-11-22, on a gold-only doormat that
    -- "fit" three ticked colours.
    -- Every other group passes on any one of its ticked values: a decor has one
    -- size, one expansion, one finish, and its sources are alternatives.
    -- `fixed`: the values in this order, whether a decor carries them yet or not.
    -- `order`: how the values a decor carries are listed -- "id" by number (the
    -- game's own order for its Size and Expansion tags, and the budget costs),
    -- "label" by name; without one, most-used first.
    -- `first`: values listed ahead of that order.
    -- A menu lists the values some decor in reach carries: one no decor fits under the
    -- other filters is left out unless it is ticked. `keep`: listed whatever the count.
    -- `empty`: the line the menu shows while the group has no value to list.
    DECOR_FILTER_GROUPS = {
        { id = "status",    label = "DECOR_FG_STATUS",    from = "flag", allOf = true,
          fixed = { "uncollected", "collected", "favorites", "placed", "dyeable", "dyed", "housexp", "redeemable", "new" } },
        { id = "mine",      label = "DECOR_FG_MINE",      from = "mine", order = "label", each = true, empty = "DECOR_FM_MINE_EMPTY" },
        { id = "category",  label = "DECOR_FG_CATEGORY",  from = "facet", axis = "category" },
        { id = "subject",   label = "DECOR_FG_SUBJECT",   from = "facet", axis = "subject" },
        { id = "room",      label = "DECOR_FG_ROOM",      from = "facet", axis = "room", each = true },
        { id = "placement", label = "DECOR_FG_PLACEMENT", from = "facet", axis = "placement" },
        { id = "size",      label = "DECOR_FG_SIZE",      from = "tag", cats = { Sizes = true }, order = "id" },
        { id = "cost",      label = "DECOR_FG_COST",      from = "cost", order = "id" },
        { id = "source",    label = "DECOR_FG_SOURCE",    from = "source" },
        { id = "prof",      label = "DECOR_FG_PROF",      from = "profession", order = "label" },
        { id = "seller",    label = "DECOR_FG_SELLER",    from = "seller", fixed = { "A", "H", "N" } },
        { id = "zone",      label = "DECOR_FG_ZONE",      from = "zone", order = "label" },
        { id = "rep",       label = "DECOR_FG_REP",       from = "rep", order = "label" },
        { id = "exp",       label = "DECOR_FG_EXP",       from = "tag", cats = { Expansions = true }, order = "id" },
        -- Every holiday of the calendar, in calendar order, also the ones no decor
        -- carries yet: they are what players look for as each one comes round
        -- (owner 2026-11-22). Values are the FacetDB `seasonal` vocabulary.
        { id = "seasonal",  label = "DECOR_FG_SEASONAL",  from = "facet", axis = "seasonal", keep = true,
          fixed = { "lunar-festival", "noblegarden", "midsummer", "pirates-day", "brewfest",
                    "harvest-festival", "hallows-end", "day-of-dead", "winter-veil" } },
        -- "open": gold, and nothing to unlock first. Any other value is a Format.CostKey.
        { id = "price",     label = "DECOR_FG_PRICE",     from = "price", order = "label", first = { "open", "currency:-1" } },
        { id = "color",     label = "DECOR_FG_COLOR",     from = "facet", axis = "color", each = true },
        { id = "material",  label = "DECOR_FG_MATERIAL",  from = "facet", axis = "material", each = true },
        { id = "form",      label = "DECOR_FG_FORM",      from = "facet", axis = "form", each = true },
        { id = "motif",     label = "DECOR_FG_MOTIF",     from = "facet", axis = "motif", each = true },
        { id = "palette",   label = "DECOR_FG_PALETTE",   from = "facet", axis = "palette" },
        { id = "formality", label = "DECOR_FG_FORMALITY", from = "facet", axis = "formality" },
        { id = "light",     label = "DECOR_FG_LIGHT",     from = "facet", axis = "light" },
        { id = "mood",      label = "DECOR_FG_MOOD",      from = "facet", axis = "mood", each = true },
        -- The game's Style and Theme tag groups: the old Styles chips and the four
        -- Theme tags that sat under Other.
        { id = "bstyle",    label = "DECOR_FG_BSTYLE",    from = "tag", cats = { Styles = true, Themes = true }, order = "label", each = true },
        { id = "culture",   label = "DECOR_FG_CULTURE",   from = "facet", axis = "culture", each = true },
        -- The game's own Culture tags (the rest of the old Other chips), beside ours.
        { id = "bculture",  label = "DECOR_FG_BCULTURE",  from = "tag", cats = { Cultures = true }, order = "label", each = true },
        { id = "origin",    label = "DECOR_FG_ORIGIN",    from = "facet", axis = "origin", each = true },
        { id = "condition", label = "DECOR_FG_CONDITION", from = "facet", axis = "condition" },
        { id = "faction",   label = "DECOR_FG_FACTION",   from = "facet", axis = "faction" },
        { id = "where",     label = "DECOR_FG_WHERE",     from = "where", fixed = { "indoor", "outdoor" } },
    },

    -- The three buttons above the list. Each opens its menus in one bar above the picture.
    DECOR_FILTER_SETS = {
        { id = "what",  label = "DECOR_SET_WHAT"  },   -- what the piece is and where it goes
        { id = "from",  label = "DECOR_SET_FROM"  },   -- where to get it
        { id = "looks", label = "DECOR_SET_LOOKS" },   -- how it looks
    },

    -- A MENU is one button in its set's bar, holding one group or a few (each under its
    -- own heading).
    -- `tree`: Kind and Object as ONE filter -- each kind opens its objects beside it;
    -- a ticked kind lists all of it, an object ticked under it lists only that.
    -- Its 22 kinds stay unscrolled: a tick row that opens a submenu is Blizzard's
    -- own case (Blizzard_Menu/Menu.lua AttributeRespond), inside a scrolling menu
    -- it is not one we have seen.
    -- `columns`: rows side by side. `find`: a box at the top that narrows the rows.
    DECOR_FILTER_MENUS = {
        { id = "status",    set = "what",  label = "DECOR_FG_STATUS",    groups = { "status" } },
        { id = "type",      set = "what",  label = "DECOR_FM_TYPE",      groups = { "category", "subject" }, tree = true },
        { id = "room",      set = "what",  label = "DECOR_FG_ROOM",      groups = { "room" } },
        { id = "placement", set = "what",  label = "DECOR_FG_PLACEMENT", groups = { "placement" } },
        { id = "size",      set = "what",  label = "DECOR_FG_SIZE",      groups = { "size", "cost" } },
        { id = "mine",      set = "what",  label = "DECOR_FG_MINE",      groups = { "mine" } },
        { id = "source",    set = "from",  label = "DECOR_FG_SOURCE",    groups = { "source", "prof", "seller" } },
        { id = "zone",      set = "from",  label = "DECOR_FG_ZONE",      groups = { "zone" }, find = "DECOR_FM_FIND_ZONE" },
        { id = "rep",       set = "from",  label = "DECOR_FG_REP",       groups = { "rep" } },
        { id = "exp",       set = "from",  label = "DECOR_FG_EXP",       groups = { "exp" } },
        { id = "seasonal",  set = "from",  label = "DECOR_FG_SEASONAL",  groups = { "seasonal" } },
        { id = "price",     set = "from",  label = "DECOR_FG_PRICE",     groups = { "price" } },
        { id = "color",     set = "looks", label = "DECOR_FG_COLOR",     groups = { "color" }, columns = 2 },
        { id = "material",  set = "looks", label = "DECOR_FG_MATERIAL",  groups = { "material" } },
        { id = "palette",   set = "looks", label = "DECOR_FG_PALETTE",   groups = { "palette" } },
        { id = "form",      set = "looks", label = "DECOR_FG_FORM",      groups = { "form" } },
        { id = "motif",     set = "looks", label = "DECOR_FG_MOTIF",     groups = { "motif" } },
        { id = "mood",      set = "looks", label = "DECOR_FG_MOOD",      groups = { "mood" } },
        { id = "formality", set = "looks", label = "DECOR_FG_FORMALITY", groups = { "formality" } },
        { id = "light",     set = "looks", label = "DECOR_FG_LIGHT",     groups = { "light" } },
        { id = "culture",   set = "looks", label = "DECOR_FG_CULTURE",   groups = { "culture", "bculture" } },
        { id = "origin",    set = "looks", label = "DECOR_FG_ORIGIN",    groups = { "origin" } },
        { id = "bstyle",    set = "looks", label = "DECOR_FG_BSTYLE",    groups = { "bstyle" } },
        { id = "more",      set = "looks", label = "DECOR_FM_MORE",      groups = { "condition", "faction", "where" } },
    },
    DECOR_FILTER_BAR_COLUMNS = 6,   -- menu buttons to a row of the bar

    -- The two ticks with a box of their own under the search: no menu lists "new", and
    -- neither shows a chip, because the box says it.
    DECOR_QUICK_TICKS = { "status:uncollected", "status:new" },

    -- The Color menu's squares: one RGB per FacetDB `color` value.
    DECOR_FILTER_SWATCHES = {
        ["red"] = { 0.75, 0.22, 0.17 }, ["dark-red"] = { 0.48, 0.12, 0.12 }, ["orange"] = { 0.90, 0.49, 0.13 },
        ["amber"] = { 0.94, 0.64, 0.04 }, ["gold"] = { 0.83, 0.69, 0.22 }, ["yellow"] = { 0.95, 0.77, 0.06 },
        ["green"] = { 0.25, 0.64, 0.30 }, ["dark-green"] = { 0.12, 0.36, 0.18 }, ["teal"] = { 0.10, 0.60, 0.58 },
        ["blue"] = { 0.20, 0.47, 0.85 }, ["dark-blue"] = { 0.10, 0.20, 0.50 }, ["sky-blue"] = { 0.50, 0.78, 0.95 },
        ["purple"] = { 0.56, 0.27, 0.68 }, ["dark-purple"] = { 0.29, 0.13, 0.40 }, ["violet"] = { 0.62, 0.45, 0.90 },
        ["pink"] = { 0.93, 0.49, 0.69 }, ["brown"] = { 0.55, 0.35, 0.17 }, ["dark-brown"] = { 0.30, 0.19, 0.10 },
        ["tan"] = { 0.82, 0.71, 0.55 }, ["ivory"] = { 0.96, 0.94, 0.86 }, ["gray"] = { 0.58, 0.60, 0.62 },
        ["dark-gray"] = { 0.27, 0.29, 0.31 }, ["black"] = { 0.07, 0.07, 0.08 }, ["white"] = { 1.00, 1.00, 1.00 },
        ["silver"] = { 0.75, 0.78, 0.80 }, ["bronze"] = { 0.80, 0.50, 0.20 }, ["copper"] = { 0.72, 0.45, 0.20 },
    },

    -- The size every screen of the main window shares, so the window never changes
    -- under the player (sidebar, title and status bar come on top of it). A view
    -- gives its spare room to a "fill" track. Goblin with TSM's six extra columns is
    -- the one wider screen: its panel is GOBLIN_GRID.TSM_WIDTH.
    SCREEN = { WIDTH = 972, HEIGHT = 701, PANEL_WIDTH = 964 },   -- PANEL_WIDTH: one panel across, inside the window's padding
    -- Goblin rows hang off the % cell, its right edge this far from the row's left,
    -- so they sit under the headers (whose Item Name column takes the spare width).
    GOBLIN_GRID = { TSM_WIDTH = 1175, PCT_RIGHT = 900, PCT_RIGHT_TSM = 727 },

    -- The Decor screen's sizes: the list's column, the bar of filter menus over the
    -- picture, the plaque under it, and what stands in for them in Full view and in Pets
    -- (HDGR_Selectors_DecorStage.lua adds them up; LayoutConfig_Decor lays them out).
    DECOR_STAGE = {
        LIST_WIDTH = 306,
        MODES_HEIGHT = 28,                   -- Decor | Pets, and room under it for the open filter's gold line
        BAR_ROW = 28, BAR_PAD = 21,          -- a row of menu buttons; what is round the rows
        PLAQUE_PAD = 92, PLAQUE_ROW = 25,    -- frame, title, buttons and foot; one row of the list
        PLAQUE_MAX_ROWS = 5,                 -- past it the list scrolls
        NOTE_HEIGHT = 54, NOTE_LINE = 24,    -- the note's box open; its text on one line while it is shut
        FACTS_HEIGHT = 34,                   -- two lines under the name, across the picture
        HEADING_HEIGHT = 24,                 -- a heading across the list's pictures
        STRIP_HEIGHT = 104, STRIP_COUNT = 13,
        WALL_MAX = 12,
        SCENE_TOP = 84, SCENE_FOOT = 12,     -- the model stands clear of the name and its lines; over a bare foot
        CAMERA_ROOM = 34, CAMERA_GAP = 4,    -- the camera buttons' band under the model; its gap to the plaque
        -- The box under a pet: folded to its title and the Show it on row; open; and one row
        -- of Also knows buttons (more take a second).
        PETS_PLAQUE_FOLDED = 90, PETS_PLAQUE = 122, PETS_ALSO_ROW = 28,
    },

    -- Best first lists a decor that misses at most this many of the scored filters,
    -- or at most half of them once there are many (Find similar ticks a dozen).
    DECOR_BEST_MATCH_MAX_MISSES = 2,

    -- The Decor list's sort orders (session.ui.decor.sort). 12.2 adds "acquired"
    -- (below the table: it reads IS_122).
    DECOR_SORTS = { "name", "newest", "cost", "owned" },
    DECOR_MATCHES = { "all", "best" },   -- every filter fits | the best fits first
    -- 12.2's Recently Acquired collection: the newest this many decor by the game's
    -- acquired dates. Without a cap, a client that dates every decor lists them all.
    RECENTLY_ACQUIRED_MAX = 50,

    -- Crafting history ring-buffer cap. ~110KB worst case in SV.
    CRAFT_HISTORY_CAP = 500,

    -- Lumber farming history ring-buffer cap. Capped lower than craft history (sessions are richer records).
    LUMBER_HISTORY_CAP = 200,

    -- Decor achievement milestone IDs (Items Acquired achievements).
    DECOR_ACHIEVEMENTS = {
        { id = 61308, threshold = 1   },
        { id = 61309, threshold = 5   },
        { id = 61310, threshold = 25  },
        { id = 61311, threshold = 50  },
        { id = 61312, threshold = 100 },
        { id = 61313, threshold = 150 },
        { id = 61314, threshold = 200 },
        { id = 61315, threshold = 250 },
        { id = 61316, threshold = 300 },
        { id = 61317, threshold = 400 },
        { id = 61318, threshold = 500 },
    },

    -- Community Coupon achievement milestone IDs.
    COUPON_ACHIEVEMENTS = {
        { id = 62371, threshold = 50    }, -- Couponing for Beginners
        { id = 62373, threshold = 250   }, -- Coupon Collector
        { id = 62374, threshold = 500   }, -- You Get The Best Deals Anywhere
        { id = 62375, threshold = 1000  }, -- Buying in Bulk
        { id = 62376, threshold = 2000  }, -- Extreme Couponing
        { id = 62377, threshold = 5000  }, -- A Fist Full of Coupons
        { id = 62378, threshold = 10000 }, -- A Few Coupons More
    },

    -- Recipe knowledge state -- 4-state enum returned by decor.craftableState.
    -- String values are the wire-format; codebase preference is the constant form.
    RECIPE_STATE = {
        KnownByCharacter = "known_self",
        KnownByAlt       = "known_alt",
        UnknownOnAccount = "recipe_exists",
        NotARecipe       = "not_a_recipe",
    },

    -- Closed taxonomy of text-color states. SSoT for collection, recipe-knowledge, and severity states.
    -- Keys match RECIPE_STATE so the same value flows into Theme lookup.
    -- Theme:GetTextStateColor / :GetTextStateColorToken consume these.

    -- Atlas per recipe-state for the craft star. Shape AND color both carry the state (colorblind-safe).
    -- All three atlases are line-art over transparent -- SetVertexColor paints cleanly.
    RECIPE_STATE_STAR_ATLAS = {
        known_self    = "tradeskills-star",
        known_alt     = "tradeskills-star-off",
        recipe_exists = "auctionhouse-icon-favorite-off",
    },

    -- Acquire-tab preset chips. SSoT for Selectors, LayoutConfig, Controller, and the reducer.
    -- Single-select source axis; missingOnly is an orthogonal toggle that ANDs with any preset.
    -- Row 1 is HOW you earn it; row 2 is WHAT YOU CAN JUST GO AND BUY. The two
    -- rows are deliberately different questions -- the second exists because a
    -- new player asking "what can I decorate with today" got no useful answer
    -- from a list of achievement and reputation rewards (ReganB, 2026-08-14).
    -- `row = 2` is read by the LayoutConfig chip generator; see acq.presetStrip2.
    ACQ_PRESETS = {
        { value = "achievement",  label = "Achieve"          },
        { value = "reputation",   label = "Rep"              },
        { value = "endeavor",     label = "Endeavor"         },
        { value = "quest",        label = "Quest"            },
        { value = "recipes",      label = "Recipes"          },  -- vendor-level: sells >=1 recipe
        { value = "neighborhood", label = "Neighborhood",     row = 2 },
        { value = "ungated",      label = "Gold, no unlocks", row = 2 },
    },

    -- Recipe Sources preset chips: single-select (UI_SET_TRANSIENT preset). The tab
    -- opens on "all", no filter on (Vamoose, 2026-10-26; the mockup opened on Not
    -- learned). `key` names the label's Locale string.
    RS_PRESETS = {
        { value = "all",       key = "RS_PRESET_ALL"       },
        { value = "unlearned", key = "RS_PRESET_UNLEARNED" },
        { value = "trainer",   key = "RS_PRESET_TRAINER"   },
        { value = "vendor",    key = "RS_PRESET_VENDOR"    },
        { value = "other",     key = "RS_PRESET_OTHER"     },
        { value = "rep",       key = "RS_PRESET_REP"       },
    },
    -- Decor Quests presets, in strip order (the mockup's); each shows its count.
    -- "done" is the warband's (any character finished the decor quest); "here" is
    -- the one chip that reads only this character.
    DQ_PRESETS = {
        { value = "todo",     key = "DQ_PRESET_TODO"     },
        { value = "progress", key = "DQ_PRESET_PROGRESS" },
        { value = "here",     key = "DQ_PRESET_HERE"     },
        { value = "done",     key = "DQ_PRESET_DONE"     },
        { value = "all",      key = "DQ_PRESET_ALL"      },
    },
    -- Reputations presets, in strip order (the mockup's); each shows its count.
    -- buy: something behind the rep is buyable now and not had; earn: a gate this
    -- character can still reach; done: everything behind it collected or known.
    REP_PRESETS = {
        { value = "all",  key = "REP_PRESET_ALL"  },
        { value = "buy",  key = "REP_PRESET_BUY"  },
        { value = "earn", key = "REP_PRESET_EARN" },
        { value = "done", key = "REP_PRESET_DONE" },
    },
    -- A step another character of the warband did: the quest log's own "warband completed" mark.
    DQ_WARBAND_ICON = "|A:warband-completed-icon:14:14|a",   -- 14: a touch over the 12 px check (owner)
    DQ_WHOLE_ZONE_STEPS = 25,   -- a line longer than this is a zone's whole storyline (the detail says so)
    -- The detail's wrapped lines (Bold B, owner 10-30): the widths its selectors measure them at
    -- (HDG.TextMeasure) and the heights its rows give each line. A detail row is about 430 px wide
    -- in its 480 px column (the panel's padding, the list's inset, the scrollbar). step: a ladder
    -- step's who line, from its title column (46), short of the row's edge, and a lone quest's,
    -- from 8, short of its Wpt; next: the Next block's text, inside the box and its padding (10)
    -- each side; way: the block's button (84) and the gap before it; stepOf: "step 12 of 61"
    -- beside Next. The rows set these widths on the text, so it wraps where it was measured.
    DQ_DETAIL_TEXT = { step = 370, next = 410, way = 90, stepOf = 84, body = 15, subheading = 18 },
    -- The Quest Tracker: its header's X, settings cog and arrow and the gap before each (the LayoutConfig's;
    -- the selectors measure the title past them), headPad the header's height over its title's
    -- lines, and the rule row under a step, the line ruleAt down its ruleH.
    DQ_TRACKER = { closeW = 24, cogW = 20, arrowW = 20, gap = 4, headPad = 10, ruleH = 9, ruleAt = 6 },
    DQ_ZONE_MORE_MAX = 4,
    DQ_STEP_SEARCH_MIN = 3,     -- Decor Quests search: the letters before it looks in step names too       -- the Quest Tracker's Collected! card: the decor quests starting in its zone it names (Bold C)
    DQ_CLASS_ID_MAX = 13,       -- the highest classID (Evoker): a class gate holding most of 1..13 names the rest
    -- Recipe Sources filter axes, in tag order: the session.ui.recipeSources set each
    -- reads, its tag's Locale format, and (dropdown axes) the "All X" menu entry.
    -- Profession's menu is the Recipes tab's own (recipes.professionMenuItems).
    -- Selectors, LayoutConfig and the controller all generate from this list.
    RS_FILTER_AXES = {
        { axis = "prof", set = "profFilter", tag = "RS_TAG_PROF" },
        { axis = "exp",  set = "expFilter",  tag = "RS_TAG_EXP",  all = "RS_ALL_EXPANSIONS", head = "RS_HEAD_EXP" },
        { axis = "src",  set = "srcFilter",  tag = "RS_TAG_SRC",  all = "RS_ALL_SOURCES",    head = "RS_HEAD_SRC" },
        { axis = "zone", set = "zoneFilter", tag = "RS_TAG_ZONE", all = "RS_ALL_ZONES",      head = "RS_HEAD_ZONE" },
        { axis = "rep",  set = "repFilter",  tag = "RS_TAG_REP",  all = "RS_ALL_REPS",       head = "RS_HEAD_REP" },
        { axis = "cur",  set = "curFilter",  tag = "RS_TAG_CUR",  all = "RS_ALL_CURRENCIES", head = "RS_HEAD_CUR" },
    },

    -- ACQ_SOURCES (Advanced Filters > Source dropdown) is DERIVED from SOURCE_KINDS.
    -- See "Acquisition source-filter options" near the bottom of this file.

    -- Views that show the catalog refresh badge and trigger a re-sweep on visit.
    -- NOTE: the INITIAL catalog load is not gated by this set -- it runs on the
    -- first main-window open. View-gating the load left session.catalog.status "idle"
    -- on non-set views until the user happened to visit decor/house.
    -- Keys must match the `view` strings in TABS below.
    CATALOG_CONSUMING_TAB_VIEWS = {
        decor        = true,
        acquisition  = true,
        shoppingList = true,
        zoneScanner  = true,
        houseTab     = true,
        -- Blueprints reads catalog rows for its joins, source chips, cost badge,
        -- dye rows and Route to Shopping. Off this list, a refresh queued while it
        -- showed waited for a switch to another tab, so a build made before the
        -- game's storage data loaded (window open across a /reload) stayed on
        -- screen with pieces reading unowned and undyeable (Vamoose, live 12.1,
        -- 2026-09-19: refreshPending stuck true on Blueprints).
        projectsBlueprints = true,
        -- Audit 2026-09-19: every other tab bound to a selector that reads decor
        -- ownership (quantity / numPlaced / isOwned / ownedDecorIDs, directly or
        -- through `calls`). Each held a pending refresh the same way Blueprints
        -- did. Tabs left off read no ownership (Pets, Alts, Architect,
        -- Layouts, Landing, Move Planner, Data, Debug, Config); the floating
        -- lumber window is not a tab and is not covered by this gate.
        styles         = true,
        recipes        = true,
        warehouse      = true,
        mogul          = true,
        projectsPicker = true,
        -- Decor Quests lists catalog decor and reads ownedDecorIDs (Collected, Hide collected).
        decorQuests    = true,
        -- Reputations counts each rep's decor collected (reputations.stats reads ownership).
        reputations    = true,
    },

    -- Views that consume house level/favor/reward data (House tab + Projects/Architect
    -- placement caps). HousingObserver only touches the SHARED C_Housing level/favor
    -- async channel (GetCurrentHouseLevelFavor / GetHouseLevelRewardsForLevel) while one
    -- of these is the active view AND the window is shown -- otherwise HDG's fetches
    -- boomerang into Blizzard's housing dashboard, whose reward track re-inits on every
    -- RECEIVED_HOUSE_LEVEL_REWARDS and blanks the level nodes to "0". See HDGR_HousingObserver.
    HOUSE_LEVEL_VIEWS = {
        houseTab          = true,
        projectsLanding   = true,
        projectsArchitect = true,
        projectsLayouts   = true,
    },

    -- Top-level tabs. Each entry maps to a `view` in LayoutConfig.window.views.
    -- Chrome strip generates one button per entry. Adding a tab = one line here + a matching window.views block.
    TABS = {
        { view = "decor",        label = "Decor" },
        { view = "acquisition",  label = "Acquire" },
        { view = "shoppingList", label = "Shopping List" },
        { view = "zoneScanner",  label = "Zone Scanner" },
        { view = "recipes",      label = "Recipes" },
        { view = "warehouse",    label = "Warehouse" },
        { view = "recipeSources", label = "Recipe Sources" },
        { view = "decorQuests",  label = "Decor Quests" },
        { view = "reputations",  label = "Reputations" },
        { view = "alts",         label = "Alts" },
        { view = "mogul",        label = "Mogul" },
        { view = "styles",       label = "Styles" },
        { view = "houseTab",     label = "House" },
        { view = "projectsLanding",   label = "Projects" },
        { view = "projectsArchitect", label = "Architect" },
        { view = "projectsLayouts",   label = "Layouts" },
        { view = "removalist",        label = "Move Planner" },
        { view = "projectsBlueprints", label = "Blueprints" },
        { view = "projectsPicker",    label = "Add Decor" },       -- opened via "+ Add decor"; not in NAV_TREE
        { view = "data",         label = "Your Data" },
        { view = "debug",        label = "Debug" },
        { view = "config",       label = "Config" },
    },

    -- Sidebar nav tree (flat, always-expanded). Generated by LayoutConfig_Nav + wired by Controller_Nav.
    -- Node kinds: home | parent | header | launcher | config | divider.
    -- Child leaf kinds: mode-leaf (dispatches an action, activePath drives highlight) | view-leaf (plain view switch).
    NAV_TREE = {
        -- Blueprints is sub-nav UNDER House, the headline housing feature.
        -- test_nav_tree cross-checks every nav view against TABS, so this child
        -- and the TABS entry above travel together.
        { kind = "home",   view = "houseTab", label = "House", icon = "housing-map-plot-player-house", children = {
            { label = "Blueprints", view = "projectsBlueprints" },
        }},
        { kind = "divider" },
        { kind = "parent", view = "decor",    label = "Decor", icon = "house-decor-budget-icon" },
        { kind = "parent", view = "acquisition", label = "Acquire", icon = "housing-decor-vendor_32", children = {
            { label = "Shop by Vendor", view = "acquisition" },
            { label = "Decor Quests",   view = "decorQuests" },
            { label = "Reputations",    view = "reputations" },
        }},
        { kind = "parent", view = "recipes", label = "Crafting", icon = "Professions-Crafting-Orders-Icon", children = {
            { label = "Recipes",   view = "recipes" },
            { label = "Recipe Sources", view = "recipeSources" },
            { label = "Warehouse", view = "warehouse" },
            { label = "Alts",      view = "alts" },
        }},
        { kind = "parent", view = "mogul", label = "Mogul", icon = "housing-map-deed", children = {
            { label = "Goblin",    action = "MOGUL_SET_SUBVIEW", payload = { subView = "goblin" }, activePath = "session.ui.mogul.subView", activeValue = "goblin" },
            { label = "Optimizer", action = "MOGUL_SET_SUBVIEW", payload = { subView = "mogul"  }, activePath = "session.ui.mogul.subView", activeValue = "mogul"  },
        }},
        { kind = "parent", view = "styles",   label = "Styles", icon = "catalog-palette-icon", children = {
            { label = "Browse",        action = "STYLES_SET_VIEW", payload = { view = "landing"  }, activePath = "session.ui.styles.view", activeValue = "landing"  },
            { label = "Style Curator", action = "STYLES_SET_VIEW", payload = { view = "curator"  }, activePath = "session.ui.styles.view", activeValue = "curator"  },
            { label = "Smart Sets",    action = "STYLES_SET_VIEW", payload = { view = "smartset" }, activePath = "session.ui.styles.view", activeValue = "smartset" },
        }},
        { kind = "parent", view = "projectsLanding", label = "Projects",
          icon = "decor-ability-layoutmode-default", iconActive = "decor-ability-layoutmode-active",
          iconPressed = "decor-ability-layoutmode-pressed", children = {
            { label = "Architect", view = "projectsArchitect" },
            { label = "Layouts",   view = "projectsLayouts" },
            { label = "Move Planner", view = "removalist" },
        }},
        { kind = "divider" },
        -- Tools: a collapsible group (like the hubs above) but with NO navigable
        -- view -- collapseKey "tools" backs its collapse state; noNavigate -> the
        -- row has no view, so clicking anywhere on it folds the group (the chevron
        -- does the same on every group row). Children are launcher (dispatch-only)
        -- + config view-switches + the debug-gated row.
        { kind = "parent", collapseKey = "tools", noNavigate = true, label = "Tools",
          icon = "decor-controls-inspect-default", iconActive = "decor-controls-inspect-active",
          iconPressed = "decor-controls-inspect-pressed", children = {
            -- Order (owner, 2026-12-01): Config, Import, Export, Your Data, then the
            -- floating windows' launchers.
            { label = "Config",    view = "config" },
            -- Import: launcher (no hubView under noNavigate Tools) -- the action sets
            -- BOTH the Styles tab and the import sub-view, so one dispatch lands the user there.
            { label = "Import",    launcher = "STYLES_OPEN_IMPORT" },
            { label = "Export",    launcher = "STYLES_OPEN_EXPORT" },
            { label = "Your Data", view = "data" },
            { label = "Shopping List", launcher = "SHOPPING_WIDGET_TOGGLE" },
            { label = "Zone Scanner",  launcher = "ZONE_POPUP_TOGGLE" },
            { label = "Quest Tracker", launcher = "DQ_TRACKER_TOGGLE" },
            -- Debug leaf: shown only in debug mode (gatedBy selector -> omitted when false).
            { label = "Debug",     view = "debug", gatedBy = "config.debug" },
        }},
    },

    -- ===== Action types =====
    -- Every dispatched action's `type` must be a value from this table (typos error at load).
    -- Config scope enum (HDG.Config layer). Reducer routes CONFIG_SET to the right SV slot.
    ConfigScope = {
        Profile   = "profile",      -- per-active-profile (default for most settings)
        Character = "character",    -- per-character (keyed by UnitGUID at write time)
        Account   = "account",      -- cross-profile, account-wide (migration flags etc.)
    },

    ACTIONS = {
        CONFIG_SET          = "HDGR_CONFIG_SET",
        CONFIG_SCALE_STEP   = "HDGR_CONFIG_SCALE_STEP",   -- payload: { direction = "inc"|"dec" }
        CONFIG_OPEN_SECTION = "HDGR_CONFIG_OPEN_SECTION", -- payload: { section }; the Config tab at that settings section (a window's settings cog)
        -- PROFILE_SWITCH triggers a wildcard invalidate (re-keys every Config:Get value).
        PROFILE_CREATE      = "HDGR_PROFILE_CREATE",
        PROFILE_SWITCH      = "HDGR_PROFILE_SWITCH",
        PROFILE_DELETE      = "HDGR_PROFILE_DELETE",
        HARD_RESET          = "HDGR_HARD_RESET",
        COLLECTION_RESET    = "HDGR_COLLECTION_RESET",    -- wipes ownedDecorIDs; triggers fresh sweep
        UI_SET_PERSISTENT   = "HDGR_UI_SET_PERSISTENT",   -- writes account.ui[key]
        UI_SET_TRANSIENT    = "HDGR_UI_SET_TRANSIENT",    -- writes session.ui[key] (or session.ui[view][key] if payload.view)
        REMOVALIST_PICK_PLOT = "HDGR_REMOVALIST_PICK_PLOT", -- Removalist 2-click cycle: source -> target -> restart
        REMOVALIST_SWAP     = "HDGR_REMOVALIST_SWAP",     -- swap source <-> target
        REMOVALIST_CLEAR    = "HDGR_REMOVALIST_CLEAR",    -- clear both picks
        REMOVALIST_SET_LETTER_FILTER = "HDGR_REMOVALIST_SET_LETTER_FILTER", -- filter plot list by A/B/C/D (nil = all)
        REMOVALIST_SET_PLOT = "HDGR_REMOVALIST_SET_PLOT", -- map-click: payload.role "source"/"target" sets that pick
        REMOVALIST_SET_FACTION = "HDGR_REMOVALIST_SET_FACTION", -- payload.faction; a switch clears both picks (a plot number names a different plot on the other map)
        -- Atomic per-tab filter reset (per ADR-018). payload.tab discriminates which tab.
        UI_FILTER_RESET     = "HDGR_UI_FILTER_RESET",     -- payload: { tab = "decor"|"acquisition"|"recipes" }
        MAIN_WINDOW_TOGGLE  = "HDGR_MAIN_WINDOW_TOGGLE",  -- flips account.ui.mainWindowShown
        NAV_TOGGLE_GROUP    = "HDGR_NAV_TOGGLE_GROUP",     -- payload: { view }; flips account.ui.nav.collapsedGroups[view]
        SESSION_END         = "HDGR_SESSION_END",          -- PLAYER_LOGOUT; reducer closes window
        -- Pet journal collection/list changed. Bumps session.resolvers.pets.tick;
        -- PetObserver's module index is the data, this is only the re-pull signal.
        PETS_LIST_CHANGED   = "HDGR_PETS_LIST_CHANGED",
        -- COMPANION_UPDATE: what is out has changed. Separate from the LIST
        -- action because the collection has not changed, only the summon state.
        PETS_SUMMONED_CHANGED = "HDGR_PETS_SUMMONED_CHANGED",

        -- Combat lifecycle (driven by CombatMiddleware via PLAYER_REGEN_*).
        COMBAT_ENTER        = "HDGR_COMBAT_ENTER",
        COMBAT_EXIT         = "HDGR_COMBAT_EXIT",
        -- Reducer-mediated queuing (not direct middleware mutation). COMBAT_EXIT
        -- drains the queue after snapshotting it.
        COMBAT_QUEUE_ACTION = "HDGR_COMBAT_QUEUE_ACTION",

        -- Vendor-view items area view mode. payload: { mode = "grid"|"list" }.
        ACQ_SET_ITEMS_VIEW_MODE = "HDGR_ACQ_SET_ITEMS_VIEW_MODE",

        -- Source-preset chip strip. Single-select; dispatching the active preset deselects.
        ACQ_SET_PRESET              = "HDGR_ACQ_SET_PRESET",
        ACQ_TOGGLE_ADVANCED_FILTERS = "HDGR_ACQ_TOGGLE_ADVANCED_FILTERS",
        -- Missing toggle is orthogonal to ACQ_SET_PRESET (ANDs with active source).
        ACQ_TOGGLE_MISSING          = "HDGR_ACQ_TOGGLE_MISSING",
        -- Advanced-filter multi-select toggles. payload: { <axis> = value }; value=="all"
        -- clears the axis set (empty set = "All"). Clone of RECIPES_TOGGLE_EXPANSION.
        ACQ_TOGGLE_EXPANSION        = "HDGR_ACQ_TOGGLE_EXPANSION",   -- payload: { expansion }
        ACQ_TOGGLE_ZONE             = "HDGR_ACQ_TOGGLE_ZONE",        -- payload: { zone }
        ACQ_TOGGLE_REP              = "HDGR_ACQ_TOGGLE_REP",         -- payload: { rep }
        ACQ_TOGGLE_SOURCE           = "HDGR_ACQ_TOGGLE_SOURCE",      -- payload: { source }
        ACQ_TOGGLE_FACTION          = "HDGR_ACQ_TOGGLE_FACTION",     -- payload: { faction }
        ACQ_TOGGLE_CURRENCY         = "HDGR_ACQ_TOGGLE_CURRENCY",    -- payload: { currency } (a Format.CostKey)
        -- Current zone button: replaces the whole Zone set at once. payload: { zones = set }
        ACQ_SET_ZONE_FILTER         = "HDGR_ACQ_SET_ZONE_FILTER",

        -- ===== Structured logging =====
        LOG_PUSH            = "HDGR_LOG_PUSH",            -- payload: { tag, level, text, timestamp, duration, metadata }
        LOG_CLEAR           = "HDGR_LOG_CLEAR",           -- payload: { tag? }  (omit = clear all)
        LOG_SET_FILTER      = "HDGR_LOG_SET_FILTER",      -- payload: { tag?, level?, autoScroll? }
        LOG_TOGGLE_AUTOSCROLL = "HDGR_LOG_TOGGLE_AUTOSCROLL",
        LOG_TRACE_TOGGLE    = "HDGR_LOG_TRACE_TOGGLE",    -- payload: { tag, on }  (tag="*" disables all)

        -- ===== Catalog reconciliation =====
        -- Fine-grained mutations dispatched by HousingCatalogObserver (per ADR-012).
        -- Hot UI actions never invalidate the catalog cache.
        COLLECTION_BULK_LOAD           = "HDGR_COLLECTION_BULK_LOAD",           -- payload: { owned, swept_at, clientVer, catalogSchemaVersion }
        COLLECTION_ITEM_LEARNED        = "HDGR_COLLECTION_ITEM_LEARNED",        -- payload: { decorID }
        COLLECTION_ITEM_REMOVED        = "HDGR_COLLECTION_ITEM_REMOVED",        -- payload: { decorID }
        COLLECTION_CATALOG_ROW_ADDED   = "HDGR_COLLECTION_CATALOG_ROW_ADDED",   -- payload: { decorID, entry }
        -- Mutable count fields changed; static row fields stay. Reducer patches 6 fields in place.
        COLLECTION_CATALOG_ROW_COUNTS_UPDATED = "HDGR_COLLECTION_CATALOG_ROW_COUNTS_UPDATED", -- payload: { decorID, counts = { quantity, numPlaced, numStored, remainingRedeemable, destroyableInstanceCount, firstAcquisitionBonus } }

        -- Pure signal: catalog searcher results hot; BindingEngine re-resolves modelPreview bindings.
        DECOR_CATALOG_READY = "HDGR_DECOR_CATALOG_READY",

        -- ===== Filter + collection actions =====
        DECOR_TOGGLE_FILTER           = "HDGR_DECOR_TOGGLE_FILTER",     -- payload: { tick = "group:value" }
        DECOR_CLEAR_FILTERS           = "HDGR_DECOR_CLEAR_FILTERS",     -- payload: { menu = DECOR_FILTER_MENUS id }
        DECOR_FIND_SIMILAR            = "HDGR_DECOR_FIND_SIMILAR",      -- payload: { ticks = { [tick] = true } }
        DECOR_TOGGLE_ONLY_STORED      = "HDGR_DECOR_TOGGLE_ONLY_STORED",
        DECOR_SET_SEARCH              = "HDGR_DECOR_SET_SEARCH",        -- payload: { query = string }
        DECOR_SET_LIST_ORDER          = "HDGR_DECOR_SET_LIST_ORDER",    -- payload: { order = "sort:<DECOR_SORTS>" | "match:<DECOR_MATCHES>" }
        DECOR_SET_LIST_MODE           = "HDGR_DECOR_SET_LIST_MODE",     -- payload: { mode = "names" | "pictures" }
        DECOR_TOGGLE_HOW              = "HDGR_DECOR_TOGGLE_HOW",
        PETS_TOGGLE_FILTER            = "HDGR_PETS_TOGGLE_FILTER",      -- payload: { tick = "group:value" } (HDG.PetFilters)
        PETS_ADD_KIND                 = "HDGR_PETS_ADD_KIND",           -- payload: { kind }; ticks it and empties the search
        PETS_CLEAR_FILTERS            = "HDGR_PETS_CLEAR_FILTERS",      -- payload: { menu? }; no menu = every filter and the search
        PETS_SET_SORT                 = "HDGR_PETS_SET_SORT",           -- payload: { sort = <PETS.SORTS> }
        PETS_SHOW_ON                  = "HDGR_PETS_SHOW_ON",            -- payload: { decorID? }; none = the floor
        PETS_TOGGLE_BESIDE_YOU        = "HDGR_PETS_TOGGLE_BESIDE_YOU",
        DECOR_SELECT                  = "HDGR_DECOR_SELECT",            -- payload: { itemID?, variantKey? }; empty clears the selection
        DECOR_PICK                    = "HDGR_DECOR_PICK",              -- payload: { op = "set"|"add"|"remove", rows = { { itemID, variantKey } }, focus?, anchor? }
        FAVORITE_TOGGLE               = "HDGR_FAVORITE_TOGGLE",         -- payload: { itemID }
        FAVORITES_SET                 = "HDGR_FAVORITES_SET",           -- payload: { itemIDs, on }
        MY_TAG_SET                    = "HDGR_MY_TAG_SET",              -- payload: { itemIDs = { id, ... }, tag, on = bool }
        NOTE_SET                      = "HDGR_NOTE_SET",                -- payload: { itemID, text, ts? }
        NOTE_CLEAR                    = "HDGR_NOTE_CLEAR",              -- payload: { itemID }
        VENDOR_NOTE_SET               = "HDGR_VENDOR_NOTE_SET",         -- payload: { npcID, text, ts? }
        VENDOR_NOTE_CLEAR             = "HDGR_VENDOR_NOTE_CLEAR",       -- payload: { npcID }

        -- ===== Per-character roster (alts data layer) ===============
        -- account.characters[charKey] holds per-char professions + known recipes.
        -- CHARACTER_PROFESSION_UPDATED payload: { charKey, name, realm, class, classFile, profName,
        --   skillLines = { [expName] = { current, max } }, knownRecipes = { [recipeID] = true } }
        CHARACTER_PROFESSION_UPDATED = "HDGR_CHARACTER_PROFESSION_UPDATED",
        -- CHARACTER_RECIPES_SYNCED payload: { charKey, name, realm, class, classFile,
        --   add = { [professionID] = { name = <localized root name>, spells = { [spellID] = true } } },
        --   remove = { [recordKey] = { [spellID] = true } } }. The spellbook pass's decor-recipe
        --   delta for the logged-in character (ProfessionScanner:SyncKnownDecorRecipes).
        CHARACTER_RECIPES_SYNCED     = "HDGR_CHARACTER_RECIPES_SYNCED",
        -- RECIPE_DATA_CAPTURED payload: { recipes = { [itemID] = { reagents = {[id]=qty},
        --   profession, spellID } }, subRecipes? = same shape + categoryName }. Ungated capture
        -- of decor-recipe data (+ the sub-recipe craft-graph closure) from ANY opened profession
        -- (own or a guildmate's window). Merges into account.recipeCapture / .subRecipeCapture --
        -- the runtime overrides read over the shipped seed DBs. See docs/RECIPE_CAPTURE_ARCHITECTURE.
        RECIPE_DATA_CAPTURED         = "HDGR_RECIPE_DATA_CAPTURED",
        -- RECIPE_HARVEST_PROGRESS payload: { phase = "headers"|"profession"|"complete"|"error"|"cancelled",
        --   done?, total?, name?, reason? }. Guild recipe harvest choreography state
        -- (session.recipeHarvest) -- drives the Recipes title Scan Guild button label.
        RECIPE_HARVEST_PROGRESS      = "HDGR_RECIPE_HARVEST_PROGRESS",
        CHARACTER_DELETED            = "HDGR_CHARACTER_DELETED",            -- payload: { charKey }
        CHARACTER_HIDDEN_TOGGLE      = "HDGR_CHARACTER_HIDDEN_TOGGLE",      -- payload: { charKey }
        -- Per-char Essence of Lumber snapshot (chrome badge + alts hover).
        -- payload: { charKey, name, realm, class, classFile, bag, bank }
        CHARACTER_ESSENCE_UPDATED    = "HDGR_CHARACTER_ESSENCE_UPDATED",
        -- Per-char decor-reagent snapshots (cross-character stock in the
        -- MaterialStock hover). Bags and bank are separate actions because bank
        -- counts are unreadable until BANKFRAME_OPENED -- one action would let a
        -- bags sweep on a bank-less alt zero a good bank map.
        -- payload: { charKey, name, realm, class, classFile,
        --            counts = {[itemID]=n}, at = time() }
        CHARACTER_REAGENT_BAGS_UPDATED = "HDGR_CHARACTER_REAGENT_BAGS_UPDATED",
        CHARACTER_REAGENT_BANK_UPDATED = "HDGR_CHARACTER_REAGENT_BANK_UPDATED",

        -- Pure signal; gated modules (CollectionReconciler, BagObserver) catch up after sleeping.
        MAIN_WINDOW_OPENING          = "HDGR_MAIN_WINDOW_OPENING",

        ALTS_SET_CHARS_POPULATION    = "HDGR_ALTS_SET_CHARS_POPULATION",  -- payload: { population = "active"|"hidden" }

        -- ===== HouseTab dashboard =====
        HOUSE_SNAPSHOT_UPDATED          = "HDGR_HOUSE_SNAPSHOT_UPDATED",          -- payload: { snapshot = table }
        HOUSE_CAPACITY_CACHED           = "HDGR_HOUSE_CAPACITY_CACHED",           -- payload: { owned, exempt, max } -- persisted last-known decor storage (survives reload for the buy picker)
        HOUSE_LIST_UPDATED              = "HDGR_HOUSE_LIST_UPDATED",              -- payload: { houses = [{houseGUID, neighborhoodName, faction, ...}] }
        HOUSE_LEVEL_UPDATED             = "HDGR_HOUSE_LEVEL_UPDATED",             -- payload: { houseGUID, level, favor, maxLevel, thresholds }
        ACTIVE_NEIGHBORHOOD_UPDATED     = "HDGR_ACTIVE_NEIGHBORHOOD_UPDATED",     -- payload: { neighborhoodGUID = string|nil }
        HOUSE_REWARDS_RECEIVED          = "HDGR_HOUSE_REWARDS_RECEIVED",          -- payload: { level, rewards = {...} }
        DAILY_BESTOWED_UPDATED          = "HDGR_DAILY_BESTOWED_UPDATED",          -- payload: { name, quote, dateKey }
        DAILY_ORC_QUOTE_SET             = "HDGR_DAILY_ORC_QUOTE_SET",             -- payload: { quote = string }
        -- Account-side layout customizations. Persist across sessions; nil = use WIDGET_DEFAULTS.
        HOUSETAB_TOGGLE_WIDGET          = "HDGR_HOUSETAB_TOGGLE_WIDGET",          -- payload: { widgetID = string }
        HOUSETAB_SET_ORDER              = "HDGR_HOUSETAB_SET_ORDER",              -- payload: { widgetID = string, order = number }
        HOUSETAB_SET_ORDERS             = "HDGR_HOUSETAB_SET_ORDERS",             -- payload: { orders = { [widgetID] = number } }  -- bulk replace
        HOUSETAB_REORDER_WIDGET         = "HDGR_HOUSETAB_REORDER_WIDGET",         -- payload: { orderedIDs = {id,...}, srcID, insertIdx }
        HOUSETAB_SET_WIDTH              = "HDGR_HOUSETAB_SET_WIDTH",              -- payload: { widgetID = string, width = "third"|"twoThirds"|"full" }
        HOUSETAB_RESIZE_WIDGET          = "HDGR_HOUSETAB_RESIZE_WIDGET",          -- payload: { widgetID = string, height = number }
        HOUSETAB_RESET_LAYOUT           = "HDGR_HOUSETAB_RESET_LAYOUT",
        HOUSETAB_TOGGLE_PICKER          = "HDGR_HOUSETAB_TOGGLE_PICKER",
        HOUSETAB_TOGGLE_DESIGN_MODE     = "HDGR_HOUSETAB_TOGGLE_DESIGN_MODE",

        -- ===== HouseEditor companion =====
        -- Taint-safe standalone window; parents to HouseEditorFrame for visibility cascade.
        COMPANION_TOGGLE             = "HDGR_COMPANION_TOGGLE",
        COMPANION_SET_MODE           = "HDGR_COMPANION_SET_MODE",           -- payload: { mode = "catalog"|"styles"|"rooms"|"snapshots"|"themes"|"collections"|"recent" }
        COMPANION_SELECT_ITEM        = "HDGR_COMPANION_SELECT_ITEM",        -- payload: { itemID = number|string, keepOpen = bool? }
        COMPANION_SET_POSITION       = "HDGR_COMPANION_SET_POSITION",       -- payload: { x, y } -- persists window placement
        COMPANION_TOGGLE_COST        = "HDGR_COMPANION_TOGGLE_COST",        -- flips the cost-badge visibility
        COMPANION_TOGGLE_OWNED_ONLY  = "HDGR_COMPANION_TOGGLE_OWNED_ONLY",  -- flips Owned only (the grid shows owned decor alone)
        COMPANION_SET_TILE_SIZE      = "HDGR_COMPANION_SET_TILE_SIZE",      -- payload: { size = "S"|"M"|"L"|"XL" } -- saved
        COMPANION_SET_COLUMNS        = "HDGR_COMPANION_SET_COLUMNS",        -- payload: { columns = 2..6 } -- saved
        COMPANION_TOGGLE_PICKER      = "HDGR_COMPANION_TOGGLE_PICKER",      -- opens / closes the list picker over the grid
        COMPANION_SET_LAUNCHER_POSITION = "HDGR_COMPANION_SET_LAUNCHER_POSITION", -- payload: { x, y }
        COMPANION_TOGGLE_GROUP       = "HDGR_COMPANION_TOGGLE_GROUP",       -- payload: { key = "loose"|"cat:<n>"|"smartsets" } -- folds a sidebar group

        -- Once per session; lets all consumers read strictly instead of calling UnitName/GetRealmName/UnitClass independently.
        SESSION_IDENTITY_SET         = "HDGR_SESSION_IDENTITY_SET",         -- payload: { name, realm, class, classFile }; reducer computes charKey
        -- HolidayObserver, on a change: whether the Feast of Winter Veil is on now.
        HOLIDAY_SET                  = "HDGR_HOLIDAY_SET",                  -- payload: { winterVeil = its start year, or 0 when off }


        -- ===== Recipe Sources tab =====
        -- One multi-select toggle for all six filter axes: the payload's one key names
        -- the axis (prof / exp / src / zone / rep / cur), its value the member; "all"
        -- clears the set. A filter dropdown dispatches { [payloadKey] = value }.
        RS_TOGGLE_FILTER                 = "HDGR_RS_TOGGLE_FILTER",                 -- payload: { <axis> = value|"all" }
        RS_TOGGLE_GROUP                  = "HDGR_RS_TOGGLE_GROUP",                  -- payload: { key = "P:<profession>"|"T:<group>" }
        DQ_TOGGLE_FILTER                 = "HDGR_DQ_TOGGLE_FILTER",                 -- payload: { exp|kind = value|"all" }
        DQ_TOGGLE_GROUP                  = "HDGR_DQ_TOGGLE_GROUP",                  -- payload: { key = "E:<expansion>"|"treasure" }
        DQ_OPEN_FOLD                     = "HDGR_DQ_OPEN_FOLD",                     -- payload: { key = "<decorID>:<first step>" }
        DQ_PICK_STEP                     = "HDGR_DQ_PICK_STEP",                     -- payload: { key = "d:<decorID>"|"k:<lineID>", quest, tracked }
        DQ_TOGGLE_CHAPTER                = "HDGR_DQ_TOGGLE_CHAPTER",                -- payload: { lineID }
        DQ_TRACK                         = "HDGR_DQ_TRACK",                         -- payload: { key = "d:<id>"|"k:<lineID>"|"camp:<id>", quest, rows }
        DQ_TRACK_STOP                    = "HDGR_DQ_TRACK_STOP",
        DQ_TRACKER_TOGGLE                = "HDGR_DQ_TRACKER_TOGGLE",                -- payload: nil | { visible }
        DQ_TRACKER_EXPAND                = "HDGR_DQ_TRACKER_EXPAND",
        DQ_TRACKER_POSITION_SET          = "HDGR_DQ_TRACKER_POSITION_SET",          -- payload: { x, y }
        DQ_SHOW                          = "HDGR_DQ_SHOW",                          -- payload: { viewMode, selected, group, chapter }
        DQ_ALT_SCANNED                   = "HDGR_DQ_ALT_SCANNED",                   -- payload: { charKey, name, classFile, at, progress }

        -- Mogul tab UI state (mode = "profit"|"collection"; viewMode = "char"|"account"; optimizeBy).
        MOGUL_SET_MODE               = "HDGR_MOGUL_SET_MODE",
        MOGUL_SET_VIEW               = "HDGR_MOGUL_SET_VIEW",
        MOGUL_SET_OPTIMIZE_BY        = "HDGR_MOGUL_SET_OPTIMIZE_BY",
        MOGUL_SET_SUBVIEW            = "HDGR_MOGUL_SET_SUBVIEW",           -- payload: { subView = "mogul"|"goblin"|"config" }
        -- Supply Impact: mode = "off"|"smooth"|"cap"
        MOGUL_SET_SUPPLY_MODE        = "HDGR_MOGUL_SET_SUPPLY_MODE",
        MOGUL_SET_SUPPLY_SMOOTH      = "HDGR_MOGUL_SET_SUPPLY_SMOOTH",     -- payload: { pct = number }
        MOGUL_SET_SUPPLY_CAP         = "HDGR_MOGUL_SET_SUPPLY_CAP",        -- payload: { n = number }
        -- Frugal mode: bias planner toward low-lumber crafts.
        MOGUL_TOGGLE_FRUGAL          = "HDGR_MOGUL_TOGGLE_FRUGAL",
        -- ===== Goblin sub-view =====
        GOBLIN_SET_PROFESSION        = "HDGR_GOBLIN_SET_PROFESSION",
        GOBLIN_SET_EXPANSION         = "HDGR_GOBLIN_SET_EXPANSION",
        GOBLIN_SET_SEARCH            = "HDGR_GOBLIN_SET_SEARCH",
        GOBLIN_SET_KNOWLEDGE         = "HDGR_GOBLIN_SET_KNOWLEDGE",        -- payload: { mode = "all"|"known"|"alt" }
        GOBLIN_SET_QUEUE             = "HDGR_GOBLIN_SET_QUEUE",            -- payload: { mode = "all"|"only"|"hide" }
        GOBLIN_TOGGLE_AUCTIONS       = "HDGR_GOBLIN_TOGGLE_AUCTIONS",
        GOBLIN_TOGGLE_HAVE_LUMBER    = "HDGR_GOBLIN_TOGGLE_HAVE_LUMBER",
        GOBLIN_SET_SORT              = "HDGR_GOBLIN_SET_SORT",             -- payload: { col = "name"|"lumber"|... }
        GOBLIN_TOGGLE_ROW_EXPAND     = "HDGR_GOBLIN_TOGGLE_ROW_EXPAND",   -- payload: { itemID }
        PRICES_SET_PREFERRED_SOURCE  = "HDGR_PRICES_SET_PREFERRED_SOURCE", -- payload: { source = "TSM"|"Auctionator"|"Direct"|nil }

        -- ===== Crafting queue + history =====
        -- CRAFT_QUEUE_DECREMENT matches by (position, recipeID) -- both needed for uniqueness.
        CRAFT_QUEUE_ADD       = "HDGR_CRAFT_QUEUE_ADD",       -- payload: { recipeID, itemID, qty }
        CRAFT_QUEUE_ADD_ALL   = "HDGR_CRAFT_QUEUE_ADD_ALL",   -- payload: { itemIDs }, one of each
        CRAFT_QUEUE_REMOVE    = "HDGR_CRAFT_QUEUE_REMOVE",    -- payload: { position }
        CRAFT_QUEUE_CLEAR     = "HDGR_CRAFT_QUEUE_CLEAR",
        CRAFT_QUEUE_DECREMENT = "HDGR_CRAFT_QUEUE_DECREMENT", -- payload: { recipeID, qty, position }
        -- `completed` field guards against phantom entries from multi-craft DECREMENT no-ops.
        CRAFT_HISTORY_PUSH    = "HDGR_CRAFT_HISTORY_PUSH",    -- payload: { eventType, recipeID, itemID, qty, completed, timestamp? }
        LUMBER_HISTORY_PUSH   = "HDGR_LUMBER_HISTORY_PUSH",   -- payload: { lumberID, charKey, startedAt, finalizedAt, sessionTotal, zone?, character?, realm? }

        -- ===== Recipes tab session UI =====
        RECIPES_TOGGLE_PROFESSION  = "HDGR_RECIPES_TOGGLE_PROFESSION",  -- payload: { profession = <name>|"all" }
        RECIPES_TOGGLE_EXPANSION   = "HDGR_RECIPES_TOGGLE_EXPANSION",   -- payload: { expansion = <display>|"all" }
        -- filter chips: "all"|"known"|"ready"
        RECIPES_SET_LIST_FILTER    = "HDGR_RECIPES_SET_LIST_FILTER",    -- payload: { filter }
        RECIPES_SELECT_MATERIAL     = "HDGR_RECIPES_SELECT_MATERIAL",    -- payload: { itemID|nil }
        RECIPES_SET_WH_MAT_SEARCH   = "HDGR_RECIPES_SET_WH_MAT_SEARCH",  -- payload: { query }
        RECIPES_SET_SEARCH         = "HDGR_RECIPES_SET_SEARCH",         -- payload: { query }
        RECIPES_SET_MATERIALS_DEPTH       = "HDGR_RECIPES_SET_MATERIALS_DEPTH",       -- payload: { value = "direct"|"raw" }
        RECIPES_TOGGLE_MATERIALS_GROUPING = "HDGR_RECIPES_TOGGLE_MATERIALS_GROUPING",
        RECIPES_SELECT_RECIPE      = "HDGR_RECIPES_SELECT_RECIPE",      -- payload: { recipeID }
        -- Queue-row toggle: nil if recipeID matches current, else set. Scopes the materials list when set.
        RECIPES_TOGGLE_QUEUE_SELECTION = "HDGR_RECIPES_TOGGLE_QUEUE_SELECTION", -- payload: { recipeID }
        -- Opened from another window (the shopping list): selects the recipe AND gives it the materials list.
        RECIPES_SHOW_RECIPE        = "HDGR_RECIPES_SHOW_RECIPE",        -- payload: { recipeID }

        -- ===== Cross-feature observer dispatches =====
        -- Bulk payload avoids per-item dispatch spam in debug mode.
        ITEM_INFO_RESOLVED         = "HDGR_ITEM_INFO_RESOLVED",         -- payload: { itemIDs = { [n] = itemID }, count = n }
        NPC_NAMES_RESOLVED         = "HDGR_NPC_NAMES_RESOLVED",         -- payload: { entries = { { npcID, name } } }
        QUEST_STATUS_RESOLVED      = "HDGR_QUEST_STATUS_RESOLVED",      -- payload: { questID = N }
        QUEST_TITLES_RESOLVED      = "HDGR_QUEST_TITLES_RESOLVED",      -- no payload: quest titles arrived (batched)
        QUEST_LOG_CHANGED          = "HDGR_QUEST_LOG_CHANGED",          -- no payload: a quest entered or left the log
        QUEST_OBJECTIVES_CHANGED   = "HDGR_QUEST_OBJECTIVES_CHANGED",   -- no payload: objectives moved on a quest in the log
        FONTS_BUILT                = "HDGR_FONTS_BUILT",                -- no payload: the Theme rebuilt its fonts (a scheme or font face change)
        -- First character to record a completion wins; stored account-wide.
        QUEST_COMPLETION_RECORDED  = "HDGR_QUEST_COMPLETION_RECORDED",  -- payload: { completions = { [questID]={name,class} } }
        ACHIEVEMENT_STATUS_RESOLVED = "HDGR_ACHIEVEMENT_STATUS_RESOLVED", -- payload: { achievementID = N }
        BAG_INVENTORY_UPDATED      = "HDGR_BAG_INVENTORY_UPDATED",      -- payload: { tick }

        -- ===== PriceSource =====
        PRICES_CONFIG_CHANGED         = "HDGR_PRICES_CONFIG_CHANGED",
        PRICES_DIRECT_SCAN_STARTED    = "HDGR_PRICES_DIRECT_SCAN_STARTED",  -- payload: { total }
        PRICES_DIRECT_SCAN_PROGRESS   = "HDGR_PRICES_DIRECT_SCAN_PROGRESS", -- payload: { found, total }
        PRICES_DIRECT_SCAN_BATCH      = "HDGR_PRICES_DIRECT_SCAN_BATCH",    -- payload: { prices = { [itemID] = copper } }
        PRICES_DIRECT_SCAN_COMPLETED  = "HDGR_PRICES_DIRECT_SCAN_COMPLETED",-- payload: { neededItems = {[itemID]=true}, now = ts }
        PRICES_OWNED_AUCTIONS_UPDATED = "HDGR_PRICES_OWNED_AUCTIONS_UPDATED",-- payload: { auctions = { [itemID] = { qty, buyout } } }
        -- Written on MAIN_WINDOW_OPENING + ToggleMockTSM so Config selectors stay pure.
        PRICES_ADDONS_AVAILABILITY_CHANGED = "HDGR_PRICES_ADDONS_AVAILABILITY_CHANGED",-- payload: { tsm = bool, auctionator = bool }

        -- ===== Styles =====
        STYLES_SET_VIEW              = "HDGR_STYLES_SET_VIEW",              -- payload: { view = "landing"|"detail"|"curator"|"smartset"|"import" }
        STYLES_INVALIDATE_CACHE      = "HDGR_STYLES_INVALIDATE_CACHE",
        STYLES_LANDING_SET_FILTER    = "HDGR_STYLES_LANDING_SET_FILTER",    -- payload: { filter = "all"|"style"|"smartset"|"shopping"|"snapshot"|"concept"|"collection" }
        STYLES_LANDING_TOGGLE_SECTION = "HDGR_STYLES_LANDING_TOGGLE_SECTION", -- payload: { type = string }
        STYLES_LANDING_TOGGLE_CATEGORY = "HDGR_STYLES_LANDING_TOGGLE_CATEGORY", -- payload: { key = "cat:<n>"|"loose" }
        STYLES_LANDING_SET_SEARCH    = "HDGR_STYLES_LANDING_SET_SEARCH",    -- payload: { text = string } -- the Browse list's own search slot
        STYLES_SELECT_COLLECTION     = "HDGR_STYLES_SELECT_COLLECTION",     -- payload: { collectionID = string }
        STYLES_DETAIL_SELECT_ITEM    = "HDGR_STYLES_DETAIL_SELECT_ITEM",    -- payload: { itemID = number }
        STYLES_DETAIL_SET_SEARCH     = "HDGR_STYLES_DETAIL_SET_SEARCH",     -- payload: { text = string }
        STYLES_CURATOR_SET_SOURCE    = "HDGR_STYLES_CURATOR_SET_SOURCE",    -- payload: { mode = "unassigned"|"all"|"style:<id>" }
        STYLES_CURATOR_TOGGLE_TAG    = "HDGR_STYLES_CURATOR_TOGGLE_TAG",    -- payload: { tag = string } -- the My Tags filter
        STYLES_CURATOR_CLEAR_TAGS    = "HDGR_STYLES_CURATOR_CLEAR_TAGS",
        STYLES_CURATOR_SET_SEARCH    = "HDGR_STYLES_CURATOR_SET_SEARCH",    -- payload: { text = string } -- card-grid name filter
        STYLES_CURATOR_SET_CATEGORY  = "HDGR_STYLES_CURATOR_SET_CATEGORY",  -- payload: { categoryID = number|nil }
        STYLES_CURATOR_SET_SUBCATEGORY = "HDGR_STYLES_CURATOR_SET_SUBCATEGORY", -- payload: { subcategoryID = number|nil }
        STYLES_CURATOR_TOGGLE_SELECT = "HDGR_STYLES_CURATOR_TOGGLE_SELECT", -- payload: { itemID = number }
        STYLES_CURATOR_CLEAR_SELECT  = "HDGR_STYLES_CURATOR_CLEAR_SELECT",
        STYLES_CURATOR_MOVE          = "HDGR_STYLES_CURATOR_MOVE",          -- payload: { itemIDs = {itemID...} (the shown selection), targetID? = string, copy? = bool } -- copy=true keeps items in source
        STYLES_CURATOR_UNDO          = "HDGR_STYLES_CURATOR_UNDO",
        STYLES_CURATOR_UNDO_AT       = "HDGR_STYLES_CURATOR_UNDO_AT",       -- payload: { ord = N } -- cascade-undo from top to ord
        STYLES_CURATOR_HOVER         = "HDGR_STYLES_CURATOR_HOVER",         -- payload: { itemID = number? }
        STYLES_CURATOR_SELECT_TARGET = "HDGR_STYLES_CURATOR_SELECT_TARGET", -- payload: { targetID = string? }
        STYLES_CREATE_STYLE          = "HDGR_STYLES_CREATE_STYLE",          -- payload: { displayName = string }
        STYLES_RENAME_STYLE          = "HDGR_STYLES_RENAME_STYLE",          -- payload: { collectionID, displayName }
        STYLES_DUPLICATE_STYLE       = "HDGR_STYLES_DUPLICATE_STYLE",       -- payload: { collectionID }
        STYLES_DELETE_STYLE          = "HDGR_STYLES_DELETE_STYLE",          -- payload: { collectionID }
        -- Export is a controller side-effect; Delete reuses STYLES_DELETE_STYLE.
        STYLES_EDIT_STYLE            = "HDGR_STYLES_EDIT_STYLE",            -- payload: { collectionID }

        -- Style categories (spec HDGR_STYLE_CATEGORIES_SPEC_2026-09-04 s3.1)
        STYLE_CATEGORY_CREATE        = "HDGR_STYLE_CATEGORY_CREATE",        -- payload: { name = string, fileStyleID? = "style:<slug>" } -- name match reuses; fileStyleID files in the same dispatch
        STYLE_CATEGORY_RENAME        = "HDGR_STYLE_CATEGORY_RENAME",        -- payload: { categoryID = "cat:<n>", name = string }
        STYLE_CATEGORY_DELETE        = "HDGR_STYLE_CATEGORY_DELETE",        -- payload: { categoryID = "cat:<n>" } -- members become loose, never deleted
        STYLE_SET_CATEGORY           = "HDGR_STYLE_SET_CATEGORY",           -- payload: { collectionID = "style:<slug>", categoryID? = "cat:<n>" } -- nil = not in a category
        STYLES_SMARTSET_BEGIN          = "HDGR_STYLES_SMARTSET_BEGIN",          -- payload: { id? = string }
        STYLES_SMARTSET_SET_FIELD      = "HDGR_STYLES_SMARTSET_SET_FIELD",      -- payload: { field = "displayName"|"description", value = string }
        STYLES_SMARTSET_SET_AXIS       = "HDGR_STYLES_SMARTSET_SET_AXIS",       -- payload: { axis = string }
        STYLES_SMARTSET_SET_SEVERITY_TAB = "HDGR_STYLES_SMARTSET_SET_SEVERITY_TAB", -- payload: { sev = "all"|"signature"|"accent"|"versatile"|"clashing" }
        STYLES_SMARTSET_TOGGLE_TAG     = "HDGR_STYLES_SMARTSET_TOGGLE_TAG",     -- payload: { axis, tag, severity }
        STYLES_SMARTSET_CLEAR_ALL      = "HDGR_STYLES_SMARTSET_CLEAR_ALL",
        STYLES_SMARTSET_SAVE           = "HDGR_STYLES_SMARTSET_SAVE",
        STYLES_SMARTSET_CANCEL         = "HDGR_STYLES_SMARTSET_CANCEL",
        STYLES_SNAPSHOT_PLACED         = "HDGR_STYLES_SNAPSHOT_PLACED",         -- payload: { items=[itemID...], takenAt, displayName }
        STYLES_PLACED_DECOR_OBSERVED_BATCH = "HDGR_STYLES_PLACED_DECOR_OBSERVED_BATCH", -- payload: { entries = [{decorGUID, decorID, itemID?, name?}] }
        STYLES_PLACED_DECOR_REMOVED        = "HDGR_STYLES_PLACED_DECOR_REMOVED",        -- payload: { decorGUID } -- also appends a "removed" RecentActivity event
        STYLES_PLACED_DECOR_CLEAR          = "HDGR_STYLES_PLACED_DECOR_CLEAR",
        -- Recent Activity: persisted per-house edit-session history.
        RECENT_SESSION_START           = "HDGR_RECENT_SESSION_START",           -- payload: { houseKey }
        RECENT_DECOR_PLACED            = "HDGR_RECENT_DECOR_PLACED",            -- payload: { houseKey, itemID }
        STYLES_IMPORT_SET_URL          = "HDGR_STYLES_IMPORT_SET_URL",          -- payload: { text = string }
        STYLES_IMPORT_PARSE            = "HDGR_STYLES_IMPORT_PARSE",
        STYLES_IMPORT_SET_DESTINATION  = "HDGR_STYLES_IMPORT_SET_DESTINATION",  -- payload: { destination = "style"|"set"|"shopping" }
        STYLES_IMPORT_SET_TITLE        = "HDGR_STYLES_IMPORT_SET_TITLE",        -- payload: { text = string } -- editable import title (seeds the committed name)
        STYLES_IMPORT_COMMIT           = "HDGR_STYLES_IMPORT_COMMIT",           -- payload: { displayName? = string } -- Shopping List
        STYLES_IMPORT_COMMIT_AS_STYLE  = "HDGR_STYLES_IMPORT_COMMIT_AS_STYLE",  -- payload: { displayName? = string } -- My Styles (type=style collection)
        STYLES_IMPORT_COMMIT_AS_SET    = "HDGR_STYLES_IMPORT_COMMIT_AS_SET",    -- payload: { displayName? = string } -- Project Set (account.furnishingSets entry)
        STYLES_IMPORT_COMMIT_AS_SMARTSET = "HDGR_STYLES_IMPORT_COMMIT_AS_SMARTSET", -- no payload -- a parsed Smart Set code -> a new Smart Set
        STYLES_IMPORT_RESET            = "HDGR_STYLES_IMPORT_RESET",
        STYLES_OPEN_IMPORT             = "HDGR_STYLES_OPEN_IMPORT",            -- open Import view fresh: sets Styles tab + import sub-view + resets. Used by the in-Styles button AND the Tools > Import nav leaf.
        STYLES_OPEN_EXPORT             = "HDGR_STYLES_OPEN_EXPORT",            -- open Export view fresh: sets Styles tab + export sub-view + resets. Used by the in-Styles button AND the Tools > Export nav leaf.
        STYLES_EXPORT_SELECT           = "HDGR_STYLES_EXPORT_SELECT",          -- payload: { key } -- select a source (vsl:/style:/set:/collection) to encode.
        STYLES_EXPORT_SET_FORMAT       = "HDGR_STYLES_EXPORT_SET_FORMAT",      -- payload: { format = "hdg"|"dd2" }
        STYLES_EXPORT_SET_SEARCH       = "HDGR_STYLES_EXPORT_SET_SEARCH",      -- payload: { text }
        COLLECTION_STYLE_ITEM_ADDED  = "HDGR_COLLECTION_STYLE_ITEM_ADDED",  -- payload: { collectionID, itemID }
        COLLECTION_STYLE_ITEM_REMOVED = "HDGR_COLLECTION_STYLE_ITEM_REMOVED",-- payload: { collectionID, itemID }

        -- ===== Shopping list =====
        -- List IDs are monotonic "L1"/"L2"/... from shoppingListSeq. listID optional on item-scoped actions.
        SHOPPING_LIST_CREATE       = "HDGR_SHOPPING_LIST_CREATE",       -- payload: { name }
        SHOPPING_LIST_DELETE       = "HDGR_SHOPPING_LIST_DELETE",       -- payload: { id }
        SHOPPING_LIST_RENAME       = "HDGR_SHOPPING_LIST_RENAME",       -- payload: { id, name }
        SHOPPING_LIST_ACTIVATE     = "HDGR_SHOPPING_LIST_ACTIVATE",     -- payload: { id }
        SHOPPING_LIST_CLEAR        = "HDGR_SHOPPING_LIST_CLEAR",        -- payload: { id }
        SHOPPING_LIST_IMPORT       = "HDGR_SHOPPING_LIST_IMPORT",       -- payload: { encoded, name? }  (name: the public API's list name, kept whole)
        SHOPPING_ITEM_ADD          = "HDGR_SHOPPING_ITEM_ADD",          -- payload: { listID?, itemID, npcID?, qty? }
        SHOPPING_ITEMS_ADD         = "HDGR_SHOPPING_ITEMS_ADD",         -- payload: { itemIDs }, one of each, no vendor
        SHOPPING_TOGGLE_EXPANDED   = "HDGR_SHOPPING_TOGGLE_EXPANDED",   -- payload: { bucket = "zones"|"vendors"|"wishList", key? }
        SHOPPING_ITEM_REMOVE       = "HDGR_SHOPPING_ITEM_REMOVE",       -- payload: { listID?, itemID, npcID? }
        SHOPPING_ITEM_SET_QTY      = "HDGR_SHOPPING_ITEM_SET_QTY",      -- payload: { listID?, itemID, npcID?, qty }  (absolute; EditBox direct entry)
        SHOPPING_ITEM_ADJUST_QTY   = "HDGR_SHOPPING_ITEM_ADJUST_QTY",   -- payload: { listID?, itemID, npcID?, delta }  (relative; +/- buttons, removes at <=0)
        SHOPPING_ITEM_PURCHASED    = "HDGR_SHOPPING_ITEM_PURCHASED",    -- payload: { itemID, qty }  (a merchant buy landed; ACTIVE list, any vendor row)
        DECOR_DESTROY_PROGRESS     = "HDGR_DECOR_DESTROY_PROGRESS",     -- payload: { total, done, name, waiting }  (empty = no run)
        DECOR_PIN_STORED_SORT      = "HDGR_DECOR_PIN_STORED_SORT",      -- payload: { counts = { [variantKey] = stored count } }
        SHOPPING_RESOLVE_VENDORS   = "HDGR_SHOPPING_RESOLVE_VENDORS",   -- payload: { listID, resolutions = {[itemID]=npcID} }
        SHOPPING_SET_LIST_HEIGHT   = "HDGR_SHOPPING_SET_LIST_HEIGHT",   -- payload: { height }
        SHOPPING_SET_NEIGHBORHOOD  = "HDGR_SHOPPING_SET_NEIGHBORHOOD",  -- payload: { value = "alliance"|"horde" }
        SHOPPING_WIDGET_TOGGLE     = "HDGR_SHOPPING_WIDGET_TOGGLE",

        -- ===== Vendor buying (spec docs/HDGR_VENDOR_BUYING_SPEC.md) =====
        -- MerchantObserver dispatches the snapshot; BuyQueue dispatches progress.
        MERCHANT_SET_STATE         = "HDGR_MERCHANT_SET_STATE",         -- payload: { open, byItemID?, wallet? } (observer snapshot)
        MERCHANT_BUY_PROGRESS      = "HDGR_MERCHANT_BUY_PROGRESS",      -- payload: { total?, done? }  (empty = clear)
        MERCHANT_WALLET_SET        = "HDGR_MERCHANT_WALLET_SET",        -- payload: { wallet = { [walletKey] = balance } }
        MERCHANT_SIDEBAR_DISMISS   = "HDGR_MERCHANT_SIDEBAR_DISMISS",   -- payload: {}  (title-bar X: hidden until the next vendor opens)

        -- ===== Zone Scanner =====
        -- ZONE_CHANGED dispatched by ZoneObserver after debouncing ZONE_CHANGED_NEW_AREA.
        ZONE_CHANGED               = "HDGR_ZONE_CHANGED",               -- payload: { mapID }
        ZONE_POPUP_TOGGLE          = "HDGR_ZONE_POPUP_TOGGLE",
        ZONE_TOGGLE_VENDOR         = "HDGR_ZONE_TOGGLE_VENDOR",         -- payload: { npcID }
        ZONE_SET_SEARCH            = "HDGR_ZONE_SET_SEARCH",            -- payload: { text }
        ZONE_TOGGLE_COLLECTED      = "HDGR_ZONE_TOGGLE_COLLECTED",

        -- ===== Lumber Tracker =====
        -- BLIP_GC: periodic sweep that drops blips older than the respawn window.
        LUMBER_HARVESTED            = "HDGR_LUMBER_HARVESTED",            -- payload: { lumberID, qty, x, y, mapID, timestamp }
        LUMBER_SESSION_START        = "HDGR_LUMBER_SESSION_START",        -- payload: { lumberID, timestamp, startCount }
        LUMBER_SESSION_END          = "HDGR_LUMBER_SESSION_END",
        LUMBER_BLIP_GC              = "HDGR_LUMBER_BLIP_GC",              -- payload: { now }
        LUMBER_WINDOW_TOGGLE        = "HDGR_LUMBER_WINDOW_TOGGLE",        -- payload: { visible }
        LUMBER_WINDOW_POSITION_SET  = "HDGR_LUMBER_WINDOW_POSITION_SET",  -- payload: { x, y }
        LUMBER_RADAR_COLLAPSE_TOGGLE = "HDGR_LUMBER_RADAR_COLLAPSE_TOGGLE",
        LUMBER_AUTOSHOW_TOGGLE      = "HDGR_LUMBER_AUTOSHOW_TOGGLE",      -- toggle account.lumber.config.autoShowOnHarvest
        LUMBER_LIST_COLLAPSE_TOGGLE = "HDGR_LUMBER_LIST_COLLAPSE_TOGGLE",
        LUMBER_GOAL_TOGGLE          = "HDGR_LUMBER_GOAL_TOGGLE",            -- denominator: decor-need vs queue-need
        LUMBER_TICK                 = "HDGR_LUMBER_TICK",                 -- 1s heartbeat while farming; bumps session.lumber.tick
        REP_PROGRESS_TICK           = "HDGR_REP_PROGRESS_TICK",           -- UPDATE_FACTION/renown; bumps session.resolvers.rep.tick

        -- ===== Catalog lifecycle =====
        CATALOG_LOAD_REQUESTED    = "HDGR_CATALOG_LOAD_REQUESTED",
        CATALOG_LOAD_COMPLETED    = "HDGR_CATALOG_LOAD_COMPLETED",    -- payload: { rowCount }
        CATALOG_LOAD_FAILED       = "HDGR_CATALOG_LOAD_FAILED",       -- payload: { reason }
        CATALOG_REFRESH_QUEUED    = "HDGR_CATALOG_REFRESH_QUEUED",
        CATALOG_FORCE_RELOAD      = "HDGR_CATALOG_FORCE_RELOAD",      -- /hdgr refresh; observer rebuilds every row past coalesce
        -- Blizzard category/subcategory nav tree; shared by Style Curator + Projects decor picker.
        CATALOG_CATEGORY_TREE_UPDATED = "HDGR_CATALOG_CATEGORY_TREE_UPDATED", -- payload: { byID, subcatByID, rootIDs }
        CATALOG_VINTAGE_UPDATE    = "HDGR_CATALOG_VINTAGE_UPDATE",    -- payload: { ids = {itemID,...}, build, label, isSeed } -- observer snapshot diff; drives "New in <patch>" chip

        UI_SET_VIEW               = "HDGR_UI_SET_VIEW",  -- payload: { view }

        -- ===== Projects: house topology =====
        -- house -> version -> room model. EDITOR writers carry versionID; CAPTURE writers carry houseID.
        PROJECTS_UPSERT_HOUSE      = "HDGR_PROJECTS_UPSERT_HOUSE",      -- payload: { houseID, fields }
        -- Multi-floor rooms (stairs/tall=2, garden=3) are ONE record; FloorMap derives the
        -- vertical span + projects it up. "Expand stairwell" sets a per-placement `floors` override (LAYOUT_MOVE).
        PROJECTS_SET_ACTIVE_VERSION = "HDGR_PROJECTS_SET_ACTIVE_VERSION", -- payload: { houseID, versionID }
        PROJECTS_CREATE_VERSION    = "HDGR_PROJECTS_CREATE_VERSION",    -- payload: { houseID, versionID, name?, basedOn?, createdAt? }
        PROJECTS_DELETE_VERSION    = "HDGR_PROJECTS_DELETE_VERSION",    -- payload: { houseID, versionID, ts? }
        PROJECTS_CAPTURE_COMMIT    = "HDGR_PROJECTS_CAPTURE_COMMIT",    -- payload: { houseID, rooms, deleteRoomIDs, lastCapturedAt }
        PROJECTS_HOUSE_TICK        = "HDGR_PROJECTS_HOUSE_TICK",        -- payload: { budget?, numFloors?, editorActive? }
        PROJECTS_ROOM_CATALOG_UPDATED = "HDGR_PROJECTS_ROOM_CATALOG_UPDATED", -- payload: { byShapeID, entries }
        PROJECTS_CLEAR_HOUSE       = "HDGR_PROJECTS_CLEAR_HOUSE",       -- payload: { houseID, maxFloor? } (v8 recapture prep: prune capture-owned placements above maxFloor + reset echo; tags survive)
        PROJECTS_SET_VERSION_FLOORS = "HDGR_PROJECTS_SET_VERSION_FLOORS", -- payload: { versionID, numFloors }
        PROJECTS_RENAME_VERSION    = "HDGR_PROJECTS_RENAME_VERSION",    -- payload: { versionID, name }
        PROJECTS_IMPORT_LAYOUT     = "HDGR_PROJECTS_IMPORT_LAYOUT",     -- payload: { houseID, version, houseName? } (controller-built record; reducer mints id + activates; houseName stamps an uncaptured house)
        PROJECTS_FOCUS_HOUSE       = "HDGR_PROJECTS_FOCUS_HOUSE",       -- payload: { houseID } (which house the Architect/Projects views focus)
        PROJECTS_PICKER_SET_SOURCE = "HDGR_PROJECTS_PICKER_SET_SOURCE", -- payload: { source } ("all" | "style:<id>" | "shop:<id>")
        PROJECTS_FURN_TOGGLE_COLLAPSE = "HDGR_PROJECTS_FURN_TOGGLE_COLLAPSE", -- payload: { setID } (fold/unfold a set group in the room detail)

        -- ===== Blueprints tab (12.1; C_HousingBlueprint) =====
        BLUEPRINT_AVAILABLE_SET       = "HDGR_BLUEPRINT_AVAILABLE_SET",       -- payload: { available }
        BLUEPRINT_COLLECTION_RECEIVED = "HDGR_BLUEPRINT_COLLECTION_RECEIVED", -- payload: { groups, slots }
        BLUEPRINT_CONTENTS_REQUESTED  = "HDGR_BLUEPRINT_CONTENTS_REQUESTED",  -- payload: { shareCode, requestedAt }
        BLUEPRINT_CONTENTS_RECEIVED   = "HDGR_BLUEPRINT_CONTENTS_RECEIVED",   -- payload: { shareCode, raw = HousingBlueprintContentInfo }
        BLUEPRINT_CONTENTS_FAILED     = "HDGR_BLUEPRINT_CONTENTS_FAILED",     -- payload: { shareCode, reasonCode = Enum.HousingResult }
        BLUEPRINT_PENDING_TICK        = "HDGR_BLUEPRINT_PENDING_TICK",        -- payload: { now } (observer 1s ticker while pending)
        BLUEPRINT_PASTE_ADD           = "HDGR_BLUEPRINT_PASTE_ADD",           -- payload: { shareCode, blueprintType? } (persisted pasted-library add)
        BLUEPRINT_SELECT              = "HDGR_BLUEPRINT_SELECT",              -- payload: { shareCode }
        BLUEPRINT_SET_TARGET_HOUSE    = "HDGR_BLUEPRINT_SET_TARGET_HOUSE",    -- payload: { houseGUID } (session-scoped "Opaque-N")
        BLUEPRINT_SET_LABEL           = "HDGR_BLUEPRINT_SET_LABEL",           -- payload: { shareCode, label } (persisted)
        BLUEPRINT_FORGET              = "HDGR_BLUEPRINT_FORGET",              -- payload: { shareCode } (HDG-state-only; never touches Blizzard's catalog)
        BLUEPRINT_TOGGLE_SECTION      = "HDGR_BLUEPRINT_TOGGLE_SECTION",      -- payload: { section = "pasted"|"catalog" }; flips account.ui.blueprints.collapsedSections[section]
        BLUEPRINT_LIBRARY_SET_SORT    = "HDGR_BLUEPRINT_LIBRARY_SET_SORT",    -- payload: { col }; same col flips dir, new col resets (text cols asc, date cols desc)
        BLUEPRINT_SET_HIDE_BACKUPS    = "HDGR_BLUEPRINT_SET_HIDE_BACKUPS",    -- payload: { hide } -> account.ui.blueprints.hideBackups (persisted Library preference)
        BLUEPRINT_SET_NOTE            = "HDGR_BLUEPRINT_SET_NOTE",            -- payload: { shareCode, text } (persisted; WireNoteBox shape)
        BLUEPRINT_CLEAR_NOTE          = "HDGR_BLUEPRINT_CLEAR_NOTE",          -- payload: { shareCode }
        BLUEPRINT_EXPORT_SUCCESS      = "HDGR_BLUEPRINT_EXPORT_SUCCESS",      -- payload: { shareCode }
        BLUEPRINT_MANIFESTS_STALE     = "HDGR_BLUEPRINT_MANIFESTS_STALE",     -- payload: none; decor storage changed -> every received manifest's counts are suspect

        -- ===== Projects: shipping crates =====
        -- Whole-house manifest snapshot. Controller builds the record; reducer just writes it.

        -- ===== Furnishings (v7 model: docs/crate-redesign/10-FINAL-MODEL.md) =====
        -- Sets are free-standing quantified plans; rooms are persistent identities;
        -- layouts hold placements. IDs counter-minted reducer-side (set:N / room:N / slot:N).
        FURN_SET_CREATE            = "HDGR_FURN_SET_CREATE",            -- payload: { name, items?, isLocal?, ownerRoom? }
        FURN_SET_RENAME            = "HDGR_FURN_SET_RENAME",            -- payload: { setID, name }
        FURN_SET_DELETE            = "HDGR_FURN_SET_DELETE",            -- payload: { setID } (cascades out of every room's equip list)
        FURN_SET_ITEM_ADD          = "HDGR_FURN_SET_ITEM_ADD",          -- payload: { setID, itemID, count? } (count sets; absent increments)
        FURN_SET_ITEM_REMOVE       = "HDGR_FURN_SET_ITEM_REMOVE",       -- payload: { setID, itemID, all? } (decrement; 0 or all removes)
        FURN_SET_PROMOTE           = "HDGR_FURN_SET_PROMOTE",           -- payload: { setID, name } (local -> library)
        FURN_ROOM_CREATE           = "HDGR_FURN_ROOM_CREATE",           -- payload: { shape, name?, layoutID?, slotKey? } (slotKey: create-in-place from an unassigned slot)
        FURN_ROOM_RENAME           = "HDGR_FURN_ROOM_RENAME",           -- payload: { roomID, name }
        FURN_ROOM_DELETE           = "HDGR_FURN_ROOM_DELETE",           -- payload: { roomID } (cascades placements across ALL layouts; local sets demote to library)
        FURN_ROOM_EQUIP            = "HDGR_FURN_ROOM_EQUIP",            -- payload: { roomID, setID }
        FURN_ROOM_UNEQUIP          = "HDGR_FURN_ROOM_UNEQUIP",          -- payload: { roomID, setID }
        FURN_ROOM_DUPLICATE        = "HDGR_FURN_ROOM_DUPLICATE",        -- payload: { roomID, layoutID?, swap?, ts? } (variant: library sets shared, local pieces cloned; swap takes the source's placement in layoutID)
        LAYOUT_PLACE               = "HDGR_LAYOUT_PLACE",               -- payload: { layoutID, floor, x, y, rotation?, floors?, roomID? | shape? } (roomID places a room; shape places an unassigned slot; floors = planned multi-storey span)
        LAYOUT_MOVE                = "HDGR_LAYOUT_MOVE",                -- payload: { layoutID, key, floor?, x?, y?, rotation? }
        LAYOUT_REMOVE_PLACEMENT    = "HDGR_LAYOUT_REMOVE_PLACEMENT",    -- payload: { layoutID, key }
        LAYOUT_ASSIGN              = "HDGR_LAYOUT_ASSIGN",              -- payload: { layoutID, slotKey, roomID } (tag a slot with a room; multi-assign OK)
        LAYOUT_UNASSIGN            = "HDGR_LAYOUT_UNASSIGN",            -- payload: { layoutID, key } (clear the tag; spot reverts to a bare shape)
        LAYOUT_SWAP_ROOM           = "HDGR_LAYOUT_SWAP_ROOM",           -- payload: { layoutID, fromRoomID, toRoomID } (the placement changes hands; once-per-layout enforced)
    },

    -- ===== UI sizing constants =====
    -- Per CLAUDE.md rule #9: hardcoded sizes / spacing go here, not inlined.
    STYLE = {
        SCROLLBAR_RESERVE = 6,  -- px a ScrollBox keeps on its right for the MinimalScrollBar (HDG.UI.SCROLLBOX_SCROLLBAR_RESERVE)
        CARD_GRID = {
            CELL_SIZE     = 80,
            CELLS_PER_ROW = 6,
            CELL_SPACING  = 1,
            ROW_SPACING   = 1,
            ICON_INSET    = 8,     -- icon = cell - 2 x inset
        },
        CARD_GRID_DETAIL  = { CELLS_PER_ROW = 8, CELL_SIZE = 80 },
        CARD_GRID_PREVIEW = { CELLS_PER_ROW = 8, CELL_SIZE = 80 },
        CARD_GRID_BASKET  = { CELLS_PER_ROW = 2, CELL_SIZE = 60 },
        TREE_LIST = {
            INDENT      = 18,    -- px offset per nesting level
            ROW_HEIGHT  = 22,
            ROW_SPACING = 1,
        },
    },

    -- ===== House-editor companion: Blizzard's catalog layout (Vamoose, 2026-11-07) =====
    -- Lab: docs/mockups/hdgr-companion-redesign.html. Blizzard numbers from
    -- Blizzard_HouseEditorStorageFrame.xml / Blizzard_HousingCatalogEntry.xml (12.1.5).
    COMPANION = {
        TILE_SIZES   = { "S", "M", "L", "XL" },                -- stepper order
        TILE_PX      = { S = 60, M = 78, L = 97, XL = 124 },   -- L = Blizzard's catalog tile
        TILE_NAMES   = { S = "Small", M = "Medium", L = "Large", XL = "Extra large" },
        -- Count + cost badge font per tile size, and the glyph size the badge line and
        -- dye mark are built on (grow with the tile).
        BADGE_FONT   = { S = "NumberFontNormalSmall", M = "NumberFontNormal",
                         L = "GameFontHighlightLarge", XL = "GameFontHighlightHuge" },
        BADGE_GLYPH  = { S = 11, M = 13, L = 16, XL = 19 },
        -- The cost's budget icon stands as tall as its number's digits (Vamoose 11-08: at
        -- BADGE_GLYPH it read too big). Digits are ~0.65 of the font size (Friz 20 at XL
        -- measured 13px) and the icon art fills ~0.92 of its box.
        COST_GLYPH   = { S = 9, M = 11, L = 12, XL = 14 },
        TAG_TEXT_MIN = 97,    -- the "Inside only" tag shows its words from L up: at M (78) "Inside only" ran past the tile
        -- Dye mark (bottom-left, Blizzard's art and spot): the palette and each drop are
        -- BADGE_GLYPH square; drops overlap by this share of their size (Blizzard: 16px, 6px).
        DYE_DROP_OVERLAP = 0.375,
        -- The tag's ink on its semantic.warning fill: #1a0f00 reads at 5.0:1 or better on
        -- every scheme's warning colour (lowest: #b57614), where light text read at ~1.5:1.
        TAG_INK      = { r = 0.102, g = 0.059, b = 0, a = 1 },
        COLUMNS_MIN  = 2,
        COLUMNS_MAX  = 6,
        TILE_GAP     = 5,     -- between tiles, both axes
        ICON_INSET   = 5,     -- Blizzard's catalog tile insets its icon 5px
        RAIL_WIDTH   = 75,    -- Blizzard's category rail
        MIN_WIDTH    = 415,   -- Blizzard's storage frame minimum (whole window)
        GRID_SLACK   = 3,     -- UI-scale rounding guard so the last column never wraps
        FLYOUT_WIDTH = 250,
        -- The heading's "N decor" count: fixed, so the picker and its arrow keep their
        -- place as the count changes. 64 did not fit four digits: "2653 decor" measured
        -- 71px in game (the whole catalog, PTR 2026-12-19); the picker's fill gives way.
        TOTAL_WIDTH  = 76,
        LOW_BUDGET   = 10,    -- the where-you-are chip turns orange below this many left
        -- One sprite sheet for the rail icons + the two stepper glyphs: 512x512,
        -- 4 x 4 cells (the last row spare), white on transparent, tinted in code.
        -- Cell = 0-based, row-major. Source:
        -- docs/mockups/hdg_companion_refs/hdgr_companion_rail_sprite.svg.
        SPRITE       = "Interface\\AddOns\\HousingDecorGuide\\textures\\HDGR_CompanionRail",
        SPRITE_COLS  = 4,
        SPRITE_ROWS  = 4,
        SPRITE_CELL  = { styles = 0, rooms = 1, snapshots = 2, themes = 3,
                         collections = 4, recent = 5, tileSize = 6, columns = 7,
                         catalog = 8 },
        -- Blizzard's Featured category is its shop (bundles for real money), not decor
        -- you can own, so Catalog leaves it out. Same value as Blizzard's
        -- Constants.HousingCatalogConsts.HOUSING_CATALOG_FEATURED_CATEGORY_ID.
        FEATURED_CATEGORY_ID = 17,
        RAIL_BUTTON  = 64,    -- Blizzard's rail button width
        RAIL_BUTTON_H = 58,
        RAIL_ICON    = 28,
    },
}


-- ===== Source-kind master table =====
-- Canonical source-of-truth for source/gate kinds. Priority-ordered (most-binding first).
-- All lookups (chip color, labels, chipLabels, filter values, donor codes) derive from this.
-- Adding a new kind: one row here. Every consumer picks it up automatically.
-- Schema: key (uppercase), donorCode (HDG compat), filterValue, label, chipLabel, useInFilter.

-- Class color hex ("AARRGGBB"), mirroring GetClassColorObj():GenerateHexColor() -- pure data.
HDG.Constants.CLASS_COLORS = {
    DEATHKNIGHT = "ffc41e3a", DEMONHUNTER = "ffa330c9", DRUID   = "ffff7c0a",
    EVOKER      = "ff33937f", HUNTER      = "ffaad372", MAGE    = "ff3fc7eb",
    MONK        = "ff00ff98", PALADIN     = "fff48cba", PRIEST  = "ffffffff",
    ROGUE       = "fffff468", SHAMAN      = "ff0070dd", WARLOCK = "ff8788ee",
    WARRIOR     = "ffc69b6d",
}

HDG.Constants.SOURCE_KINDS = {
    { key="REP",      donorCode=13, filterValue="reputation",  label="Reputation",   chipLabel="REP",  useInFilter=true },
    { key="CRAFT",    donorCode=6,  filterValue="crafted",     label="Crafted",      chipLabel="CRAFTED", useInFilter=true },
    { key="QUEST",    donorCode=2,  filterValue="quest",       label="Quest",        chipLabel="QUEST", useInFilter=true },
    { key="ACH",      donorCode=1,  filterValue="achievement", label="Achievement",  chipLabel="ACH",  useInFilter=true },
    -- HOLIDAY and BUILDING (donors 16, 17) say when a vendor sells the piece, or which garrison
    -- building that vendor needs. A HOLIDAY tag's chip is the holiday's own name (tag.chip).
    { key="HOLIDAY",  donorCode=16, filterValue="holiday",     label="Holiday",      chipLabel="HOLIDAY", useInFilter=true },
    { key="BUILDING", donorCode=17, filterValue="building",    label="Garrison Building", chipLabel="BUILDING", useInFilter=true },
    -- PROMO ranks above VENDOR: for promo-reward items also buyable, the promo IS the acquisition.
    { key="PROMO",    donorCode=10, filterValue="promotional", label="Promotional",  chipLabel="PROMO", useInFilter=true },
    -- TALE (donor 15): catalog "Game Mode: Talebound" line (12.1.7), the decor of the
    -- Talebound mode. The catalog names the mode and nothing else, so the mode IS the source.
    { key="TALE",     donorCode=15, filterValue="talebound",   label="Talebound",    chipLabel="TALE", useInFilter=true },
    { key="VENDOR",   donorCode=5,  filterValue="vendor",      label="Vendor",       chipLabel="VENDOR", useInFilter=false },
    { key="SHOP",     donorCode=12, filterValue="shop",        label="In-Game Shop", chipLabel="SHOP", useInFilter=true },
    -- EVENT (donor 14): catalog "Event:" prefix; distinct from PROMO (out-of-game promos).
    { key="EVENT",    donorCode=14, filterValue="event",       label="Event",        chipLabel="EVENT", useInFilter=true },
    { key="TREASURE", donorCode=9,  filterValue="treasure",    label="Treasure",     chipLabel="TREASURE", useInFilter=true },
    { key="DROP",     donorCode=4,  filterValue="drop",        label="Drop",         chipLabel="DROP", useInFilter=true },
    -- Honest fallback when NO source signal exists. donorCode 0 = the existing
    -- [0] UNKNOWN color. Lowest priority so any real signal wins; filterable so
    -- the data gaps surface (never silently default to DROP).
    { key="UNKN",     donorCode=0,  filterValue="unknown",     label="Unknown",      chipLabel="UNKNOWN", useInFilter=true },
}

-- Derived indexes -- built once, O(1) lookup thereafter.
HDG.Constants.SOURCE_KIND_BY_KEY    = {}  -- "CRAFT" → entry
HDG.Constants.SOURCE_KIND_BY_DONOR  = {}  -- 6       → entry
HDG.Constants.SOURCE_KIND_BY_FILTER = {}  -- "crafted" → entry
HDG.Constants.SOURCE_KIND_PRIORITY  = {}  -- {"REP","CRAFT","QUEST",...} priority-order keys
for i, k in ipairs(HDG.Constants.SOURCE_KINDS) do
    HDG.Constants.SOURCE_KIND_BY_KEY[k.key]            = k
    HDG.Constants.SOURCE_KIND_BY_DONOR[k.donorCode]    = k
    HDG.Constants.SOURCE_KIND_BY_FILTER[k.filterValue] = k
    HDG.Constants.SOURCE_KIND_PRIORITY[i]              = k.key
end

-- Catalog sourceText token -> SOURCE_KINDS key. Used by _ParseSourceText.
-- `Profession` ABSENT: CRAFT comes only from the recipe DB, not catalog strings.
-- `Faction`/`Renown` not here -- they feed row.factionGate -> REP.
HDG.Constants.CATALOG_SOURCE_TOKENS = {
    ["Vendor"]       = "VENDOR",
    ["Vendors"]      = "VENDOR",   -- plural variant (catalog emits both)
    ["Quest"]        = "QUEST",
    ["Achievement"]  = "ACH",
    ["Drop"]         = "DROP",
    ["Treasure"]     = "TREASURE",
    ["Event"]        = "EVENT",
    ["Game Mode"]    = "TALE",      -- "Game Mode: Talebound" only; another mode has no kind yet
    ["Vendor/Zone"]  = "VENDOR",    -- "Vendor/Zone: Name, Zone" (12.1.7)
    ["Creature"]     = "DROP",      -- "Creature: Name" (12.1.7)
    ["Shop"]         = "SHOP",      -- bare line, no colon
    ["In-Game Shop"] = "SHOP",      -- bare line, no colon
    ["Promotion"]    = "PROMO",     -- bare line, no colon
}

-- The catalog's two ways of saying a piece is sold for one holiday: lines with no label, as
-- English has them (Modules/HDGR_CatalogText.lua turns the other languages' into these).
HDG.Constants.CATALOG_HOLIDAY_LINES = {
    "^Available to purchase just before (.+)$",
    "^Can only be acquired during (.+)$",
}

-- Acquisition source-filter options. Derived from SOURCE_KINDS where useInFilter.
-- Tail: cost-based pseudo-filters (endeavor/gold) not backed by a kind.
HDG.Constants.ACQ_SOURCES = { { value = "all", label = "All Sources" } }
for _, k in ipairs(HDG.Constants.SOURCE_KINDS) do
    if k.useInFilter then
        HDG.Constants.ACQ_SOURCES[#HDG.Constants.ACQ_SOURCES + 1] =
            { value = k.filterValue, label = k.label }
    end
end
HDG.Constants.ACQ_SOURCES[#HDG.Constants.ACQ_SOURCES + 1] = { value = "endeavor", label = "Endeavor"  }
-- WHAT A NEW PLAYER CAN ACTUALLY BUY (asked for by ReganB, 2026-08-14).
--
-- THESE REPLACE "Gold Only", which is gone rather than kept alongside. It
-- answered a question about COST -- has a price, all of it gold -- and said
-- nothing about whether you can REACH the thing, so it listed promotional and
-- in-game-shop decor that happens to be priced in gold, and stock behind a
-- questline. Nobody wanted the answer to the question it was actually
-- answering, and two filters differing by an invisible axis is worse than one.
--
-- Both of these are about REACH. They sit in the sources dropdown because
-- that is where a player looks for "how do I get this", even though neither is
-- strictly a source -- the precedent Gold Only set is the one thing worth
-- keeping from it.
HDG.Constants.ACQ_SOURCES[#HDG.Constants.ACQ_SOURCES + 1] =
    { value = "neighborhood", label = "Neighborhood" }
HDG.Constants.ACQ_SOURCES[#HDG.Constants.ACQ_SOURCES + 1] =
    { value = "ungated",      label = "Gold, no unlocks" }

-- THE TWO HOUSING NEIGHBORHOODS, by mapID.
--
-- BY ID, NEVER BY NAME. VendorAugment carries both, and the zone STRING is
-- localised -- matching "Razorwind Shores" returns nothing at all on a French
-- client, silently, which is the worst way for a filter to fail. The ID is the
-- same everywhere.
--
-- Vendors standing here are ungated by construction: you are in your own
-- neighborhood, so there is no questline between you and the merchant. That is
-- what makes the `neighborhood` filter exact rather than a good guess.
-- Keyed by the toggle's own value so the shopping preference maps to a uiMapID
-- without a second lookup table drifting from this one.
HDG.Constants.NEIGHBORHOOD_MAP_BY_FACTION = {
    alliance = 2352,   -- Founder's Point
    horde    = 2351,   -- Razorwind Shores
}

-- Both directions derived from the one table above -- a hand-maintained second
-- copy is how the pair goes out of sync the day a third neighborhood ships.
HDG.Constants.NEIGHBORHOOD_MAP_IDS       = {}
HDG.Constants.NEIGHBORHOOD_FACTION_BY_MAP = {}
for faction, mapID in pairs(HDG.Constants.NEIGHBORHOOD_MAP_BY_FACTION) do
    HDG.Constants.NEIGHBORHOOD_MAP_IDS[mapID]        = true
    HDG.Constants.NEIGHBORHOOD_FACTION_BY_MAP[mapID] = faction
end

-- Gold has no Blizzard currency ID; CURRENCY_GOLD sentinel lets cost-entry tables iterate uniformly.
HDG.Constants.COIN_ATLAS    = "|A:auctionhouse-icon-coin-gold:14:14|a"
-- Silver and copper coins for sub-gold prices (a recipe trainer's 40 silver fee).
-- Blizzard's own money display uses these atlas names (Blizzard_MoneyFrame
-- Shared/MoneyFrame.lua, the AuctionHouseSilver / AuctionHouseCopper display types).
HDG.Constants.COIN_SILVER_ATLAS = "|A:coin-silver:14:14|a"
HDG.Constants.COIN_COPPER_ATLAS = "|A:coin-copper:14:14|a"
HDG.Constants.CURRENCY_GOLD = -1   -- sentinel; real currency IDs are positive
HDG.Constants.GOLD_NAME     = "Gold"  -- the sentinel has no C_CurrencyInfo record to take a name from

-- PvP decor: what the "Hide PvP decor" setting leaves out of the lists. The catalog
-- marks nothing as PvP, but every PvP decor is priced in Honor or Marks of Honor
-- (Riica, Joruh, Velerd, the Alterac Valley quartermaster), and nothing else is
-- (owner, 2026-10-30). Format.CostKey keys, so the set reads like a currency filter.
HDG.Constants.PVP_COST_KEYS = {
    ["currency:1792"] = true,   -- Honor
    ["item:137642"]   = true,   -- Mark of Honor
}

-- 134400 = INV_Misc_QuestionMark.blp -- canonical "?" placeholder for missing icons.
HDG.Constants.PLACEHOLDER_ICON = 134400

-- Decor Blizzard ships no thumbnail for (HouseDecor ThumbnailFileDataID 0: 30 items
-- at 12.1.5) has no icon in its catalog entry, only its model. Blizzard's catalog
-- tile draws that model instead, and so do ours (CardGrid:PaintIcon), with the same
-- tile camera: HousingCatalogEntryMixin's model scene and actor tag.
HDG.Constants.DECOR_TILE_MODEL_SCENE_ID = 691
HDG.Constants.DECOR_TILE_ACTOR_TAG      = "decor"
-- A tile's picture greyed out: decor you don't own, or have no copy of free to place.
HDG.Constants.TILE_DIM_ALPHA = 0.45

-- Vendor buy queue pacing (spec HDGR_VENDOR_BUYING_SPEC.md s2.1/s2.2/s6).
-- Two constraints: the server rejects >~13-15 rapid buys in a burst, AND items
-- bought faster than storage absorbs them pile up in real bags instead of going
-- straight to decor storage. Live test 2026-07-05: 3-per-tick (a 3-call burst
-- inside one tick) left 7 of 10 in bags -- the burst IS the rapid path. So buy
-- exactly ONE per tick (genuine one-at-a-time = the straight-to-storage path).
-- Functional throttle, NOT a UI transition (outside the no-C_Timer-in-UI rule).
-- Community Coupons: the Midnight neighbourhood-endeavor currency. Named here
-- because it was a bare 3363 in the acquisition selectors; the merchant surfaces
-- also paint it in its own colour (MERCHANT_COST_COLOR_TOKENS).
HDG.Constants.COUPON_CURRENCY_ID     = 3363
-- Blizzard's MAX_ITEM_COST (MerchantFrame.lua): a vendor slot has at most this
-- many extended-cost components, and they can be sparse -- Blizzard walks all of
-- them and skips the empty ones, so the scan does too.
HDG.Constants.MERCHANT_MAX_COST_COMPONENTS = 3
-- A run that would spend MORE than this share of any wallet (gold included) is
-- named in the Buy All confirm and the quantity picker (owner-approved design,
-- 2026-11-02).
HDG.Constants.MERCHANT_SPEND_WARN_FRACTION = 0.5
-- Theme colour token per kind of payment, so gold, Community Coupons, other
-- currencies and items paid as currency read apart at a glance.
HDG.Constants.MERCHANT_COST_COLOR_TOKENS = {
    gold     = "text.numeric",
    coupon   = "semantic.success",
    currency = "semantic.accent",
    item     = "text.heading",
}
-- The vendor sidebar sits against Blizzard's MerchantFrame's right edge (444 tall
-- in MerchantFrame.xml; the sidebar matches that height) with this gap between.
HDG.Constants.VENDOR_SIDEBAR_GAP     = 2
HDG.Constants.MERCHANT_BUY_TICK_QTY  = 1     -- fixed-timer fallback: BuyMerchantItem calls per tick
-- 0 = EVENT-DRIVEN pacing (buy one, wait for the HOUSING_STORAGE_ENTRY_UPDATED
-- "landed in storage" signal, buy the next -- as fast as the server confirms,
-- one buy in flight so it never outruns the burst cap or strands items in bags).
-- >0 = legacy fixed-interval ticker at that many seconds.
HDG.Constants.MERCHANT_BUY_TICK_SECS    = 0     -- seconds between ticks (0 = event-driven)
-- Stall WATCHDOG, not a pacer. Pacing is purely landing-driven (one buy in flight);
-- this only exists so a genuinely DROPPED landed signal can't hang the picker forever.
-- On fire it STOPS the batch (never advances -- advancing while a buy is still in
-- flight is what stranded an item in bags). Generous so a merely slow-to-start signal
-- (first landings lag 2-3s + a ~500ms catalog settle) never trips it.
HDG.Constants.MERCHANT_BUY_TIMEOUT_SECS = 8
-- Quantity picker: three 0-9 wheels, so 999 is the most one run can ask for;
-- the Max and List chips stop there too.
HDG.Constants.QTYPICKER_MAX_QTY = 999
-- Landings before the picker shows the time left: the pace is measured from the
-- first landing, so it takes two more to have one worth showing.
HDG.Constants.QTYPICKER_ETA_AFTER = 3
-- How long a merchant buy may take to LAND before its claim on the shopping list
-- lapses. Past this, a count rise is not credited to it: a failed buy must not
-- claim a later, unrelated rise (decor picked back up from a house). Well past
-- the 2-3s first-landing lag the watchdog above allows for.
HDG.Constants.MERCHANT_PURCHASE_CREDIT_SECS = 15

-- Destroy queue (Modules/HDGR_DestroyQueue.lua). The server takes a burst of
-- destroys, then drops the rest without a word until it recovers, and only the
-- item's owned total tells (live 12.1, 2026-09-19: three runs of 101 at 3 in
-- flight each stopped landing at 26-28; the dropped ones never landed).
-- IN_FLIGHT_MAX: destroys waiting on the server at once -- what a drop can cost.
-- DROP_SECS: nothing landed for this long = the server dropped what is in flight.
--   A landing takes ~0.4 s; ten times that keeps a slow connection's late
--   landing from being written off and sent again.
-- RETRY_SECS: the wait before the next single try while the server is paused.
-- RETRY_LIMIT: tries in a row with nothing landing before the run gives up
--   (~1.5 minutes at DROP_SECS + RETRY_SECS each).
HDG.Constants.DESTROY_IN_FLIGHT_MAX = 3
HDG.Constants.DESTROY_DROP_SECS     = 4
HDG.Constants.DESTROY_RETRY_SECS    = 3
HDG.Constants.DESTROY_RETRY_LIMIT   = 12

-- The nine Housing Dye items, one per colour family. A blueprint's dye entries
-- name these item IDs, and they are the only non-decor items a shopping list
-- carries: the housing catalog has no row for them, so without this set the list
-- import dropped a build's dyes on the way in. Live 12.1.0.69814 (wago): the
-- DyeColor table maps all 77 colours onto exactly these nine ItemIDs, and
-- ItemSparse Bonding is 0 on every one -- tradeable, so they shop in the Auction
-- House lane (bought there, or crafted from herbs at the dye station).
HDG.Constants.HOUSING_DYE_ITEM_IDS = {
    [274464] = true,   -- Black
    [274468] = true,   -- Blue
    [274469] = true,   -- Brown
    [274470] = true,   -- Green
    [274471] = true,   -- Orange
    [274472] = true,   -- Purple
    [274473] = true,   -- Red
    [274474] = true,   -- White
    [274475] = true,   -- Yellow
}

-- Guild recipe harvest choreography (ProfessionScanner:StartGuildHarvest; timings
-- ported from VWB RecipeHarvest -- functional throttles, not UI transitions).
HDG.Constants.GUILD_HARVEST_HEADER_TIMEOUT = 5      -- s; QueryGuildRecipes -> GUILD_TRADESKILL_UPDATE wait
HDG.Constants.GUILD_HARVEST_PROF_TIMEOUT   = 10     -- s; per-profession ViewGuildRecipes wait (largest profs load slow)
HDG.Constants.GUILD_HARVEST_PAUSE          = 0.25   -- s; breather between profession loads

-- The Config tab's settings sections, in the order its section list shows them. A
-- window's settings cog opens one by key (zoneScanner, questTracker, vendors, lumber).
HDG.Constants.CONFIG_SECTIONS = {
    { key = "appearance",   title = "CFG_APPEARANCE_SECTION" },
    { key = "general",      title = "CFG_SEC_GENERAL" },
    { key = "questTracker", title = "CFG_SEC_LISTS" },
    { key = "zoneScanner",  title = "CFG_SEC_ZONE" },
    { key = "tooltips",     title = "CFG_SEC_TOOLTIPS" },
    { key = "vendors",      title = "CFG_SEC_VENDORS" },
    { key = "lumber",       title = "CFG_SEC_LUMBER" },
    { key = "advanced",     title = "CFG_SEC_ADVANCED" },
    { key = "about",        title = "CFG_ABOUT_SECTION" },
}

-- Outreach URLs (Config tab About section). The tutorial also sits on the House tab.
HDG.Constants.DISCORD_URL  = "https://discord.gg/RWZaxJaHFP"
HDG.Constants.COFFEE_URL   = "https://buymeacoffee.com/vamoose"
HDG.Constants.TUTORIAL_URL = "https://www.youtube.com/watch?v=M26QR2qVF78"
HDG.Constants.TUTORIAL_TEXTURE = "Interface\\AddOns\\HousingDecorGuide\\textures\\Vamoose_HDG_400_trans"   -- the addon's own icon
HDG.Constants.DISCORD_TEXTURE = "Interface\\AddOns\\HousingDecorGuide\\textures\\discord.tga"
-- Wowhead logo: shopping-list row icon + detail URL-box icon for wowhead-sourced lists.
HDG.Constants.WOWHEAD_TEXTURE = "Interface\\AddOns\\HousingDecorGuide\\textures\\wowhead_logo"

-- A reputation gate's code: 1-8 a standing (Hated..Exalted); above 8, a renown level or
-- friendship rank + 8.
HDG.Constants.REP_LEVEL_BASE = 8

-- REP_FACTIONS: every reputation faction referenced by a row.factionGate or a recipe source's rep gate.
-- .faction = player faction restriction ("A"/"H"/"N") -- lets _bakeGates skip wrong-side gates.
-- Static map avoids C_Reputation.GetFactionDataByIndex (skips collapsed/legacy factions, taint risk).
HDG.Constants.REP_FACTIONS = {
    -- Alliance-only
    [47]   = { name = "Ironforge",                  faction = "A" },
    [72]   = { name = "Stormwind",                  faction = "A" },
    [1134] = { name = "Gilneas",                    faction = "A" },
    [1174] = { name = "Wildhammer Clan",            faction = "A" },
    [1710] = { name = "Sha'tari Defense",           faction = "A" },  -- verified Faction.db2 2026-12-01
    [1731] = { name = "Council of Exarchs",         faction = "A" },
    [2160] = { name = "Proudmoore Admiralty",       faction = "A" },
    [2162] = { name = "Storm's Wake",               faction = "A" },
    [2767] = { name = "Bizmo's Brawlpub",           faction = "A", friendship = true },  -- the Brawler's Guild's ranks, Alliance's (Horde's is 2766); verified Faction.db2 2026-12-01

    -- Horde-only
    [922]  = { name = "Tranquillien",               faction = "H" },
    [1708] = { name = "Laughing Skull Orcs",        faction = "H" },
    [2103] = { name = "Zandalari Empire",           faction = "H" },
    [2156] = { name = "Talanji's Expedition",       faction = "H" },
    [2157] = { name = "The Honorbound",             faction = "H" },
    [2766] = { name = "Brawl'gar Arena",            faction = "H", friendship = true },  -- the Brawler's Guild's ranks, Horde's (Alliance's is 2767); verified Faction.db2 2026-12-01

    -- Neutral (both factions)
    [1269] = { name = "The Golden Lotus",           faction = "N" },  -- Faction.db2 says "Golden Lotus"; the catalog text, which this name matches, says "The Golden Lotus" (2026-12-16)
    [1271] = { name = "Order of the Cloud Serpent", faction = "N" },
    [1273] = { name = "Jogu the Drunk",             faction = "N" },
    [1275] = { name = "Ella",                       faction = "N" },
    [1280] = { name = "Tina Mudclaw",               faction = "N" },
    [1283] = { name = "Farmer Fung",                faction = "N" },
    [1345] = { name = "The Lorewalkers",            faction = "N" },
    [1515] = { name = "Arakkoa Outcasts",           faction = "N" },
    [1828] = { name = "Highmountain Tribe",         faction = "N" },
    [1859] = { name = "The Nightfallen",            faction = "N" },
    [1883] = { name = "Dreamweavers",               faction = "N" },
    [2165] = { name = "Army of the Light",          faction = "N" },  -- the 12.1.7 Lightforged decor at Vindicator Jaelaana; verified Faction.db2 12.1.7.71423
    [2391] = { name = "Rustbolt Resistance",        faction = "N" },
    [2507] = { name = "Dragonscale Expedition",     faction = "N" },
    [2510] = { name = "Valdrakken Accord",          faction = "N" },
    [2669] = { name = "Darkfuse Solutions",         faction = "N" },
    [2671] = { name = "Venture Company",            faction = "N" },
    [2673] = { name = "Bilgewater Cartel",          faction = "N" }, -- TWW Undermine (NOT 1133 Cata Horde-only)
    [2675] = { name = "Blackwater Cartel",          faction = "N" },
    [2677] = { name = "Steamwheedle Cartel",        faction = "N" },
    [2685] = { name = "Gallagio Loyalty Rewards Club", faction = "N" },  -- renown track under the Cartels (2653); verified Faction.db2 2026-12-01
    [2770] = { name = "Slayer's Duellum",           faction = "N" },

    -- Midnight (verified Faction.db2 12.0.5)
    [2699] = { name = "The Singularity",            faction = "N" },
    [2704] = { name = "Hara'ti",                    faction = "N" },
    [2710] = { name = "Silvermoon Court",           faction = "N" },
    [2764] = { name = "Prey: Season 1",             faction = "N" },
    [2792] = { name = "Ritual Sites",               faction = "N" },  -- renown-type; verified Faction.db2 2026-12-01
    -- Silvermoon Court subsidiaries (friendship reps, MoP-Tillers-style; parent 2710).
    -- friendship=true -> rep gates render as "reputation", not "Renown N".
    [2711] = { name = "Magisters",                  faction = "N", friendship = true },
    [2712] = { name = "Blood Knights",              faction = "N", friendship = true },
    [2713] = { name = "Farstriders",                faction = "N", friendship = true },
    [2714] = { name = "Shades of the Row",          faction = "N", friendship = true },

    -- Recipe rep gates (HDGR_RecipeSourceAugment's vendor sources; names and kinds
    -- verified Faction.db2 2026-10-25). The recipe detail names the faction from here.
    [2511] = { name = "Iskaara Tuskarr",            faction = "N" },
    [2590] = { name = "Council of Dornogal",        faction = "N" },
    [2696] = { name = "Amani Tribe",                faction = "N" },
    [2772] = { name = "Zul'jarra's Forces",         faction = "N" },
    [2808] = { name = "Preyhunter's Journey",       faction = "N" },  -- renown-type track; Wowhead calls its levels ranks
    [2773] = { name = "Captain Tokka",              faction = "N", friendship = true },
}

-- The eight standings in English, in the game's order: FACTION_STANDING_LABEL1-8 are in the
-- client's language, and HDG's data is not.
HDG.Constants.STANDINGS_EN = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }

-- Reverse index: name -> factionID. Lowercase aliases absorb catalog casing drift ("the Honorbound").
HDG.Constants.REP_FACTION_BY_NAME = {}
for id, e in pairs(HDG.Constants.REP_FACTIONS) do
    HDG.Constants.REP_FACTION_BY_NAME[e.name] = id
    HDG.Constants.REP_FACTION_BY_NAME[string.lower(e.name)] = id
end

-- ===== Pet decor =============================================================
-- Decor a PET can be placed on -- beds, plinths, cages, nests. It is furniture,
-- not a placed pet, so these are ordinary contentType 3 (Decor) catalog rows.
--
-- Keyed by decorID, which is what a blueprint manifest entry carries directly
-- (entry.recordID for contentType 3) -- so the split survives a catalog miss.
--
-- Source: HouseDecor.db2 `Flags & 0x800` (2048), the bit Blizzard sets for
-- pet-accepting decor. Exactly these 10 of 2911 rows carry it on 12.1.0.69382,
-- with no false positives (Rutaani Bird Perch and Perch of the Dawnfire Phoenix
-- are perch-shaped scenery and correctly unflagged). The runtime catalog API
-- does NOT expose the flag, which is why the list is baked here rather than
-- read live. Regenerate by re-filtering HouseDecor.csv when a patch adds pet
-- furniture; at 10 rows a constant beats a generated table.
HDG.Constants.PET_DECOR_BY_DECOR_ID = {
    [12245] = true,  -- Paw Pal Bed and Blanket
    [12246] = true,  -- Paw Pal Bed
    [15290] = true,  -- Cherished Pet's Rug
    [25101] = true,  -- Westfall Pet Cage
    [25102] = true,  -- Crossroads Pet Cage
    [25103] = true,  -- Crude Pet Cage
    [25105] = true,  -- Silvermoon Dragonhawk Incubator
    [25106] = true,  -- Cozy Lightbloom Lilypad
    [25121] = true,  -- Cozy Bird Nest
    [25122] = true,  -- Loyal Companion's Plinth
}

-- A memoized selector's cached value is dropped after this many dispatches
-- without a hit (Selectors:InvalidateMemos ages them), only while the main window
-- is closed (Selectors:HoldAging). Every memo used to live
-- for the session whether its view was ever revisited: 70 live memos, ~5 MB
-- (2026-09-13 audit). A hit resets the age; a miss recomputes once.
HDG.Constants.MEMO_IDLE_DISPATCHES = 400

-- 12.2's catalog dates each decor's first and latest copy: the Decor list can sort by
-- the latest (Sort: Acquired). Remove the gate when 12.2 is live.
if HDG.Constants.IS_122 then
    local sorts = HDG.Constants.DECOR_SORTS
    sorts[#sorts + 1] = "acquired"
end

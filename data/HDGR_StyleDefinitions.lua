-- HDG_StyleDefinitions.lua
-- Hand-authored style definitions for the Style tab
-- Each style: displayName, icon, tier, color, description
-- V2: query{}, boost{}, anti{} for faceted scoring engine
-- Thematic styles: subcategories[].query for item routing, minScore for quality bar

HDGR_StyleDefinitions = {

    -- ========================================================================
    -- ROOM CONCEPTS (tier = "thematic")
    -- ========================================================================

    ["rustic-tavern"] = {
        displayName = "Rustic Tavern",
        icon = "Interface\\Icons\\INV_Drink_10",
        tier = "thematic",
        color = { r = 0.6, g = 0.4, b = 0.2 },
        description = "A smoke-stained inn where every plank has a story. Rough-hewn tables bear the rings of a thousand tankards, iron fixtures hold sputtering candles, and the hearth never goes cold.",
        cover = { 248617, 246223, 253172, 239162 },  -- Stormwind Keg Stand; Cozy Hide-Covered Bench; Gundargaz Grand Keg; Wooden Mug
        minScore = 1.0,
        query = { mood = { "rustic" } },
        boost = {
            mood = { "cozy" },
            formality = { "humble", "common" },
            room = { "tavern", "kitchen", "dining-room", "cellar" },
            material = { "rough-wood", "wrought-iron", "ceramic", "rope-twine", "leather" },
            condition = { "worn", "weathered" },
            color = { "brown", "tan", "dark-brown", "amber" },
            motif = { "food-drink", "flame-fire" },
            light = { "candle-flame", "lantern", "brazier" },
        },
        anti = {
            mood = { "royal", "arcane", "void", "gothic", "holy" },
            formality = { "opulent" },
            material = { "crystal", "silk-velvet", "gold-gilt" },
            culture = { "nightborne", "void-elf", "ethereal", "nerubian" },
        },
        subcategories = {
            { key = "bar",       label = "The Bar",
              query = { category = { "container", "storage", "tool", "weapon-armor" } } },
            { key = "seating",   label = "Seating & Tables",
              query = { category = { "seating", "table", "bed" } } },
            { key = "hearth",    label = "Food & Hearth",
              query = { category = { "food-drink", "utility", "plant", "pet-creature" } } },
            { key = "ambiance",  label = "Ambiance",
              query = { category = { "lighting", "wall-art", "rug", "textile", "musical", "misc", "book-scroll", "trophy", "statue", "structural", "outdoor" } } },
        },
    },

    ["cozy-cottage"] = {
        displayName = "Cozy Cottage",
        icon = "Interface\\Icons\\INV_Fabric_Wool_01",
        tier = "thematic",
        color = { r = 0.8, g = 0.6, b = 0.4 },
        description = "Where the kettle is always warm and the quilts always thick. Soft cushions, dried flowers on the windowsill, and the smell of bread drifting from the kitchen.",
        cover = { 247663, 245515, 245372, 259045 },  -- Pandaren Scholar's Bookcase; Gilnean Wooden Bed; Covered Wooden Table; Paw Pal Bed and Blanket
        minScore = 1.0,
        query = { mood = { "cozy" } },
        boost = {
            formality = { "humble", "common" },
            room = { "bedroom", "kitchen", "lounge", "dining-room", "nursery" },
            material = { "woven-fabric", "rough-wood", "wicker-rattan", "leather", "ceramic" },
            condition = { "pristine", "worn" },
            color = { "tan", "brown", "ivory", "amber", "red", "dark-brown", "dark-red" },
            motif = { "floral", "food-drink", "animal" },
            light = { "candle-flame", "lantern" },
        },
        anti = {
            mood = { "military", "void", "gothic", "industrial" },
            formality = { "opulent" },
            material = { "crystal", "gold-gilt", "bone-horn" },
            culture = { "nerubian", "forsaken", "void-elf", "ethereal" },
        },
        subcategories = {
            { key = "furniture", label = "Furniture",
              query = { category = { "seating", "table", "storage", "structural" } } },
            { key = "soft",      label = "Soft & Cozy",
              query = { category = { "bed", "textile", "rug", "pet-creature" } } },
            { key = "kitchen",   label = "Kitchen & Pantry",
              query = { category = { "food-drink", "container", "plant", "tool" } } },
            { key = "warmth",    label = "Warmth & Light",
              query = { category = { "lighting", "wall-art", "utility", "misc", "book-scroll", "weapon-armor", "musical", "trophy", "statue", "outdoor" } } },
        },
    },

    ["arcane-study"] = {
        displayName = "Arcane Study",
        icon = "Interface\\Icons\\INV_Misc_Book_09",
        tier = "thematic",
        color = { r = 0.4, g = 0.3, b = 0.8 },
        description = "Towering shelves of forbidden knowledge, crystal spheres casting pale violet light, and the faint hum of wards etched into every surface. Knowledge is power -- organize it accordingly.",
        cover = { 245282, 273135, 238975, 246863 },  -- Silvermoon Library Bookcase; Void Elf Floating Desk; Reliquary Telescope; Open Tome of the Dragon's Dedication
        minScore = 1.0,
        query = { mood = { "scholarly", "arcane" } },
        boost = {
            room = { "library", "study", "laboratory" },
            material = { "crystal", "polished-wood", "stained-glass", "glass", "paper-parchment", "gold-gilt" },
            motif = { "runic", "celestial" },
            formality = { "refined" },
            color = { "purple", "blue", "teal", "gold", "violet", "dark-purple", "dark-blue" },
            light = { "crystal-glow", "magical-glow" },
        },
        anti = {
            mood = { "rustic", "military", "industrial", "primitive" },
            formality = { "crude" },
            condition = { "damaged", "ruined" },
            material = { "bone-horn", "rope-twine", "fur-pelt" },
        },
        subcategories = {
            { key = "tomes",    label = "Books & Scrolls",
              query = { category = { "book-scroll", "tool" } } },
            { key = "shelves",  label = "Shelves & Cases",
              query = { category = { "storage", "container", "utility", "structural" } } },
            { key = "desk",     label = "Desk & Seating",
              query = { category = { "table", "seating", "bed", "rug" } } },
            { key = "ambiance", label = "Arcane Ambiance",
              query = { category = { "lighting", "wall-art", "statue", "misc", "textile", "plant", "food-drink", "weapon-armor", "musical", "pet-creature", "trophy", "outdoor" } } },
        },
    },

    ["feast-hall"] = {
        displayName = "Feast Hall",
        icon = "Interface\\Icons\\INV_Misc_Food_15",
        tier = "thematic",
        color = { r = 0.8, g = 0.6, b = 0.1 },
        description = "Banners snap in the draft of the great doors, platters of roast boar stretch the length of the table, and goblets overflow with Dalaran Red. Tonight, every seat at the king's table is yours.",
        cover = { 249464, 244783, 257422, 251909 },  -- Valarjar Banner; Majestic Lightwood Table; Gilded Sunfury Chair; Eversong Feast Platter
        minScore = 1.0,
        query = { mood = { "festive", "royal" } },
        boost = {
            formality = { "common", "refined", "opulent" },
            room = { "great-hall", "dining-room", "tavern" },
            material = { "polished-wood", "gold-gilt", "polished-metal", "silk-velvet", "polished-stone" },
            motif = { "heraldic", "food-drink" },
            color = { "gold", "red", "purple", "dark-red", "dark-purple" },
        },
        anti = {
            mood = { "gothic", "void", "industrial", "primitive", "holy" },
            condition = { "damaged", "ruined" },
            material = { "bone-horn", "rope-twine" },
            culture = { "nerubian", "forsaken" },
        },
        subcategories = {
            { key = "seating",  label = "Grand Seating",
              query = { category = { "seating", "bed" } } },
            { key = "spread",   label = "The Spread",
              query = { category = { "table", "food-drink", "plant" } } },
            { key = "decor",    label = "Hall Decor",
              query = { category = { "wall-art", "rug", "textile", "lighting", "musical", "structural", "outdoor" } } },
            { key = "display",  label = "Trophies & Vessels",
              query = { category = { "trophy", "container", "storage", "statue", "misc", "utility", "book-scroll", "weapon-armor", "pet-creature", "tool" } } },
        },
    },

    ["workshop"] = {
        displayName = "Workshop",
        icon = "Interface\\Icons\\Trade_BlackSmithing",
        tier = "thematic",
        color = { r = 0.5, g = 0.4, b = 0.3 },
        description = "The forge never cools, the anvil rings from dawn to dusk, and every surface is buried under half-finished projects. If it can be hammered, welded, or wound with a spring -- it belongs here.",
        cover = { 246487, 283365, 246605, 272442 },  -- Gnomish Tesla Coil; Caravan Smith's Anvil; Mecha-Storage Mecha-Chest; Empty Wooden Toolbox
        minScore = 1.0,
        query = { mood = { "industrial" } },
        boost = {
            room = { "workshop", "laboratory", "construction", "armory" },
            material = { "wrought-iron", "rough-wood", "bronze-copper", "polished-metal", "glass" },
            motif = { "mechanical", "flame-fire" },
            condition = { "worn", "weathered" },
            color = { "black", "dark-brown", "gray", "amber", "dark-gray", "bronze", "copper" },
            formality = { "crude", "humble", "common" },
        },
        anti = {
            mood = { "royal", "arcane", "holy", "whimsical" },
            formality = { "opulent" },
            material = { "silk-velvet", "crystal", "gold-gilt" },
            culture = { "nightborne", "void-elf", "ethereal" },
        },
        subcategories = {
            { key = "tools",    label = "Forge & Tools",
              query = { category = { "tool", "utility", "structural" } } },
            { key = "storage",  label = "Storage",
              query = { category = { "container", "storage", "food-drink", "plant" } } },
            { key = "fixtures", label = "Furnishings",
              query = { category = { "seating", "table", "rug", "bed", "textile", "wall-art" } } },
            { key = "heavy",    label = "Heavy Gear",
              query = { category = { "misc", "lighting", "weapon-armor", "book-scroll", "musical", "pet-creature", "trophy", "statue", "outdoor" } } },
        },
    },

    ["sacred-shrine"] = {
        displayName = "Sacred Shrine",
        icon = "Interface\\Icons\\Spell_Holy_SurgeOfLight",
        tier = "thematic",
        color = { r = 0.9, g = 0.85, b = 0.5 },
        description = "Incense coils toward a vaulted ceiling, every candle is lit, and every mosaic tells a story of sacrifice and redemption. Enter quietly -- the Light remembers.",
        cover = { 250231, 287665, 257349, 249559 },  -- Silver Hand Banner; Scarlet Cathedral Altar; Naaru Crystal Icon; Reverent Sin'dorei Statue
        minScore = 1.0,
        query = { mood = { "holy" } },
        boost = {
            room = { "shrine", "great-hall" },
            motif = { "holy-symbol", "celestial" },
            material = { "polished-stone", "carved-stone", "stained-glass", "gold-gilt", "crystal" },
            formality = { "refined", "opulent" },
            color = { "gold", "white", "purple", "ivory", "amber", "yellow", "dark-purple" },
            light = { "candle-flame", "crystal-glow", "magical-glow" },
        },
        anti = {
            mood = { "gothic", "void", "industrial", "military" },
            motif = { "skull-bone", "demonic", "web-spider", "eye-tentacle" },
            material = { "bone-horn", "rope-twine" },
            culture = { "forsaken", "nerubian" },
        },
        subcategories = {
            { key = "sacred",   label = "Sacred Objects",
              query = { category = { "statue", "misc", "trophy", "weapon-armor" } } },
            { key = "furnish",  label = "Furnishings",
              query = { category = { "seating", "table", "rug", "textile", "bed", "storage" } } },
            { key = "ritual",   label = "Ritual & Light",
              query = { category = { "lighting", "container", "utility", "book-scroll", "tool", "musical" } } },
            { key = "arch",     label = "Architecture",
              query = { category = { "wall-art", "structural", "plant", "food-drink", "pet-creature", "outdoor" } } },
        },
    },

    ["garden-retreat"] = {
        displayName = "Garden Retreat",
        icon = "Interface\\Icons\\INV_Misc_Flower_02",
        tier = "thematic",
        color = { r = 0.3, g = 0.7, b = 0.4 },
        description = "Moonlight filters through ancient boughs, water murmurs over moss-covered stones, and every path leads deeper into green. The world's troubles cannot follow you here.",
        cover = { 284114, 248619, 283285, 282327 },  -- Wandering Sentinel Tree; Stormwind Gazebo; Lush Wildgrove Fern; Fae Animashroom
        minScore = 1.0,
        query = { mood = { "nature" } },
        boost = {
            room = { "garden", "greenhouse", "balcony" },
            material = { "organic-plant", "rough-stone", "carved-stone", "wicker-rattan" },
            motif = { "vine-leaf", "floral", "animal" },
            color = { "green", "dark-green", "teal", "brown", "ivory", "dark-brown" },
            category = { "plant", "outdoor" },
        },
        anti = {
            mood = { "military", "industrial", "void", "gothic" },
            material = { "wrought-iron", "polished-metal", "bone-horn" },
            motif = { "skull-bone", "mechanical", "demonic" },
        },
        subcategories = {
            { key = "green",     label = "Living Green",
              query = { category = { "plant", "outdoor", "pet-creature" } } },
            { key = "furniture", label = "Garden Furniture",
              query = { category = { "seating", "table", "rug", "bed", "textile", "storage" } } },
            { key = "stone",     label = "Water & Stone",
              query = { category = { "statue", "utility", "misc", "structural", "trophy", "weapon-armor" } } },
            { key = "ornament",  label = "Light & Ornament",
              query = { category = { "lighting", "wall-art", "container", "food-drink", "book-scroll", "tool", "musical" } } },
        },
    },

    ["war-camp"] = {
        displayName = "War Camp",
        icon = "Interface\\Icons\\Ability_Warrior_ShieldWall",
        tier = "thematic",
        color = { r = 0.7, g = 0.2, b = 0.2 },
        description = "Mud-stained maps pinned to a command table, weapons racked three deep, and the smell of oiled leather. This is where orders are given and victories are planned.",
        cover = { 287662, 245474, 248801, 264334 },  -- Scarlet Crusade Banner; Forsaken War Planning Table; Stormwind Weapon Rack; Amani War Drum
        minScore = 1.0,
        query = { mood = { "military" } },
        boost = {
            room = { "armory", "trophy-room", "great-hall" },
            material = { "wrought-iron", "polished-metal", "leather", "rough-wood", "bone-horn" },
            motif = { "heraldic", "dragon", "skull-bone" },
            formality = { "crude", "humble", "common" },
            color = { "dark-red", "black", "dark-gray", "red", "silver" },
            category = { "weapon-armor", "trophy" },
        },
        anti = {
            mood = { "cozy", "whimsical", "holy" },
            formality = { "opulent" },
            material = { "silk-velvet", "crystal", "wicker-rattan" },
            motif = { "floral" },
        },
        subcategories = {
            { key = "arsenal",  label = "Arsenal",
              query = { category = { "weapon-armor", "tool", "structural" } } },
            { key = "command",  label = "Command Post",
              query = { category = { "table", "seating", "storage", "book-scroll", "bed" } } },
            { key = "trophies", label = "Trophies & Banners",
              query = { category = { "trophy", "wall-art", "textile", "rug", "statue", "outdoor" } } },
            { key = "fixtures", label = "Camp Fixtures",
              query = { category = { "lighting", "container", "misc", "utility", "plant", "food-drink", "musical", "pet-creature" } } },
        },
    },

    ["seafarers-haven"] = {
        displayName = "Seafarer's Haven",
        icon = "Interface\\Icons\\INV_Misc_Spyglass_03",
        tier = "thematic",
        color = { r = 0.2, g = 0.5, b = 0.7 },
        description = "Salt-crusted lanterns swing from the rafters, charts and compasses litter the captain's desk, and every rope has been tied and retied a hundred times. The sea calls -- best keep one eye on the horizon.",
        cover = { 280232, 252394, 253179, 263031 },  -- Sea Glass Lamp Post; Bowhull Bookcase; Ornamental Proudmoore Anchor; Twisted Rope Coil
        minScore = 1.0,
        query = { mood = { "seafaring" } },
        boost = {
            room = { "tavern", "balcony", "cellar" },
            material = { "rope-twine", "rough-wood", "bronze-copper", "glass" },
            motif = { "wave-water", "animal" },
            color = { "blue", "dark-blue", "teal", "sky-blue", "tan", "dark-brown", "amber" },
            condition = { "worn", "weathered" },
        },
        anti = {
            mood = { "arcane", "void", "holy", "gothic" },
            formality = { "opulent" },
            material = { "crystal", "gold-gilt", "silk-velvet" },
            motif = { "demonic", "holy-symbol", "eye-tentacle" },
        },
        subcategories = {
            { key = "navigation", label = "Navigation",
              query = { category = { "book-scroll", "tool", "misc", "weapon-armor" } } },
            { key = "ship",       label = "Ship Fixtures",
              query = { category = { "lighting", "utility", "container", "structural" } } },
            { key = "furniture",  label = "Seaside Furnishings",
              query = { category = { "seating", "table", "storage", "rug", "bed" } } },
            { key = "nautical",   label = "Nautical Decor",
              query = { category = { "wall-art", "trophy", "textile", "statue", "plant", "food-drink", "musical", "pet-creature", "outdoor" } } },
        },
    },

    ["dark-sanctum"] = {
        displayName = "Dark Sanctum",
        icon = "Interface\\Icons\\Spell_Shadow_AntiShadow",
        tier = "thematic",
        color = { r = 0.5, g = 0.2, b = 0.6 },
        description = "Shadows pool in every corner, pale flames burn without heat, and the whispers never quite form words. The line between power and corruption is drawn in chalk on the floor.",
        cover = { 263996, 250693, 241067, 250307 },  -- Twilight Tabernacle; Altar of the Corrupted Flames; Large Forsaken Spiked Brazier; Tome of the Corrupt
        minScore = 1.0,
        query = { mood = { "gothic", "void" } },
        boost = {
            room = { "cellar", "shrine", "laboratory", "armory" },
            material = { "bone-horn", "carved-stone", "crystal", "wrought-iron", "polished-metal" },
            motif = { "skull-bone", "eye-tentacle", "demonic", "web-spider", "runic" },
            color = { "dark-purple", "purple", "black", "dark-gray", "violet", "blue", "dark-blue" },
            culture = { "forsaken", "nerubian", "void-elf" },
            light = { "magical-glow", "crystal-glow" },
            condition = { "damaged", "weathered" },
        },
        anti = {
            mood = { "cozy", "whimsical", "festive", "nature" },
            material = { "wicker-rattan", "organic-plant" },
            motif = { "floral", "food-drink" },
            color = { "gold", "amber", "ivory" },
        },
        subcategories = {
            { key = "relics",   label = "Dark Relics",
              query = { category = { "statue", "misc", "trophy", "weapon-armor" } } },
            { key = "furnish",  label = "Grim Furnishings",
              query = { category = { "seating", "table", "storage", "bed", "rug" } } },
            { key = "shadow",   label = "Shadow & Flame",
              query = { category = { "lighting", "wall-art", "textile", "structural", "outdoor" } } },
            { key = "ritual",   label = "Ritual Tools",
              query = { category = { "container", "tool", "utility", "book-scroll", "plant", "food-drink", "musical", "pet-creature" } } },
        },
    },

    ["vamooses-elements"] = {
        displayName = "Vamoose's Elements",
        icon = "Interface\\AddOns\\HousingDecorGuide\\textures\\vamoose_elements",
        tier = "thematic",
        color = { r = 0.3, g = 0.6, b = 0.9 },
        description = "The elements answer to those who listen. Lightning arcs between crystal conduits, wind chimes sing without breeze, and every torch burns the pale blue of spirit fire. Storm above, earth below -- here a shaman communes, the veil thin as breath.",
        cover = { 250916, 250914, 287707, 257403 },  -- Pedestal of the Maelstrom's Wisdom; Elemental Altar of the Maelstrom; Jinyu Lotus Fountain; Maelstrom Lava Lamp
        minScore = 1.0,
        query = { mood = { "nature", "primitive", "arcane", "mysterious", "industrial" } },
        boost = {
            mood = { "mysterious" },
            room = { "shrine", "garden", "balcony", "greenhouse" },
            material = { "crystal", "rough-stone", "carved-stone", "bone-horn", "organic-plant", "bronze-copper", "glass" },
            motif = { "tribal", "runic", "flame-fire", "vine-leaf", "celestial", "wave-water" },
            culture = { "tauren", "troll", "draenei", "zandalari", "draconic", "haranir", "ethereal", "titan-forged" },
            color = { "blue", "sky-blue", "teal", "white", "silver", "violet", "purple", "amber", "orange", "dark-blue", "dark-purple" },
            light = { "magical-glow", "crystal-glow", "brazier" },
            formality = { "crude", "humble", "common", "refined" },
        },
        anti = {
            mood = { "royal", "gothic", "void" },
            formality = { "opulent" },
            material = { "silk-velvet", "gold-gilt", "polished-metal" },
            motif = { "skull-bone", "eye-tentacle", "demonic", "mechanical", "heraldic", "food-drink" },
        },
        subcategories = {
            { key = "storm",     label = "Storm & Sky",
              query = { category = { "lighting", "outdoor", "misc", "tool", "weapon-armor" } } },
            { key = "earth",     label = "Earth & Stone",
              query = { category = { "structural", "wall-art", "trophy" } } },
            { key = "spirit",    label = "Spirit & Ritual",
              query = { category = { "statue", "container", "book-scroll", "musical", "pet-creature", "utility" } } },
            { key = "hearth",    label = "Hearthstone",
              query = { category = { "seating", "table", "storage", "bed", "rug", "textile", "food-drink", "plant" } } },
        },
    },

    -- ========================================================================
    -- THEMED CONCEPTS (tier = "themed")
    -- ========================================================================

    ["witchs-den"] = {
        displayName = "Witch's Den",
        icon = "Interface\\Icons\\Trade_Alchemy",
        tier = "themed",
        color = { r = 0.4, g = 0.6, b = 0.3 },
        description = "Jars of things that shouldn't be jarred line crooked shelves, a cauldron bubbles over a smokeless flame, and the resident cat watches with eyes that know too much. Wipe your feet -- those mushrooms are load-bearing.",
        cover = { 282098, 256924, 250784, 263875 },  -- Elaborate Heartsbane Doom Catcher; Hash'ey Heartbroth Cauldron; Uncrowned Apothecary's Supplies; Griftah's Resizing Hex-Skull
        minScore = 1.0,
        query = { mood = { "mysterious" } },
        boost = {
            room = { "cellar", "kitchen", "greenhouse", "shrine", "laboratory", "trophy-room" },
            material = { "ceramic", "glass", "organic-plant", "carved-wood", "bone-horn", "crystal", "carved-stone" },
            motif = { "eye-tentacle", "vine-leaf", "animal", "skull-bone", "runic", "tribal" },
            color = { "purple", "dark-green", "teal", "dark-purple", "violet", "green" },
            category = { "book-scroll", "plant", "container" },
            light = { "magical-glow", "candle-flame" },
        },
        anti = {
            mood = { "military", "royal", "industrial" },
            formality = { "opulent", "refined" },
            material = { "gold-gilt", "polished-metal" },
            motif = { "heraldic", "mechanical" },
        },
        subcategories = {
            { key = "reagents",  label = "Potions & Reagents",
              query = { category = { "container", "food-drink", "plant", "outdoor" } } },
            { key = "texts",     label = "Forbidden Texts",
              query = { category = { "book-scroll", "misc", "trophy" } } },
            { key = "furnish",   label = "Den Furnishings",
              query = { category = { "seating", "table", "storage", "rug", "textile", "bed", "structural" } } },
            { key = "oddities",  label = "Oddities & Omens",
              query = { category = { "lighting", "statue", "wall-art", "tool", "pet-creature", "utility", "weapon-armor", "musical" } } },
        },
    },

    ["tribal-lodge"] = {
        displayName = "Tribal Lodge",
        icon = "Interface\\Icons\\INV_Misc_Drum_01",
        tier = "themed",
        color = { r = 0.7, g = 0.4, b = 0.2 },
        description = "Pelts hang thick on the walls, totems carved from ancient wood guard every entrance, and the fire pit at the center has burned since before the first roads. Ancestors are listening -- speak with respect.",
        cover = { 267207, 246608, 246610, 245454 },  -- Amani Territorial Totem; Long Leather-Clad Table; Razorwind Standing Mirror; Small Highmountain Drum
        minScore = 1.0,
        query = { mood = { "primitive" } },
        boost = {
            room = { "great-hall", "trophy-room", "stable", "shrine", "tavern" },
            material = { "fur-pelt", "bone-horn", "rough-wood", "leather", "rough-stone", "rope-twine" },
            motif = { "tribal", "animal", "flame-fire", "skull-bone" },
            culture = { "tauren", "troll", "zandalari", "vulpera" },
            color = { "brown", "dark-brown", "tan", "red", "amber", "dark-red", "orange", "ivory" },
            formality = { "crude", "humble" },
            condition = { "weathered", "worn" },
        },
        anti = {
            mood = { "arcane", "royal", "scholarly" },
            formality = { "opulent", "refined" },
            material = { "crystal", "gold-gilt", "silk-velvet", "polished-stone", "glass" },
            motif = { "celestial" },
        },
        subcategories = {
            { key = "pelts",     label = "Pelts & Trophies",
              query = { category = { "trophy", "textile", "rug", "pet-creature" } } },
            { key = "art",       label = "Tribal Art",
              query = { category = { "statue", "wall-art", "misc", "musical", "book-scroll" } } },
            { key = "furnish",   label = "Lodge Furnishings",
              query = { category = { "seating", "table", "storage", "bed", "food-drink", "plant", "outdoor" } } },
            { key = "fire",      label = "Fire & Light",
              query = { category = { "lighting", "utility", "container", "tool", "weapon-armor" } } },
        },
    },

    ["kafa-shop"] = {
        displayName = "Kafa Shop",
        icon = "Interface\\Icons\\INV_Drink_17",
        tier = "themed",
        color = { r = 0.55, g = 0.35, b = 0.2 },
        description = "The aroma of freshly ground kafa beans fills the air, mismatched chairs surround well-worn tables, and someone in the corner is always reading. Pull up a seat -- your order is almost ready.",
        cover = { 248402, 252417, 252040, 251474 },  -- Grummle Kafa Refinery; Plush Cushioned Chair; Sealed Sack of Roasted Kafa; Ceramic Kafa Mug
        minScore = 1.0,
        query = { mood = { "cozy", "scholarly", "rustic", "industrial" } },
        boost = {
            room = { "lounge", "study", "kitchen", "tavern", "library" },
            material = { "ceramic", "polished-wood", "woven-fabric", "paper-parchment", "leather", "rough-wood" },
            motif = { "food-drink", "floral" },
            color = { "brown", "tan", "ivory", "amber", "dark-brown" },
            formality = { "humble", "common", "refined" },
            light = { "candle-flame", "lantern" },
            condition = { "pristine", "worn", "weathered" },
        },
        anti = {
            mood = { "military", "void", "gothic" },
            formality = { "opulent" },
            material = { "bone-horn", "crystal", "wrought-iron" },
            motif = { "skull-bone", "demonic", "tribal" },
        },
        subcategories = {
            { key = "kafa",      label = "Kafa Station",
              query = { category = { "food-drink", "container", "tool", "utility" } } },
            { key = "reading",   label = "Reading Nook",
              query = { category = { "book-scroll", "misc", "trophy", "musical" } } },
            { key = "seating",   label = "Seating & Tables",
              query = { category = { "seating", "table", "bed", "storage", "structural" } } },
            { key = "ambiance",  label = "Ambiance",
              query = { category = { "lighting", "wall-art", "rug", "textile", "statue", "plant", "weapon-armor", "pet-creature", "outdoor" } } },
        },
    },

    ["zandalari-creche"] = {
        displayName = "Zandalari Creche",
        icon = 2058078,
        tier = "themed",
        color = { r = 0.0, g = 0.7, b = 0.5 },
        description = "Little feet patter across sun-warmed stone as tiny trolls chase plush murlocs between pillars. Loa totems stand guard, bright fabrics hang from gold-trimmed walls, and the jungle creeps in. Dis be where de next generation grows strong.",
        cover = { 274537, 264252, 249550, 263294 },  -- Shrine of Jan'alai, Loa of Fire; Zul'Aman Forest Hammock; Wind Rider Roost; Cuddly Gold-Colored Grrgle
        minScore = 1.0,
        query = { mood = { "primitive", "whimsical", "cozy", "nature" } },
        boost = {
            culture = { "zandalari", "troll", "tauren", "vulpera" },
            mood = { "festive" },
            room = { "nursery", "garden", "lounge", "shrine", "greenhouse" },
            material = { "woven-fabric", "carved-stone", "gold-gilt", "organic-plant", "rough-wood", "bone-horn", "fur-pelt", "ceramic" },
            motif = { "animal", "tribal", "vine-leaf", "food-drink", "floral" },
            color = { "gold", "teal", "green", "amber", "orange", "red", "tan", "dark-green", "dark-red" },
            formality = { "humble", "common", "crude" },
            light = { "brazier", "candle-flame", "lantern" },
            condition = { "pristine", "worn" },
            subject = { "plushie", "toy", "egg", "roost", "tree", "totem", "drum", "idol", "fern", "vine", "bush", "flower", "pot-plant", "statue" },
        },
        anti = {
            mood = { "void", "gothic", "military" },
            material = { "polished-metal", "silk-velvet", "glass" },
            culture = { "nightborne", "void-elf", "nerubian", "gnome", "forsaken" },
            motif = { "mechanical", "eye-tentacle", "demonic", "skull-bone" },
        },
        subcategories = {
            { key = "play",     label = "Toys & Plushies",
              query = { category = { "pet-creature", "misc", "musical", "tool" } } },
            { key = "nap",      label = "Nap & Rest",
              query = { category = { "bed", "seating", "rug", "textile", "lighting" } } },
            { key = "loa",      label = "Loa & Lessons",
              query = { category = { "statue", "wall-art", "trophy", "book-scroll", "weapon-armor" } } },
            { key = "jungle",   label = "Jungle Nursery",
              query = { category = { "plant", "outdoor", "food-drink", "container", "table", "storage", "structural", "utility" } } },
        },
    },

    -- ========================================================================
    -- FACTION THEMES (tier = "faction")
    -- ========================================================================

    ["alliance"] = {
        displayName = "Alliance",
        icon = "Interface\\Icons\\Inv_BannerPVP_02",
        tier = "faction",
        color = { r = 0.2, g = 0.4, b = 0.8 },
        description = "Stone keeps, stained glass windows, and the banners of seven proud peoples. From Stormwind's marble halls to Ironforge's fiery depths, the Alliance builds to last.",
        cover = { 247757, 246426, 246876, 263298 },  -- Alliance Battlefield Banner; Ornate Ironforge Table; Founder's Point Lamppost; Cuddly Alliance Blue Grrgle
        minScore = 0.3,
        -- Blizzard's own Alliance tag decides membership. The six cultures were the query until
        -- 2026-11-13: a decor has one culture, so asking for six at once matched nothing in full
        -- and the style had no signature decor. Culture is now the one boost: it lists untagged
        -- pieces of those cultures after the tagged ones. The motif, formality, material, colour
        -- and mood boosts are gone with the culture query: a decor with no faction tag loses
        -- nothing for missing the query, so any one of them listed it (1,348 decor on this page).
        query = { faction = { "alliance" } },
        boost = {
            culture = { "human", "dwarf", "gnome", "night-elf", "draenei", "worgen" },
        },
        anti = {
            culture = { "orc", "troll", "tauren", "forsaken", "goblin", "blood-elf", "zandalari", "vulpera" },
            motif = { "skull-bone", "tribal" },
            mood = { "primitive" },
        },
        subcategories = {
            { key = "furniture", label = "Furniture",
              query = { category = { "seating", "table", "bed", "storage", "structural" } } },
            { key = "art",       label = "Art & Banners",
              query = { category = { "wall-art", "textile", "statue", "trophy", "weapon-armor" } } },
            { key = "fixtures",  label = "Fixtures",
              query = { category = { "lighting", "utility", "container", "misc", "food-drink", "pet-creature" } } },
            { key = "nature",    label = "Crafts & Nature",
              query = { category = { "book-scroll", "tool", "plant", "rug", "musical", "outdoor" } } },
        },
    },

    ["horde"] = {
        displayName = "Horde",
        icon = "Interface\\Icons\\Inv_BannerPVP_01",
        tier = "faction",
        color = { r = 0.8, g = 0.2, b = 0.2 },
        description = "Spikes on everything, red banners over iron gates, and the drumbeat of a war machine that never sleeps. From Orgrimmar's steel towers to Zandalar's golden pyramids, strength is the only currency.",
        cover = { 247745, 246868, 250093, 263299 },  -- Horde Dueling Flag; Wide Hide-Covered Bench; Tusked Weapon Rack; Cuddly Horde Red Grrgle
        minScore = 0.3,
        -- Blizzard's own Horde tag decides membership; culture is the one boost (see "alliance").
        query = { faction = { "horde" } },
        boost = {
            culture = { "orc", "troll", "tauren", "forsaken", "goblin", "blood-elf", "zandalari", "vulpera" },
        },
        anti = {
            culture = { "human", "dwarf", "gnome", "night-elf", "draenei", "worgen" },
            motif = { "heraldic", "holy-symbol" },
            mood = { "scholarly" },
        },
        subcategories = {
            { key = "furniture", label = "Furniture",
              query = { category = { "seating", "table", "bed", "storage", "structural" } } },
            { key = "art",       label = "Art & Banners",
              query = { category = { "wall-art", "textile", "statue", "trophy", "musical" } } },
            { key = "fixtures",  label = "Fixtures",
              query = { category = { "lighting", "utility", "container", "misc", "food-drink", "pet-creature" } } },
            { key = "arms",      label = "Arms & Relics",
              query = { category = { "weapon-armor", "tool", "book-scroll", "rug", "plant", "outdoor" } } },
        },
    },
}

-- Ordered list for UI display (controls card rendering order)
-- Tier display names and order

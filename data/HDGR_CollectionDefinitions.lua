-- HDGR_CollectionDefinitions.lua
-- Useful Collections: auto-resolved item groups from AllDecorDB name patterns
-- Each collection uses string.find() on item names (case-sensitive, substring match)
-- namePatterns = OR logic (match any), excludePatterns = override (exclude if any match)

HDGR_CollectionDefinitions = {

    -- ========================================================================
    -- FURNITURE
    -- ========================================================================

    ["chairs-seating"] = {
        displayName = "Chairs & Seating",
        icon = "Interface\\Icons\\INV_Misc_Bag_Chair",
        tier = "collection",
        color = { r = 0.72, g = 0.53, b = 0.33 },
        description = "All types of chairs, benches, stools, thrones, and seating furniture for your home.",
        cover = { 250402 },  -- Vrykul Lord's Throne
        namePatterns = { "Chair", "Bench", "Stool", "Throne", "Bean Bag", "Couch", "Divan", "Chaise" },
        excludePatterns = { "Grindstone", "Workbench" },
    },

    ["tables-desks"] = {
        displayName = "Tables & Desks",
        icon = "Interface\\Icons\\INV_Misc_Desecrated_PlateBoots",
        tier = "collection",
        color = { r = 0.65, g = 0.50, b = 0.35 },
        description = "Tables, desks, counters, and flat work surfaces of every shape and culture.",
        cover = { 245260 },  -- Kaldorei Chef's Table
        namePatterns = { "Table", "Desk" },
        excludePatterns = { "Stable", "Adjustable", "Turntable", "Notable", "Tablet", "Table Lamp", "Table Saw" },
    },

    ["beds-bedding"] = {
        displayName = "Beds & Bedding",
        icon = "Interface\\Icons\\INV_Misc_Bed_02",
        tier = "collection",
        color = { r = 0.55, g = 0.45, b = 0.65 },
        description = "Beds, cots, hammocks, bunk beds, and sleeping furniture.",
        cover = { 238860 },  -- Deluxe Val'sharah Bed
        namePatterns = { " Bed", "Bunkbed", "Hammock", "Cot ", "Sleeping Cot" },
    },

    ["shelves-storage"] = {
        displayName = "Shelves & Bookcases",
        icon = "Interface\\Icons\\INV_Misc_Book_09",
        tier = "collection",
        color = { r = 0.58, g = 0.44, b = 0.30 },
        description = "Shelving, bookcases, cabinets, dressers, wardrobes, and display storage.",
        cover = { 246411 },  -- Ironforge Bookcase
        namePatterns = { "Shelf", "Shelves", "Bookcase", "Cabinet", "Dresser", "Wardrobe", "Armoire", "Hutch" },
        excludePatterns = { "Shelfcap" },
    },

    ["barrels-crates"] = {
        displayName = "Barrels & Crates",
        icon = "Interface\\Icons\\INV_Crate_02",
        tier = "collection",
        color = { r = 0.60, g = 0.45, b = 0.28 },
        description = "Barrels, crates, kegs, and bulk storage containers.",
        cover = { 248617 },  -- Stormwind Keg Stand
        namePatterns = { "Barrel", "Crate", "Keg" },
    },

    ["cushions-pillows"] = {
        displayName = "Cushions & Pillows",
        icon = "Interface\\Icons\\INV_Fabric_Linen_01",
        tier = "collection",
        color = { r = 0.70, g = 0.55, b = 0.70 },
        description = "Throw pillows, seat cushions, blankets, and other soft furnishings.",
        cover = { 264243 },  -- Firm Haranir Pillow
        namePatterns = { "Cushion", "Pillow", "Blanket" },
        excludePatterns = { "Cushioned" },
    },

    -- ========================================================================
    -- LIGHTING
    -- ========================================================================

    ["candles-braziers"] = {
        displayName = "Candles & Braziers",
        icon = "Interface\\Icons\\INV_Misc_Candle_01",
        tier = "collection",
        color = { r = 0.90, g = 0.65, b = 0.20 },
        description = "Candles, braziers, torches, candelabras, and open-flame light sources.",
        cover = { 257399 },  -- Zandalari War Brazier
        namePatterns = { "Candle", "Brazier", "Torch", "Candelabra" },
        excludePatterns = { "Candlecooker", "Awning" },
    },

    ["lamps-lanterns"] = {
        displayName = "Lamps & Lanterns",
        icon = "Interface\\Icons\\INV_Offhand_Stratholme_A_02",
        tier = "collection",
        color = { r = 0.85, g = 0.75, b = 0.40 },
        description = "Lamps, lanterns, sconces, lampposts, and enclosed light sources.",
        cover = { 248939 },  -- Stormwind Lamppost
        namePatterns = { "Lamp", "Lantern", "Sconce", "Lamppost" },
        excludePatterns = { "Painting", "Blossom" },
    },

    ["chandeliers"] = {
        displayName = "Chandeliers",
        icon = "Interface\\Icons\\INV_Misc_Chandelier_01",
        tier = "collection",
        color = { r = 0.80, g = 0.70, b = 0.50 },
        description = "Overhead chandeliers and hanging light fixtures.",
        cover = { 244533 },  -- Iron Chain Chandelier
        namePatterns = { "Chandelier" },
    },

    -- ========================================================================
    -- TEXTILES
    -- ========================================================================

    ["rugs-carpets"] = {
        displayName = "Rugs & Carpets",
        icon = "Interface\\Icons\\INV_Misc_Rug_01",
        tier = "collection",
        color = { r = 0.72, g = 0.28, b = 0.28 },
        description = "Floor rugs, carpets, mats, and textile floor coverings.",
        cover = { 276667 },  -- Large Ornate Khanam's Rug
        namePatterns = { "Rug", "Carpet" },
        excludePatterns = { "Rugged", "Net" },
        addTag = "rug",
    },

    ["banners-flags"] = {
        displayName = "Banners & Flags",
        icon = "Interface\\Icons\\INV_Banner_03",
        tier = "collection",
        color = { r = 0.75, g = 0.35, b = 0.25 },
        description = "Wall banners, flags, standards, pennants, and hanging displays.",
        cover = { 247759 },  -- Horde Battlefield Banner
        namePatterns = { "Banner", "Flag", "Standard", "Pennant" },
        excludePatterns = { "Ivy" },
    },

    ["curtains-drapes"] = {
        displayName = "Curtains & Drapes",
        icon = "Interface\\Icons\\INV_Fabric_Silk_01",
        tier = "collection",
        color = { r = 0.50, g = 0.40, b = 0.60 },
        description = "Window curtains, drapes, and hanging fabric dividers.",
        cover = { 288021 },  -- Admiralty Theater Curtains
        namePatterns = { "Curtain", "Drape" },
    },

    -- ========================================================================
    -- KNOWLEDGE & ART
    -- ========================================================================

    ["books-scrolls"] = {
        displayName = "Books & Scrolls",
        icon = "Interface\\Icons\\INV_Misc_Book_09",
        tier = "collection",
        color = { r = 0.50, g = 0.55, b = 0.70 },
        description = "Books, scrolls, tomes, manuscripts, scriptures, and written works.",
        cover = { 250113 },  -- Ebon Blade Tome
        namePatterns = { "Book", "Scroll", "Tome", "Manuscript", "Scripture", "Literature" },
        excludePatterns = { "Bookcase", "Bookshelf", "Painting", "Bookshel" },
    },

    ["paintings-art"] = {
        displayName = "Paintings & Portraits",
        icon = "Interface\\Icons\\INV_Misc_PaperBundle_02",
        tier = "collection",
        color = { r = 0.60, g = 0.45, b = 0.55 },
        description = "Paintings, portraits, tapestries, and wall-mounted artwork.",
        cover = { 245383 },  -- "Sunrise Canyon" Painting
        namePatterns = { "Painting", "Portrait", "Tapestry" },
    },

    -- ========================================================================
    -- NATURE & OUTDOOR
    -- ========================================================================

    ["plants-trees"] = {
        displayName = "Plants & Trees",
        icon = "Interface\\Icons\\INV_Misc_Herb_AncientLichen",
        tier = "collection",
        color = { r = 0.35, g = 0.70, b = 0.35 },
        description = "Living plants, trees, bushes, vines, ferns, flowers, cacti, and greenery.",
        cover = { 284112 },  -- Highmaul Sentinel Tree
        namePatterns = { "Plant", "Tree", "Bush", "Shrub", "Vine", "Fern",
            "Flower", "Cactus", " Ivy", "Palm", "Moss", "Sapling" },
        excludePatterns = { "Treeline", "Rock", "Fence", "Lamp" },
        addTag = "plant",
    },

    ["rocks-stone"] = {
        displayName = "Rocks & Stone",
        icon = "Interface\\Icons\\INV_Ore_Mithril_01",
        tier = "collection",
        color = { r = 0.55, g = 0.55, b = 0.55 },
        description = "Natural rocks, boulders, stone formations, and geological features.",
        cover = { 248337 },  -- Round-Top Boulder
        namePatterns = { "Rock", "Stone", "Boulder" },
        excludePatterns = { "Fireplace", "Fountain", "Grindstone", "Keystone", "Bookcase", "Stonework Fireplace", "Hearthstone", "Lamp", "Table", "Rocket" },
        needTags = { "outdoor", "structural" },
    },

    ["fountains-water"] = {
        displayName = "Fountains & Water",
        icon = "Interface\\Icons\\INV_Elemental_Mote_Water01",
        tier = "collection",
        color = { r = 0.30, g = 0.55, b = 0.80 },
        description = "Fountains, water basins, wells, and decorative water features.",
        cover = { 245657 },  -- Stonework Fountain
        namePatterns = { "Fountain", "Basin" },
    },

    ["garden-planting"] = {
        displayName = "Garden Features",
        icon = "Interface\\Icons\\INV_Misc_Herb_08",
        tier = "collection",
        color = { r = 0.45, g = 0.65, b = 0.35 },
        description = "Planters, garden fixtures, hedges, trellises, and topiary.",
        cover = { 271162 },  -- Sin'dorei Garden Swing
        namePatterns = { "Planter", "Garden", "Hedge", "Trellis", "Topiary" },
        needTags = { "plant", "outdoor" },
        keepPatterns = { "Planter", "Swing", "Arch" },
    },

    -- ========================================================================
    -- FUNCTIONAL
    -- ========================================================================

    ["fireplaces"] = {
        displayName = "Fireplaces & Hearths",
        icon = "Interface\\Icons\\Spell_Fire_Incinerate",
        tier = "collection",
        color = { r = 0.85, g = 0.45, b = 0.20 },
        description = "Fireplaces, hearths, and indoor heating fixtures.",
        cover = { 245549 },  -- Trueshot Lodge Fireplace
        namePatterns = { "Fireplace", "Hearth" },
        excludePatterns = { "Armillary" },
    },

    ["food-drink"] = {
        displayName = "Food & Drink",
        icon = "Interface\\Icons\\INV_Drink_10",
        tier = "collection",
        color = { r = 0.75, g = 0.55, b = 0.25 },
        description = "Platters, mugs, goblets, bottles, cheese, fruit, and food displays.",
        cover = { 272443 },  -- Suramar Arcfruit Bowl
        namePatterns = { "Platter", "Mug", "Goblet", "Bottle", "Cheese", "Fruit", "Takeout", "Snack", "Pie", "Brew" },
        excludePatterns = { "Painting", "Lamp", "Banner", "Fence", "Wreath", "Ship-in", "Lapis" },
        addTag = "food-drink",
    },

    ["weapon-displays"] = {
        displayName = "Weapon Displays",
        icon = "Interface\\Icons\\INV_Sword_04",
        tier = "collection",
        color = { r = 0.60, g = 0.30, b = 0.30 },
        description = "Weapon racks, weapon stands, shield mounts, and martial displays.",
        cover = { 248801 },  -- Stormwind Weapon Rack
        namePatterns = { "Weapon Rack", "Weapon Stand", "Shield Mount", "Sword" },
    },

    ["workshop-craft"] = {
        displayName = "Workshop & Craft",
        icon = "Interface\\Icons\\Trade_BlackSmithing",
        tier = "collection",
        color = { r = 0.60, g = 0.50, b = 0.40 },
        description = "Anvils, forges, workbenches, looms, and profession-themed furniture.",
        cover = { 257419 },  -- Sin'dorei Crafter's Forge
        namePatterns = { "Anvil", "Forge", "Workbench", "Loom", "Grinding" },
        excludePatterns = { "Looming", "Weaponry", "Spear" },
    },

    -- ========================================================================
    -- DECOR & THEMATIC
    -- ========================================================================

    ["signs-plaques"] = {
        displayName = "Signs & Plaques",
        icon = "Interface\\Icons\\INV_Misc_Note_01",
        tier = "collection",
        color = { r = 0.65, g = 0.60, b = 0.50 },
        description = "Signs, plaques, notice boards, and informational displays.",
        cover = { 277925 },  -- Blue Tortollan Signpost
        namePatterns = { "Sign", "Plaque", "Notice" },
        excludePatterns = { "Design", "Insignia", "Signed", "Signal" },
    },

    ["walls-dividers"] = {
        displayName = "Walls & Dividers",
        icon = "Interface\\Icons\\Garrison_Building_Barracks",
        tier = "collection",
        color = { r = 0.50, g = 0.50, b = 0.50 },
        description = "Interior walls, room dividers, partitions, and structural screens.",
        cover = { 249466 },  -- Valarjar Shield Wall
        namePatterns = { "Wall", "Partition", "Divider", "Room Screen" },
        excludePatterns = { "Sconce", "Drape" },
        needTags = { "structural" },
        keepPatterns = { "Shield Wall", "Stone Wall", "Bookcase Wall" },
    },

    ["spooky-macabre"] = {
        displayName = "Spooky & Macabre",
        icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
        tier = "collection",
        color = { r = 0.45, g = 0.55, b = 0.35 },
        description = "Skulls, coffins, bones, skeletons, graves, and eerie decor.",
        cover = { 284502 },  -- Maldraxxi Horned Beast Skull
        namePatterns = { "Skull", "Coffin", "Bone", "Skeleton", "Grave", "Tombstone" },
        excludePatterns = { "Backbone" },
    },

    -- ========================================================================
    -- SPECIAL
    -- ========================================================================

    ["dyeable"] = {
        displayName = "Dyeable Items",
        icon = "Interface\\Icons\\INV_Inscription_Pigment_Bug",
        tier = "collection",
        color = { r = 0.40, g = 0.80, b = 1.00 },
        description = "All decor items that can be customized with dyes at the Dye Studio.",
        cover = { 280635 },  -- Maxwell Stables Saddle
        resolver = "dyeable",
    },

    ["trophies"] = {
        displayName = "Trophies",
        icon = "Interface\\Icons\\Achievement_Boss_Generic",
        tier = "collection",
        color = { r = 1.00, g = 0.78, b = 0.30 },
        description = "Unique-trophy decor and Preyseeker effigies -- the rare trophies earned through hard PVE content (raids, dungeons, prey hunts).",
        cover = { 265950 },  -- Dreamrift Vanquisher's Aureate Trophy
        resolver = "trophies",
    },

    ["neighborhood"] = {
        displayName = "Neighborhood Decor",
        icon = "Interface\\Icons\\Garrison_Building_Barracks",
        tier = "collection",
        color = { r = 0.55, g = 0.80, b = 0.45 },
        description = "Decor sold by vendors in the housing neighborhoods, Founder's Point and Razorwind Shores.",
        cover = { 266240 },  -- Founder's Point Large Garden Cluster
        resolver = "neighborhood",
    },

    -- 12.2 dates every copy (Recently Acquired, from the game); before it, HDG's own
    -- record of first learns. The id stays: saved pins and the Collections order use it.
    ["recently-learned"] = {
        displayName = HDG.Constants.IS_122 and "Recently Acquired" or "Recently Learned",
        icon = "Interface\\Icons\\INV_Misc_Book_09",
        tier = "collection",
        color = { r = 0.9, g = 0.7, b = 0.2 },
        description = HDG.Constants.IS_122 and "The decor you got most recently, newest first."
            or "Decor items recently added to your house chest.",
        cover = { 246871 },  -- Hay-Filled Sturdy Feeding Trough
        resolver = "recently-learned",
    },
}

-- Display order for minicard grid

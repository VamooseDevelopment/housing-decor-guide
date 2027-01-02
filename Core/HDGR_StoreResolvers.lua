-- HDG resolver registrations.

HDG = HDG or {}

-- ===== Resolvers (species A facade-poll + species D markers) ==================
-- Registry: Core/HDGR_Resolvers.lua; taxonomy: Lattice/docs/TICK_REVALIDATION_
-- 2026-06-11.md. Each block mints session.resolvers.<name>.tick and registers
-- the action(s) that signal "the facade's world changed -- re-pull". The
-- facade field is the selector-visible module the sweep cross-checks reads
-- against (scripts/semantic_sweep.lua rule 4c).

-- Bag counts. Data lives in HDG.BagObserver._counts (ADR-003a inside-closure
-- deterministic-module-read carve-out); BagObserver dispatches after each
-- debounced bag scan, passing its own scan counter as the tick value.
HDG.Resolver:Register{ name = "bag", facade = "BagObserver",
    actions = {
        { name = "BAG_INVENTORY_UPDATED",
          bump = function(cur, payload) return payload.tick or (cur + 1) end },
    } }

-- Quest completion. QuestNameResolver:IsComplete (this character) and
-- IsCompleteOnAccount (the warband) read live quest APIs; bumped on QUEST_TURNED_IN
-- so [QUEST] checkmarks repaint live. Method-scoped: the completion facades on the
-- (shared) QuestNameResolver module.
HDG.Resolver:Register{ name = "questStatus",
    facade = { { module = "QuestNameResolver", method = "IsComplete" },
               { module = "QuestNameResolver", method = "IsCompleteOnAccount" } },
    actions = { { name = "QUEST_STATUS_RESOLVED" } } }

-- Quest log contents. QuestNameResolver:IsOnQuest reads the live log; bumped (debounced)
-- on QUEST_ACCEPTED / QUEST_REMOVED for Decor Quests' "In your log".
HDG.Resolver:Register{ name = "questLog",
    facade = { module = "QuestNameResolver", method = "IsOnQuest" },
    actions = { { name = "QUEST_LOG_CHANGED" } } }

-- Quest objectives. QuestNameResolver:IsReadyForTurnIn reads the live log; bumped
-- (debounced) on QUEST_WATCH_UPDATE for the Quest Tracker's "ready to turn in". Its own
-- tick: an objective ticks over and over while you quest, and only the tracker's rows ask
-- (on questLog it re-ran the whole tab each time, review section 5).
HDG.Resolver:Register{ name = "questObjectives",
    facade = { module = "QuestNameResolver", method = "IsReadyForTurnIn" },
    actions = { { name = "QUEST_OBJECTIVES_CHANGED" } } }

-- Quest titles. QuestNameResolver:GetTitle reads the game's quest cache and asks
-- for a cold one; bumped once per batch of arrivals (a long ladder opened cold
-- brings several batches, hence noisy).
HDG.Resolver:Register{ name = "questTitles",
    facade = { { module = "QuestNameResolver", method = "GetTitle" },
               { module = "QuestNameResolver", method = "TitleOf" } },
    actions = { { name = "QUEST_TITLES_RESOLVED", noisy = true } } }

-- The quests the game offers, zone by zone. HDG.QuestOffers asks for them while Decor Quests is
-- open; By Zone's arrive over a few seconds, hence noisy.
HDG.Resolver:Register{ name = "questOffers",
    facade = { { module = "QuestOffers", method = "Of" },
               { module = "QuestOffers", method = "LastSeen" },
               { module = "QuestOffers", method = "IsAnswered" },
               { module = "QuestOffers", method = "IsSettled" } },
    actions = { { name = "QUEST_OFFERS_CHANGED", noisy = true, retainsScroll = true } } }

-- Achievement earned. HDG.AchievementObserver:IsEarned reads the live API;
-- bumped on ACHIEVEMENT_EARNED so [ACH] checkmarks repaint live. Earned state
-- is dynamic per-character; NOT baked at catalog sweep.
HDG.Resolver:Register{ name = "achievementStatus", facade = "AchievementObserver",
    actions = { { name = "ACHIEVEMENT_STATUS_RESOLVED" } } }

-- Reputation progress. HDG.RepObserver:GetProgress reads live faction APIs;
-- bumped (debounced) on UPDATE_FACTION / renown change.
HDG.Resolver:Register{ name = "rep", facade = "RepObserver",
    actions = {
        { name = "REP_PROGRESS_TICK",
          noisy = true },  -- UPDATE_FACTION fires in bursts (debounced, but still chatty)
    } }

-- What the player holds of what a price asks for. HDG.Wallet reads the live money, currency
-- and item counts.
HDG.Resolver:Register{ name = "wallet", facade = "Wallet",
    actions = { { name = "WALLET_CHANGED", noisy = true } } }

-- Requirements answers through the quest, achievement and reputation facades above, so its callers read what they do.
-- questLog too: a quest's flag can land after its turn-in, and leaving the log asks again.
HDG.Resolver:RegisterFacadeReads{
    facade   = { { module = "Requirements", method = "State" },
                 { module = "Requirements", method = "FirstNeed" } },
    requires = { "session.resolvers.rep.tick", "session.resolvers.questStatus.tick",
                 "session.resolvers.questLog.tick", "session.resolvers.achievementStatus.tick" } }

-- Decor-attachable pets. Data lives in HDG.PetObserver's module index, rebuilt
-- from C_PetJournal.GetOwnedPetIDs -- the filter-free enumeration. noisy because
-- PET_JOURNAL_LIST_UPDATE arrives in bursts at login and on every cage/learn;
-- the observer debounces, this just keeps the log quiet about it.
HDG.Resolver:Register{ name = "pets", facade = "PetObserver",
    actions = {
        { name = "PETS_LIST_CHANGED", noisy = true },
        -- Same resolver: the summon state and the pet list are both read through
        -- PetObserver, so one tick covers both. Re-running the row list on a
        -- summon is cheap and keeps a single re-pull signal for the facade.
        { name = "PETS_SUMMONED_CHANGED" },
    } }

-- Housing catalog. Data lives in HDG.HousingCatalogObserver's module index
-- (byItemID + counts, mutated in place by UpsertRow/PatchCounts). The tick
-- VALUE is the observer's sweep generation, stamped by CATALOG_LOAD_COMPLETED;
-- the row-patch signals invalidate the path WITHOUT writing it (bump = false --
-- path invalidation re-runs subscribed selectors; the generation only advances
-- per completed sweep, preserving the pre-registry sweepGeneration semantics).
-- membership: a selector that asks which decor there is and nothing of how many are owned
-- reads itemCount, so a count (ROW_COUNTS_UPDATED: every piece placed, stored or bought)
-- doesn't rebuild it. Every other signal moves both.
HDG.Resolver:Register{ name = "catalog", facade = "HousingCatalogObserver", membership = "session.catalog.itemCount",
    actions = {
        { name = "DECOR_CATALOG_READY",                   bump = false, invalidates = { "session.catalog.itemCount" } },
        -- retainsScroll: a per-row patch re-pushes every grid reading the tick;
        -- resetting them to the top loses the player's place mid-placement.
        { name = "COLLECTION_CATALOG_ROW_ADDED",          bump = false, retainsScroll = true,
          invalidates = { "session.catalog.itemCount" },
          reduce = function(state) state.session.catalog.itemCount = state.session.catalog.itemCount + 1 end },
        { name = "COLLECTION_CATALOG_ROW_COUNTS_UPDATED", bump = false, retainsScroll = true },
        { name = "CATALOG_LOAD_COMPLETED",
          invalidates = { "session.catalog", "session.catalog.refreshPending" },
          bump = function(cur, payload) return payload.generation end,
          reduce = function(state, payload)
              local c = state.session.catalog
              c.status      = "ready"
              c.loadedAt    = payload.loadedAt   -- dispatcher stamps GetTime() before dispatch
              c.itemCount   = payload.itemCount
              c.vendorCount = payload.vendorCount
              -- Clear pending on any successful sweep; without this, refreshPending
              -- stays true and every tab switch triggers a full re-sweep.
              c.refreshPending = false
          end },
    } }

-- Static shipped data (species D -- dependency MARKER, never bumped). The
-- TOC-shipped tables behind HDG.StaticData are IMMUTABLE within a session;
-- selectors declare the read so shipped-data deps flow through read-tracking
-- like any state path (ADR-003c). Reserved for hot-reload / dev-tool override.
-- Recipe acquisition text. ProfessionScanner:GetRecipeSource reads the live
-- (undocumented) C_TradeSkillUI.GetRecipeSourceText and parses it.
--
-- STATIC (species D marker, tick stays 0): the getter is synchronous and answers
-- cold, so the first read already has the answer and nothing arrives later to
-- repaint for. Registering it with a bump action instead meant a dispatch per
-- newly-seen recipe from inside a paint -- the 3.31.0 lag. The marker still
-- exists so selectors declare the dependency and the sweep's facade cross-check
-- keeps working.
HDG.Resolver:RegisterStatic{ name = "recipeSource",
    facade = { module = "ProfessionScanner", method = "GetRecipeSource" } }

HDG.Resolver:RegisterStatic{ name = "staticData", facade = "StaticData" }

-- Prices (the species A+B hybrid, split per TICK_REVALIDATION). A-side: the
-- external TSM/Auctionator facades + which source is preferred -- these
-- actions change what the facade RETURNS without touching price data,
-- so they bump the resolver tick. B-side: the direct-scan caches + owned
-- auctions are account.prices.* STATE -- those actions invalidate their data
-- paths only, and price-consuming selectors declare account.prices (prefix)
-- alongside this tick. Goblin and Mogul compute through PriceSource, so all
-- three modules carry the same contract (mogul.plan once declared the tick
-- alone and kept old prices after HDG's own AH scan).
HDG.Resolver:Register{ name = "prices",
    facade   = { "PriceSource", "Goblin", "Mogul" },
    requires = { "account.prices" },
    actions  = {
        { name = "PRICES_CONFIG_CHANGED" },  -- pure signal; config write rides CONFIG_SET
        { name = "PRICES_SET_PREFERRED_SOURCE", persists = true,
          invalidates = { "account.config.preferredPriceAddon" },
          -- Config write + resolver bump in one pass (two dispatches would
          -- cost two reducer runs). Same dual write as CONFIG_SET: the profile
          -- slot is what a /reload rebuilds the mirror from, so writing the
          -- mirror alone kept the choice only while its default stayed nil.
          reduce = function(state, payload)
              local scope = HDG.ConfigSchema.ScopeBy["preferredPriceAddon"]
              HDG.Config:_GetSourceForScope(scope)["preferredPriceAddon"] = payload.source
              state.account.config.preferredPriceAddon = payload.source
          end },
        { name = "PRICES_ADDONS_AVAILABILITY_CHANGED",
          invalidates = { "session.prices.tsmLoaded", "session.prices.auctionatorLoaded" },
          reduce = function(state, payload)
              local s = state.session.prices
              s.tsmLoaded         = payload.tsm         == true
              s.auctionatorLoaded = payload.auctionator == true
          end },
    } }

-- Item names (dissolved species B): the data is STATE -- the reducer-written
-- session.itemNames.names cache -- so there is no resolver tick; consumers
-- read the data path and ITEM_INFO_RESOLVED invalidates it directly. This
-- contract makes the sweep enforce that read on every ItemNameResolver
-- caller (ResolveName Peeks the cache before re-querying Blizzard).
HDG.Resolver:RegisterFacadeReads{ facade = "ItemNameResolver",
    requires = { "session.itemNames.names" } }

-- NPC names: the same shape -- NPC_NAMES_RESOLVED writes session.npcNames.names and
-- every NPCNameResolver caller reads it.
HDG.Resolver:RegisterFacadeReads{ facade = "NPCNameResolver",
    requires = { "session.npcNames.names" } }

-- Text measures: a wrap count depends on the fonts. The Theme rebuilds them in a
-- subscriber to the CONFIG_SET that changed the scheme or font face, and subscribers run
-- in no set order: a measure keyed on the config could run first, on the old fonts, and
-- keep them. So every TextMeasure caller reads this tick, which the Theme bumps once the
-- new fonts are built (review B7, owner R8 10-29).
HDG.Resolver:Register{ name = "fonts", facade = "TextMeasure",
    actions = { { name = "FONTS_BUILT" } } }

-- HDG.Selectors -- the Mogul view
-- ============================================================================
-- Which half of the view shows, and the plan HDG.Mogul builds. What the Optimizer makes of it
-- is HDGR_Selectors_Optimizer.lua's; Goblin's selectors have files of their own.

HDG = HDG or {}
local Selectors = HDG.Selectors

Selectors:DefineEnum("mogul.isSubView", "session.ui.mogul.subView", { "mogul", "goblin" })

-- Every craft that takes lumber, priced (HDG.Mogul:Scores). Apart from the plan, so a click on a
-- setting asks Auctionator and TSM nothing again.
Selectors:Register("mogul.scores", {
    memoized = true,
    reads = {
        "account.ui.optimizer.viewMode",
        "session.resolvers.prices.tick",
        "account.prices",                        -- PriceSource reads the direct-scan cache: a scan or clear moves no tick
        "account.config.preferredPriceAddon",
        "session.itemNames.names",
    },
    calls = { "recipes.knowledge", "recipes.db" },   -- Mogul:Candidates: the known set, each recipe's reagents
    fn = function(state) return HDG.Mogul:Scores(state.account.ui.optimizer.viewMode) end,
})

-- { rows, totals, shoppingList, candidates, heldLumber, heldMats } (HDG.Mogul:BuildPlan). It asks
-- the bags, so their tick is among its reads.
Selectors:Register("mogul.plan", {
    memoized = true,
    reads = {
        "account.ui.optimizer",
        "account.collection.ownedDecorIDs",
        "session.resolvers.catalog.tick",        -- what is collected (a catalog row's counts, patched after ownedDecorIDs moves)
        "session.resolvers.bag.tick",            -- lumber and reagents held (BagObserver)
        "session.resolvers.prices.tick",
        "account.prices",
    },
    calls = { "mogul.scores" },
    fn = function(state, ctx)
        local o = state.account.ui.optimizer
        local isCounted = state.account.prices.directCacheTime ~= nil   -- exception(nullable): only our own scan counts the listed; none yet, so nothing can be asked of it
        return HDG.Mogul:BuildPlan({
            scores     = Selectors:Call("mogul.scores", state, ctx),
            mode       = o.mode,
            optimizeBy = o.optimizeBy,
            frugal     = o.frugal,
            supplyMode = o.supplyMode, supplyPct = o.supplyPct, supplyCap = o.supplyCap,
            minListed  = o.fewListed and isCounted and HDG.Constants.GOBLIN_STAGE.FEW_LISTED or nil,
        })
    end,
})

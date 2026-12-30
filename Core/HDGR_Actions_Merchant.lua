-- HDG actions: the vendor window: state, wallet, buying.
-- Reducers only; the state they write is built in HDGR_Store.lua.

HDG = HDG or {}

-- ===== Vendor buying (spec docs/HDGR_VENDOR_BUYING_SPEC.md) ==================
-- MerchantObserver builds fresh byItemID tables per dispatch, so the reducer
-- adopts the payload table by reference (no copy needed).
HDG.Actions:Register{ name = "MERCHANT_SET_STATE",
    persists = false, combatUnsafe = false,
    invalidates = { "session.merchant" },
    reduce = function(state, payload)
        local m = state.session.merchant
        local wasOpen = m.open
        m.open     = payload.open == true
        m.byItemID = payload.byItemID or {}   -- exception(boundary): two dispatch shapes -- the close dispatch is {open=false} with no byItemID
        -- The scan and the wallet arrive together so a selector never sees prices
        -- naming a payment the wallet has no balance for. Closing keeps none.
        m.wallet   = payload.wallet or {}     -- exception(boundary): two dispatch shapes -- the close dispatch carries no wallet
        -- A vendor OPENING brings the sidebar back after its X; a rescan of the
        -- same vendor (MERCHANT_UPDATE) is not an opening and leaves it dismissed.
        if m.open and not wasOpen then m.sidebarDismissed = false end
        if not m.open then m.buying = nil end -- vendor gone -> any in-flight queue state is moot
        if m.open ~= wasOpen then m.bought = nil end
    end }

-- The wallet snapshot for the open vendor (MerchantObserver, on money / currency /
-- bag changes). Adopted by reference: the observer builds a fresh table each time.
HDG.Actions:Register{ name = "MERCHANT_WALLET_SET",
    persists = false, combatUnsafe = false,
    invalidates = { "session.merchant.wallet" },
    reduce = function(state, payload)
        state.session.merchant.wallet = payload.wallet
    end }

HDG.Actions:Register{ name = "MERCHANT_SIDEBAR_DISMISS",
    persists = false, combatUnsafe = false,
    invalidates = { "session.merchant.sidebarDismissed" },
    reduce = function(state)
        state.session.merchant.sidebarDismissed = true
    end }

HDG.Actions:Register{ name = "MERCHANT_BUY_PROGRESS",
    persists = false, combatUnsafe = false,
    invalidates = { "session.merchant.buying", "session.merchant.bought" },
    reduce = function(state, payload)
        local m = state.session.merchant
        m.buying = payload.total and { total = payload.total, done = payload.done } or nil
        m.bought = payload.bought   -- exception(nullable): only the end of a whole Buy All has it
    end }

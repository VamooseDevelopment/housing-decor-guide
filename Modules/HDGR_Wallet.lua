-- HDG.Wallet
-- ============================================================================
-- What the player holds of what a price asks for: gold, a currency, an item taken as
-- payment. A cost entry is the catalog's, { currencyID | itemID, amount }, gold being
-- Constants.CURRENCY_GOLD with its amount in whole gold (HDG.Format.CostKey and its
-- siblings read the same shape).
-- Read live; session.resolvers.wallet.tick moves when any of it does while the main window or the
-- Shopping List is open; opening one has every selector it shows look again. A selector that asks Have reads that tick.
-- The merchant's own wallet (HDG.MerchantObserver) holds what the open vendor asks for.

HDG = HDG or {}
HDG.Wallet = HDG.Wallet or {}
local W = HDG.Wallet
local COPPER_PER_GOLD = 10000

function W.Have(cost)
    if cost.itemID then return HDG.BagObserver:GetVendorPaymentCount(cost.itemID) end
    if cost.currencyID == HDG.Constants.CURRENCY_GOLD then return GetMoney() / COPPER_PER_GOLD end
    return HDG.HouseAggregator:CurrencyQuantity(cost.currencyID)
end

local SHOWN_IN = { "mainWindowShown", "shoppingWidgetShown" }

HDG.Modules:Declare({
    name = "Wallet",
    ownsBlizzardNamespaces = {},
    dependencies = { "HouseAggregator", "BagObserver" },
    blizzardEvents = {
        PLAYER_MONEY            = { handler = "OnChanged", debounce = 0.3, requiresWindow = SHOWN_IN },
        CURRENCY_DISPLAY_UPDATE = { handler = "OnChanged", debounce = 0.3, requiresWindow = SHOWN_IN },
        BAG_UPDATE_DELAYED      = { handler = "OnChanged", debounce = 0.3, requiresWindow = SHOWN_IN },
    },
    OnChanged = function() HDG.Store:Dispatch({ type = HDG.Constants.ACTIONS.WALLET_CHANGED }) end,
})

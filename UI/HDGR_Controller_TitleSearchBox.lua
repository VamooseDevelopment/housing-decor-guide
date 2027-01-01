-- The title bar's box and its ?, which HDG.TitleSearchController works. Apart from its results: they are
-- a window of their own, built the first time there is something to show.

HDG = HDG or {}

local BoxController = {}
function BoxController:Wire(rootFrame)
    HDG.TitleSearchController.TakeBox(HDG.UI.W(rootFrame, "chromePanel.search"))
    HDG.TitleSearchController.TakeHelp(HDG.UI.W(rootFrame, "chromePanel.searchHelp"))
end
function BoxController:Refresh() end   -- the box says what was typed in it

HDG.Controllers:Register("titleSearchBox", BoxController)

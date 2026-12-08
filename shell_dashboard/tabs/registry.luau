--!nonstrict
-- Ordered registry of dashboard tabs and lookup indices.

local overviewTab = require("./overview/tab.luau")
local mediaTab = require("./media/tab.luau")
local performanceTab = require("./performance/tab.luau")
local wallpaperTab = require("./wallpaper/tab.luau")

local M = {}

--- Instantiate all tabs with shared context and return ordered + indexed tables.
function M.create(ctx)
  local list = {
    overviewTab.create(ctx),
    mediaTab.create(ctx),
    performanceTab.create(ctx),
    wallpaperTab.create(ctx),
  }

  local byId = {}
  local byShortcut = {}
  local validIds = {}

  for _, tab in ipairs(list) do
    byId[tab.id] = tab
    validIds[tab.id] = true
    if tab.shortcut then
      byShortcut[tab.shortcut] = tab.id
    end
  end

  return {
    list = list,
    byId = byId,
    byShortcut = byShortcut,
    validIds = validIds,
  }
end

return M

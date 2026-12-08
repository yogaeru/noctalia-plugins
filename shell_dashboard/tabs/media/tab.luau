--!nonstrict
-- Media tab descriptor and lifecycle bindings.

local view = require("./view.luau")

local M = {}

--- Construct the Media tab module using shared panel context.
function M.create(ctx)
  return {
    id = "media",
    shortcut = "2",
    labelKey = "tabs.media",
    icon = "playlist",
    activeIcon = "playlist",
    usesGpuMonitoring = false,
    usesBongoMascot = true,

    onEnter = function()
      ctx.media.refreshPlayers()
      ctx.media.refreshVolume()
    end,

    onTick = function(nowMs: number)
      ctx.media.tickMediaTab(nowMs)
    end,

    render = function()
      return view.render(ctx.media, ctx.config.appearance)
    end,
  }
end

return M

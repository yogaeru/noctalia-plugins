--!nonstrict
-- Performance tab descriptor and lifecycle bindings.

local view = require("./view.luau")

local M = {}

--- Construct the Performance tab module using shared panel context.
function M.create(ctx)
  return {
    id = "performance",
    shortcut = "3",
    labelKey = "tabs.performance",
    icon = "gauge",
    activeIcon = "gauge-filled",
    usesGpuMonitoring = true,
    usesBongoMascot = false,

    onEnter = function()
      ctx.system.refreshSnapshot(ctx.config.cfg.disk_path)
    end,

    render = function()
      return view.render(ctx.system, ctx.config.appearance)
    end,
  }
end

return M

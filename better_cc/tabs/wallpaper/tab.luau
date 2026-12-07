--!nonstrict
-- Wallpaper tab descriptor, lifecycle hooks, and keyboard navigation handler.

local stateMod = require("./state.luau")
local view = require("./view.luau")

local M = {}

--- Construct the Wallpaper tab module using shared panel context.
function M.create(ctx)
  local wallState = stateMod.new({
    config = ctx.config,
    system = ctx.system,
    renderIfOpen = ctx.renderIfOpen,
  })

  return {
    id = "wallpaper",
    shortcut = "4",
    labelKey = "tabs.wallpaper",
    icon = "photo",
    activeIcon = "photo-filled",
    usesGpuMonitoring = false,
    usesBongoMascot = false,

    onOpen = function(isActive: boolean)
      if isActive then
        wallState.refresh(true)
      end
    end,

    onEnter = function()
      wallState.onEnter()
    end,

    onTick = function(_nowMs: number)
      wallState.syncLiveStatus()
    end,

    onConfigChanged = function(isActive: boolean)
      if isActive then
        wallState.onConfigChanged()
      end
    end,

    onKey = function(key: string): boolean
      if key == "left" or key == "h" then
        wallState.prev()
        return true
      elseif key == "right" or key == "l" or key == "j" then
        wallState.next()
        return true
      elseif key == "r" then
        wallState.random()
        return true
      elseif key == "return" or key == "enter" or key == "kp_enter" then
        wallState.applyFocused()
        return true
      end
      return false
    end,

    render = function()
      return view.render(wallState, ctx.config.appearance)
    end,
  }
end

return M

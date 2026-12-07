--!nonstrict
-- Overview tab descriptor and lifecycle bindings.

local stateMod = require("./state.luau")
local view = require("./view.luau")

local M = {}

--- Construct the Overview tab module using shared panel context.
function M.create(ctx)
  local overviewState = stateMod.new()

  local actions = {
    onRefreshWeather = function()
      overviewState.refreshWeather(ctx.config.cfg.weather_location, true, ctx.renderIfOpen)
    end,
    onPrevMonth = function()
      overviewState.prevMonth(ctx.renderIfOpen)
    end,
    onNextMonth = function()
      overviewState.nextMonth(ctx.renderIfOpen)
    end,
    onResetMonth = function()
      overviewState.resetMonth(ctx.renderIfOpen)
    end,
    onGoMedia = function()
      ctx.selectTab("media")
    end,
    onGoPerformance = function()
      ctx.selectTab("performance")
    end,
  }

  return {
    id = "overview",
    shortcut = "1",
    labelKey = "tabs.overview",
    icon = "layout-dashboard",
    activeIcon = "layout-dashboard-filled",
    usesGpuMonitoring = false,
    usesBongoMascot = true,

    onOpen = function(_isActive: boolean)
      overviewState.resetToCurrentMonth()
      overviewState.refreshWeather(ctx.config.cfg.weather_location, false, ctx.renderIfOpen)
      overviewState.syncWeather()
      overviewState.refreshClockAndCalendar()
    end,

    onEnter = function()
      overviewState.syncWeather()
      overviewState.refreshClockAndCalendar()
    end,

    onTick = function(_nowMs: number)
      overviewState.syncWeather()
      overviewState.refreshClockAndCalendar()
    end,

    onConfigChanged = function(_isActive: boolean)
      overviewState.refreshWeather(ctx.config.cfg.weather_location, false, ctx.renderIfOpen)
      overviewState.syncWeather()
      overviewState.refreshClockAndCalendar()
    end,

    onRefresh = function()
      overviewState.refreshWeather(ctx.config.cfg.weather_location, true, ctx.renderIfOpen)
      overviewState.syncWeather()
      overviewState.refreshClockAndCalendar()
    end,

    render = function()
      return view.render(overviewState, ctx.system, ctx.media, ctx.config.appearance, actions)
    end,
  }
end

return M

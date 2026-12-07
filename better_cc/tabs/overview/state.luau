--!nonstrict
-- Weather, clock, and monthly calendar state for the Overview tab.

local calendar = require("../../lib/calendar.luau")
local weather = require("../../lib/weather.luau")

local M = {}

--- Create a new Overview tab state store.
function M.new()
  local calYear = tonumber(noctalia.formatTime("%Y")) or 2026
  local calMonth = tonumber(noctalia.formatTime("%m")) or 1
  local calCacheKey = ""
  local calGrid = nil
  local calEvents = {}

  local store = {
    weather = weather.getState(),
    hourText = "00",
    minuteText = "00",
    dateShortText = "",
    calendar = nil,
    calendarEvents = {},
  }

  --- Reset the viewed calendar month back to the current local month.
  function store.resetToCurrentMonth()
    calYear = tonumber(noctalia.formatTime("%Y")) or calYear
    calMonth = tonumber(noctalia.formatTime("%m")) or calMonth
    calCacheKey = ""
  end

  --- Update clock strings and rebuild the calendar grid when the day or month changes.
  function store.refreshClockAndCalendar()
    local nowSec = os.time()
    local tf = noctalia.timeFormat() or ""
    local hourFmt = if tf:find("%I", 1, true) then "%I" else "%H"
    store.hourText = noctalia.formatTime(hourFmt, nowSec)
    store.minuteText = noctalia.formatTime("%M", nowSec)
    local dayName = noctalia.formatTime("%a", nowSec)
    local dayNum = tonumber(noctalia.formatTime("%d", nowSec)) or 1
    store.dateShortText = string.format("%s, %d", dayName, dayNum)

    local todayY = tonumber(noctalia.formatTime("%Y")) or calYear
    local todayM = tonumber(noctalia.formatTime("%m")) or calMonth
    local todayD = dayNum
    local key = string.format("%d-%d|%d-%d-%d", calYear, calMonth, todayY, todayM, todayD)
    if key ~= calCacheKey or not calGrid then
      calCacheKey = key
      calGrid = calendar.buildMonth(calYear, calMonth, todayY, todayM, todayD)
      calEvents = calendar.eventsByDay()
    end
    store.calendar = calGrid
    store.calendarEvents = calEvents
  end

  --- Sync cached weather snapshot into the Overview state.
  function store.syncWeather()
    store.weather = weather.getState()
  end

  --- Trigger an async weather refresh and invoke `onUpdated` once complete.
  function store.refreshWeather(location: string?, force: boolean, onUpdated: (() -> ())?)
    weather.refresh(location or "", force, function()
      store.weather = weather.getState()
      if onUpdated then
        onUpdated()
      end
    end)
  end

  --- Step calendar back by one month.
  function store.prevMonth(onUpdated: (() -> ())?)
    calYear, calMonth = calendar.shiftMonth(calYear, calMonth, -1)
    store.refreshClockAndCalendar()
    if onUpdated then
      onUpdated()
    end
  end

  --- Step calendar forward by one month.
  function store.nextMonth(onUpdated: (() -> ())?)
    calYear, calMonth = calendar.shiftMonth(calYear, calMonth, 1)
    store.refreshClockAndCalendar()
    if onUpdated then
      onUpdated()
    end
  end

  --- Jump calendar back to the current month and notify the caller.
  function store.resetMonth(onUpdated: (() -> ())?)
    calYear = tonumber(noctalia.formatTime("%Y")) or calYear
    calMonth = tonumber(noctalia.formatTime("%m")) or calMonth
    store.refreshClockAndCalendar()
    if onUpdated then
      onUpdated()
    end
  end

  store.refreshClockAndCalendar()

  return store
end

return M

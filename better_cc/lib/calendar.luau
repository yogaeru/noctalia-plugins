--!nonstrict
-- Pure Luau Monday-first monthly calendar builder with Noctalia synced event lookup.

local M = {}

local MONTH_NAMES = {
  "January",
  "February",
  "March",
  "April",
  "May",
  "June",
  "July",
  "August",
  "September",
  "October",
  "November",
  "December",
}

local function isLeapYear(year: number): boolean
  return (year % 4 == 0 and year % 100 ~= 0) or (year % 400 == 0)
end

local DAYS_IN_MONTH = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

function M.daysInMonth(year: number, month: number): number
  if month == 2 and isLeapYear(year) then
    return 29
  end
  return DAYS_IN_MONTH[month] or 30
end

--- Return Monday-first weekday index 1..7 (1 = Monday, 7 = Sunday) using Sakamoto's algorithm.
function M.weekdayMonFirst(year: number, month: number, day: number): number
  local t = { 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 }
  local y = year
  if month < 3 then
    y -= 1
  end
  local sun0 = (y + math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400) + t[month] + day) % 7
  return ((sun0 + 6) % 7) + 1
end

--- Step a (year, month) pair by delta months (-1 or +1).
function M.shiftMonth(year: number, month: number, delta: number): (number, number)
  local total = year * 12 + (month - 1) + delta
  local nextYear = math.floor(total / 12)
  local nextMonth = (total % 12) + 1
  return nextYear, nextMonth
end

--- Build a 6x7 calendar matrix for (year, month) highlighting today.
function M.buildMonth(year: number, month: number, todayYear: number, todayMonth: number, todayDay: number)
  local firstWday = M.weekdayMonFirst(year, month, 1) -- 1..7 (Mon..Sun)
  local prevYear, prevMonth = M.shiftMonth(year, month, -1)
  local nextYear, nextMonth = M.shiftMonth(year, month, 1)
  local prevDays = M.daysInMonth(prevYear, prevMonth)
  local currDays = M.daysInMonth(year, month)

  local rows = {}
  local offset = firstWday - 1
  local cellIdx = 0

  for r = 1, 6 do
    local row = {}
    for c = 1, 7 do
      cellIdx += 1
      local dayNum = cellIdx - offset
      local cellYear = year
      local cellMonth = month
      local inMonth = true

      if dayNum < 1 then
        cellYear = prevYear
        cellMonth = prevMonth
        dayNum = prevDays + dayNum
        inMonth = false
      elseif dayNum > currDays then
        cellYear = nextYear
        cellMonth = nextMonth
        dayNum = dayNum - currDays
        inMonth = false
      end

      local dateKey = string.format("%04d-%02d-%02d", cellYear, cellMonth, dayNum)
      local isToday = (cellYear == todayYear and cellMonth == todayMonth and dayNum == todayDay)

      table.insert(row, {
        day = dayNum,
        month = cellMonth,
        year = cellYear,
        inMonth = inMonth,
        isToday = isToday,
        key = dateKey,
      })
    end
    table.insert(rows, row)
  end

  return {
    year = year,
    month = month,
    monthLabel = string.format("%s %d", MONTH_NAMES[month] or "", year),
    rows = rows,
  }
end

--- Index synced Noctalia calendar events by `"YYYY-MM-DD"` date key.
function M.eventsByDay(): { [string]: { string } }
  local events = noctalia.calendarEvents()
  local byDay = {}
  if events == nil then
    return byDay
  end

  local timeFmt = noctalia.timeFormat()
  for _, ev in ipairs(events) do
    local startSec = math.floor((ev.startMs or 0) / 1000)
    local dateKey = noctalia.formatTime("%Y-%m-%d", startSec)
    if dateKey and dateKey ~= "" then
      local list = byDay[dateKey]
      if not list then
        list = {}
        byDay[dateKey] = list
      end
      local line
      if ev.allDay then
        line = ev.title
      else
        local when = noctalia.formatTime(timeFmt, startSec)
        line = string.format("%s  %s", when, ev.title)
      end
      if #list < 5 then
        table.insert(list, line)
      end
    end
  end

  return byDay
end

return M

--!nonstrict
-- Declarative UI view for the Overview bento dashboard tab.

local svg = require("../../lib/svg.luau")
local system = require("../../lib/system.luau")
local primitives = require("../../ui/primitives.luau")

local M = {}

local WEEKDAYS = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }

local function buildWeatherCard(overviewState, appearance, actions)
  local w = overviewState.weather
  local tipLines = {}
  if w.locationLabel and w.locationLabel ~= "" then
    table.insert(tipLines, w.locationLabel)
  end
  if w.feelsLike then
    table.insert(tipLines, "Feels like " .. w.feelsLike)
  end
  if w.humidity then
    table.insert(tipLines, "Humidity " .. w.humidity)
  end
  if w.windSpeed then
    table.insert(tipLines, "Wind " .. w.windSpeed)
  end
  table.insert(tipLines, "Click to refresh")

  return ui.row(
    primitives.cardFrame(appearance, {
      width = 212,
      flexGrow = 0,
      paddingH = 16,
      paddingV = 14,
      gap = 12,
      align = "center",
      justify = "center",
      tooltip = table.concat(tipLines, " · "),
      onClick = actions.onRefreshWeather,
    }),
    {
      ui.glyph({
        name = w.glyph or "sun",
        size = 46,
        color = "primary",
      }),
      ui.column({
        flexGrow = 1,
        align = "center",
        justify = "center",
        gap = 2,
      }, {
        ui.label({
          text = w.tempText or "--°C",
          fontSize = 28,
          fontWeight = "bold",
          color = "primary",
          maxLines = 1,
        }),
        ui.label({
          text = w.condition or "",
          fontSize = 13,
          fontWeight = "medium",
          color = "on_surface_variant",
          maxLines = 1,
          textAlign = "center",
        }),
      }),
    }
  )
end

local function infoLine(glyphName: string, glyphColor: string, valueText: string)
  return ui.row({
    align = "center",
    gap = 8,
  }, {
    ui.glyph({ name = glyphName, size = 16, color = glyphColor }),
    ui.label({
      text = ":  " .. valueText,
      fontSize = 14,
      color = "on_surface",
      maxLines = 1,
      flexGrow = 1,
    }),
  })
end

local function buildProfileCard(systemStore, appearance)
  local avatarRadius = if appearance.circularAvatar == true then 36 else primitives.scaledRadius(appearance, 12)
  local avatarNode
  if systemStore.avatarPath then
    avatarNode = ui.image({
      path = systemStore.avatarPath,
      width = 72,
      height = 72,
      radius = avatarRadius,
      fit = "cover",
      border = "primary/0.45",
      borderWidth = 2,
    })
  else
    avatarNode = ui.column({
      width = 72,
      height = 72,
      radius = avatarRadius,
      fill = "surface_container_high",
      border = "primary/0.45",
      borderWidth = 2,
      align = "center",
      justify = "center",
    }, {
      ui.glyph({ name = "user", size = 32, color = "primary" }),
    })
  end

  return ui.row(
    primitives.cardFrame(appearance, {
      flexGrow = 1,
      paddingH = 18,
      paddingV = 14,
      gap = 16,
      align = "center",
    }),
    {
      avatarNode,
      ui.column({
        flexGrow = 1,
        justify = "center",
        gap = 6,
      }, {
        infoLine(systemStore.distroIcon or "terminal-2", "primary", systemStore.distroName or "Linux"),
        infoLine("layers-intersect", "secondary", systemStore.compositorName or "Wayland"),
        infoLine("clock", "tertiary", systemStore.uptimeText or "up 0 minutes"),
      }),
    }
  )
end

local function buildClockCard(overviewState, appearance)
  return ui.column(
    primitives.cardFrame(appearance, {
      width = 96,
      flexGrow = 0,
      padding = 12,
      align = "center",
      justify = "center",
      gap = 6,
    }),
    {
      ui.label({
        text = overviewState.hourText or "00",
        fontSize = 36,
        fontWeight = "semibold",
        color = "primary",
        baseline = "textFixedHeight",
      }),
      ui.glyph({ name = "dots", size = 18, color = "primary" }),
      ui.label({
        text = overviewState.minuteText or "00",
        fontSize = 36,
        fontWeight = "semibold",
        color = "primary",
        baseline = "textFixedHeight",
      }),
      ui.spacer({ height = 8 }),
      ui.label({
        text = overviewState.dateShortText or "",
        fontSize = 13,
        fontWeight = "medium",
        color = "tertiary",
        maxLines = 1,
      }),
    }
  )
end

local function buildCalendarCard(overviewState, appearance, actions)
  local cal = overviewState.calendar
  local eventsMap = overviewState.calendarEvents or {}

  local weekdayCells = {}
  for _, name in ipairs(WEEKDAYS) do
    table.insert(
      weekdayCells,
      ui.column({ flexGrow = 1, align = "center" }, {
        ui.label({
          text = name,
          fontSize = 12,
          fontWeight = "bold",
          color = "on_surface_variant",
          textAlign = "center",
          maxLines = 1,
        }),
      })
    )
  end

  local gridRows = {
    ui.row({ align = "center", justify = "space_between", gap = 4 }, {
      ui.button({
        glyph = "chevron-left",
        glyphSize = 15,
        variant = "ghost",
        width = 28,
        height = 26,
        tooltip = "Previous month",
        onClick = actions.onPrevMonth,
      }),
      ui.column({
        flexGrow = 1,
        align = "center",
        onClick = actions.onResetMonth,
        tooltip = "Jump to current month",
      }, {
        ui.label({
          text = cal.monthLabel,
          fontSize = 14,
          fontWeight = "semibold",
          color = "on_surface",
          textAlign = "center",
        }),
      }),
      ui.button({
        glyph = "chevron-right",
        glyphSize = 15,
        variant = "ghost",
        width = 28,
        height = 26,
        tooltip = "Next month",
        onClick = actions.onNextMonth,
      }),
    }),
    ui.row({ align = "center" }, weekdayCells),
  }

  for rIdx, week in ipairs(cal.rows) do
    local cells = {}
    for cIdx, cell in ipairs(week) do
      local dayEvents = eventsMap[cell.key]
      local hasEvents = (dayEvents ~= nil and #dayEvents > 0)
      local tip = hasEvents and table.concat(dayEvents, "\n") or nil

      local dayNode
      if cell.isToday then
        dayNode = ui.column({
          width = 28,
          height = 26,
          radius = primitives.scaledRadius(appearance, 8, 13),
          fill = "primary",
          align = "center",
          justify = "center",
          tooltip = tip,
        }, {
          ui.label({
            text = tostring(cell.day),
            fontSize = 13,
            fontWeight = "bold",
            color = "on_primary",
            textAlign = "center",
          }),
        })
      elseif hasEvents then
        dayNode = ui.column({
          width = 28,
          height = 26,
          radius = primitives.scaledRadius(appearance, 8, 13),
          fill = "secondary_container",
          border = "primary/0.45",
          borderWidth = 1,
          align = "center",
          justify = "center",
          tooltip = tip,
        }, {
          ui.label({
            text = tostring(cell.day),
            fontSize = 13,
            fontWeight = "semibold",
            color = "on_secondary_container",
            textAlign = "center",
          }),
        })
      else
        dayNode = ui.label({
          text = tostring(cell.day),
          fontSize = 13,
          fontWeight = "medium",
          color = cell.inMonth and "on_surface" or "on_surface_variant/0.45",
          textAlign = "center",
        })
      end

      table.insert(
        cells,
        ui.column({
          key = string.format("cal-%d-%d", rIdx, cIdx),
          flexGrow = 1,
          height = 26,
          align = "center",
          justify = "center",
        }, { dayNode })
      )
    end
    table.insert(gridRows, ui.row({ flexGrow = 1, align = "center" }, cells))
  end

  return ui.column(
    primitives.cardFrame(appearance, {
      flexGrow = 1,
      paddingH = 14,
      paddingV = 12,
      gap = 2,
    }),
    gridRows
  )
end

local function buildVerticalMeter(frac: number, color: string, glyph: string, tip: string, barRadius: number)
  local trackH = 220
  local fillH = math.max(8, math.floor(math.clamp(frac or 0, 0, 1) * trackH + 0.5))

  return ui.column({
    flexGrow = 1,
    align = "center",
    justify = "end",
    gap = 8,
    tooltip = tip,
  }, {
    ui.column({
      width = 10,
      height = trackH,
      radius = barRadius,
      fill = "surface_container_highest",
      justify = "end",
      align = "stretch",
    }, {
      ui.box({
        height = fillH,
        radius = barRadius,
        fill = color,
      }),
    }),
    ui.glyph({ name = glyph, size = 16, color = color }),
  })
end

local function buildResourceBarsCard(systemStore, appearance, actions)
  local s = systemStore.sys
  local cpuTip = string.format("CPU: %s", s.cpuUsage and string.format("%.0f%%", s.cpuUsage) or "N/A")
  local ramTip = string.format("RAM: %s / %s", system.formatGiB(s.ramUsedMb), system.formatGiB(s.ramTotalMb))
  local diskTip =
    string.format("Disk (%s): %s", s.diskPath or "/", s.diskUsage and string.format("%.0f%%", s.diskUsage) or "N/A")
  local barRadius = primitives.scaledRadius(appearance, 5, 5)

  return ui.row(
    primitives.cardFrame(appearance, {
      width = 104,
      flexGrow = 0,
      paddingH = 14,
      paddingV = 16,
      gap = 12,
      align = "center",
      justify = "center",
      tooltip = "Open Performance tab",
      onClick = actions.onGoPerformance,
    }),
    {
      buildVerticalMeter(primitives.pct(s.cpuUsage), "primary", "cpu", cpuTip, barRadius),
      buildVerticalMeter(primitives.pct(s.ramUsage), "secondary", "server", ramTip, barRadius),
      buildVerticalMeter(primitives.pct(s.diskUsage), "tertiary", "database", diskTip, barRadius),
    }
  )
end

local function buildArtCircle(
  artPath: string?,
  size: number,
  iconSize: number,
  translateY: number,
  onClick,
  tooltip: string?
)
  local half = math.floor(size / 2)
  if artPath then
    return ui.image({
      path = artPath,
      width = size,
      height = size,
      radius = half,
      fit = "cover",
      border = "outline_variant/0.4",
      borderWidth = 1,
      translateY = translateY,
      onClick = onClick,
      tooltip = tooltip,
    })
  end

  return ui.column({
    width = size,
    height = size,
    radius = half,
    fill = "surface_container_high",
    border = "outline_variant/0.5",
    borderWidth = 1,
    align = "center",
    justify = "center",
    translateY = translateY,
    onClick = onClick,
    tooltip = tooltip,
  }, {
    ui.glyph({ name = "music", size = iconSize, color = "primary" }),
  })
end

local function buildMediaCard(mediaStore, appearance, actions)
  local m = mediaStore.snapshot
  local ringSize = 136
  local artSize = 112
  local ringPath = svg.mediaProgressRing(m.progress, ringSize)
  local showCat = appearance.showMascot == true
  local catPath = if showCat then svg.bongoCat(mediaStore.bongoPose, 150, 88) else nil

  local ringVisual
  if ringPath then
    ringVisual = ui.image({
      path = ringPath,
      width = ringSize,
      height = ringSize,
      fit = "contain",
    })
  else
    ringVisual = ui.box({
      width = ringSize,
      height = ringSize,
      radius = math.floor(ringSize / 2),
      border = "surface_container_highest",
      borderWidth = 4,
    })
  end

  local artComposite = ui.column({
    width = ringSize,
    align = "center",
  }, {
    ringVisual,
    ui.column({
      height = 1,
      width = ringSize,
      align = "center",
      justify = "start",
    }, {
      buildArtCircle(
        mediaStore.artPath,
        artSize,
        36,
        -math.floor((ringSize + artSize) / 2),
        actions.onGoMedia,
        "Open Media tab"
      ),
    }),
  })

  local children = {
    artComposite,
    ui.column({
      align = "center",
      gap = 2,
      paddingH = 4,
    }, {
      ui.label({
        text = m.title,
        fontSize = 15,
        fontWeight = "semibold",
        color = "primary",
        maxLines = 1,
        maxWidth = 224,
        textAlign = "center",
      }),
      ui.label({
        text = (m.album ~= "" and m.album) or (m.hasPlayer and m.identity or noctalia.tr("overview.no_artist")),
        fontSize = 13,
        color = "on_surface",
        maxLines = 1,
        maxWidth = 224,
        textAlign = "center",
      }),
      ui.label({
        text = m.artist ~= "" and m.artist or " ",
        fontSize = 12,
        color = "on_surface_variant",
        maxLines = 1,
        maxWidth = 224,
        textAlign = "center",
      }),
    }),
    ui.row({
      align = "center",
      justify = "center",
      gap = 12,
    }, {
      ui.button({
        glyph = "player-skip-back-filled",
        glyphSize = 17,
        variant = "ghost",
        controlSize = "sm",
        width = 34,
        height = 32,
        enabled = m.hasPlayer,
        onClick = mediaStore.prevTrack,
      }),
      ui.button({
        glyph = m.isPlaying and "player-pause-filled" or "player-play-filled",
        glyphSize = 19,
        variant = "ghost",
        controlSize = "sm",
        width = 38,
        height = 32,
        enabled = m.hasPlayer,
        onClick = mediaStore.togglePlay,
      }),
      ui.button({
        glyph = "player-skip-forward-filled",
        glyphSize = 17,
        variant = "ghost",
        controlSize = "sm",
        width = 34,
        height = 32,
        enabled = m.hasPlayer,
        onClick = mediaStore.nextTrack,
      }),
    }),
  }

  if catPath then
    table.insert(
      children,
      ui.image({
        path = catPath,
        width = 150,
        height = 88,
        fit = "contain",
      })
    )
  end

  return ui.column(
    primitives.cardFrame(appearance, {
      key = "ov-media",
      width = 252,
      flexGrow = 0,
      paddingH = 14,
      paddingV = 12,
      align = "center",
      justify = showCat and "space_between" or "center",
      gap = showCat and 4 or 10,
    }),
    children
  )
end

--- Render the Overview/Home bento grid dashboard.
function M.render(overviewState, systemStore, mediaStore, appearance, actions)
  return ui.row({
    key = "tab-view-overview",
    flexGrow = 1,
    gap = 12,
    align = "stretch",
  }, {
    ui.column({
      key = "ov-left",
      flexGrow = 1,
      gap = 12,
    }, {
      ui.row({
        height = 116,
        gap = 12,
        align = "stretch",
      }, {
        buildWeatherCard(overviewState, appearance, actions),
        buildProfileCard(systemStore, appearance),
      }),
      ui.row({
        flexGrow = 1,
        gap = 12,
        align = "stretch",
      }, {
        buildClockCard(overviewState, appearance),
        buildCalendarCard(overviewState, appearance, actions),
        buildResourceBarsCard(systemStore, appearance, actions),
      }),
    }),
    buildMediaCard(mediaStore, appearance, actions),
  })
end

return M

--!nonstrict
-- Declarative UI view for the Performance telemetry and hardware info tab.

local svg = require("../../lib/svg.luau")
local system = require("../../lib/system.luau")
local primitives = require("../../ui/primitives.luau")

local M = {}

local function perfLine(glyph: string, text: string)
  return ui.row({
    align = "center",
    gap = 8,
  }, {
    ui.glyph({ name = glyph, size = 15, color = "on_surface_variant" }),
    ui.label({
      text = text,
      fontSize = 13,
      color = "on_surface",
      maxLines = 1,
      maxWidth = 385,
      flexGrow = 1,
    }),
  })
end

local function buildGaugesRow(s)
  local na = noctalia.tr("performance.na")

  -- 1. GPU Gauge (top-left)
  local gpuTempText = s.gpuTemp and string.format("%.0f°C", s.gpuTemp) or na
  local gpuUsageText = s.gpuUsage and string.format("%.0f%%", s.gpuUsage) or na
  local gpuSvg = svg.dualGauge("gpu", {
    width = 216,
    height = 194,
    cx = 96,
    cy = 96,
    radius = 74,
    strokeWidth = 10,
    topFrac = primitives.pct(s.gpuUsage),
    bottomFrac = primitives.tempFrac(s.gpuTemp),
    topRole = "tertiary",
    bottomRole = "primary",
    centerValue = gpuTempText,
    centerLabel = noctalia.tr("performance.gpu_temp"),
    cornerValue = gpuUsageText,
    cornerLabel = noctalia.tr("performance.usage"),
    centerValueSize = 28,
    centerLabelSize = 12,
    cornerValueSize = 15,
    cornerLabelSize = 11,
  })

  local vramSub = (s.vramUsedBytes and s.vramTotalBytes)
      and string.format(
        "VRAM %s / %s GiB",
        system.formatGiBNum((s.vramUsedBytes or 0) / (1024 * 1024)),
        system.formatGiBNum((s.vramTotalBytes or 0) / (1024 * 1024))
      )
    or "GPU"
  local gpuTip = string.format(
    "GPU Temp: %s · Usage: %s · VRAM: %s / %s",
    gpuTempText,
    gpuUsageText,
    system.formatBytesGiB(s.vramUsedBytes),
    system.formatBytesGiB(s.vramTotalBytes)
  )

  -- 2. CPU Hero Gauge (top-center)
  local cpuTempText = s.cpuTemp and string.format("%.0f°C", s.cpuTemp) or na
  local cpuUsageText = s.cpuUsage and string.format("%.0f%%", s.cpuUsage) or na
  local cpuSvg = svg.dualGauge("cpu", {
    width = 240,
    height = 204,
    cx = 108,
    cy = 102,
    radius = 82,
    strokeWidth = 11,
    topFrac = primitives.pct(s.cpuUsage),
    bottomFrac = primitives.tempFrac(s.cpuTemp),
    topRole = "tertiary",
    bottomRole = "primary",
    centerValue = cpuTempText,
    centerLabel = noctalia.tr("performance.cpu_temp"),
    cornerValue = cpuUsageText,
    cornerLabel = noctalia.tr("performance.usage"),
    centerValueSize = 32,
    centerLabelSize = 13,
    cornerValueSize = 16,
    cornerLabelSize = 11,
  })

  local cpuSubParts = {}
  if s.cpuFreqMhz then
    table.insert(cpuSubParts, string.format("%.2f GHz", s.cpuFreqMhz / 1000))
  end
  if s.loadAvg and s.loadAvg[1] then
    table.insert(cpuSubParts, string.format("Load %.2f", s.loadAvg[1]))
  end
  local cpuSub = #cpuSubParts > 0 and table.concat(cpuSubParts, " · ") or "CPU"
  local cpuTip = string.format("CPU Temp: %s · Usage: %s · %s", cpuTempText, cpuUsageText, cpuSub)

  -- 3. Memory & Storage Gauge (top-right)
  local memText = system.formatGiB(s.ramUsedMb)
  local diskCompactText = system.formatBytesGBCompact(s.diskUsedBytes)
  local memSvg = svg.dualGauge("mem", {
    width = 216,
    height = 194,
    cx = 96,
    cy = 96,
    radius = 74,
    strokeWidth = 10,
    topFrac = primitives.pct(s.ramUsage),
    bottomFrac = primitives.pct(s.diskUsage),
    topRole = "secondary",
    bottomRole = "primary",
    centerValue = memText,
    centerLabel = noctalia.tr("performance.memory"),
    cornerValue = diskCompactText,
    cornerLabel = noctalia.tr("performance.storage"),
    centerValueSize = 27,
    centerLabelSize = 12,
    cornerValueSize = 15,
    cornerLabelSize = 11,
  })

  local memSub = (s.ramUsedMb and s.ramTotalMb and s.ramUsage)
      and string.format(
        "%s / %s GiB · %.0f%%",
        system.formatGiBNum(s.ramUsedMb),
        system.formatGiBNum(s.ramTotalMb),
        s.ramUsage
      )
    or "Memory"
  local memTip = string.format(
    "RAM: %s · Swap: %s / %s · Root (%s): %s / %s GB (%.0f%%)",
    memSub,
    system.formatGiB(s.swapUsedMb),
    system.formatGiB(s.swapTotalMb),
    s.diskPath or "/",
    system.formatBytesGBNum(s.diskUsedBytes),
    system.formatBytesGBNum(s.diskTotalBytes),
    s.diskUsage or 0
  )

  return ui.row({
    key = "perf-gauges-row",
    height = 228,
    align = "center",
    justify = "center",
    gap = 28,
  }, {
    ui.column({ key = "perf-gpu", flexGrow = 0, align = "center", justify = "center", gap = 2, tooltip = gpuTip }, {
      gpuSvg and ui.image({ path = gpuSvg, width = 216, height = 194, fit = "contain" })
        or ui.label({ text = "GPU: " .. gpuTempText }),
      ui.label({
        text = vramSub,
        fontSize = 12,
        fontWeight = "medium",
        color = "on_surface_variant",
        maxLines = 1,
      }),
    }),
    ui.column({ key = "perf-cpu", flexGrow = 0, align = "center", justify = "center", gap = 2, tooltip = cpuTip }, {
      cpuSvg and ui.image({ path = cpuSvg, width = 240, height = 204, fit = "contain" })
        or ui.label({ text = "CPU: " .. cpuTempText }),
      ui.label({
        text = cpuSub,
        fontSize = 12,
        fontWeight = "medium",
        color = "on_surface_variant",
        maxLines = 1,
      }),
    }),
    ui.column({ key = "perf-mem", flexGrow = 0, align = "center", justify = "center", gap = 2, tooltip = memTip }, {
      memSvg and ui.image({ path = memSvg, width = 216, height = 194, fit = "contain" })
        or ui.label({ text = "RAM: " .. memText }),
      ui.label({
        text = memSub,
        fontSize = 12,
        fontWeight = "medium",
        color = "on_surface_variant",
        maxLines = 1,
      }),
    }),
  })
end

local function buildSystemCard(systemStore, appearance)
  local s = systemStore.sys
  local hw = systemStore.hw or {}

  local sysLines = {
    ui.label({
      text = noctalia.tr("performance.system"),
      fontSize = 14,
      fontWeight = "bold",
      color = "primary",
    }),
  }
  if hw.cpuModel and hw.cpuModel ~= "" then
    table.insert(sysLines, perfLine("gauge", hw.cpuModel))
  end
  if hw.gpuModel and hw.gpuModel ~= "" then
    table.insert(sysLines, perfLine("device-desktop", hw.gpuModel))
  end
  local osText = (hw.kernel and hw.kernel ~= "")
      and string.format("%s · %s", systemStore.distroName or "Linux", hw.kernel)
    or (systemStore.distroName or "Linux")
  table.insert(sysLines, perfLine(systemStore.distroIcon or "terminal-2", osText))

  local upStr = systemStore.uptimeText or "up 0 minutes"
  local upDisplay = upStr:sub(1, 1):upper() .. upStr:sub(2)
  table.insert(
    sysLines,
    perfLine("app-window", string.format("%s · %s", systemStore.compositorName or "Wayland", upDisplay))
  )

  if s.loadAvg and #s.loadAvg >= 3 then
    table.insert(
      sysLines,
      perfLine("activity", string.format("Load: %.2f / %.2f / %.2f", s.loadAvg[1], s.loadAvg[2], s.loadAvg[3]))
    )
  end

  return ui.column(
    primitives.cardFrame(appearance, {
      key = "perf-sys-card",
      flexGrow = 1,
      paddingH = 16,
      paddingV = 12,
      gap = 6,
      justify = "center",
    }),
    sysLines
  )
end

local function buildNetworkStorageCard(s, appearance)
  local resLines = {
    ui.label({
      text = noctalia.tr("performance.network_storage"),
      fontSize = 14,
      fontWeight = "bold",
      color = "primary",
    }),
    ui.row({
      align = "center",
      justify = "space_between",
      gap = 8,
    }, {
      ui.row({ align = "center", gap = 8 }, {
        ui.glyph({ name = "world", size = 15, color = "on_surface_variant" }),
        ui.label({ text = noctalia.tr("performance.network"), fontSize = 13, color = "on_surface_variant" }),
      }),
      ui.row({ align = "center", gap = 12 }, {
        ui.row({ align = "center", gap = 4 }, {
          ui.glyph({ name = "arrow-down", size = 14, color = "tertiary" }),
          ui.label({
            text = system.formatRate(s.netRxBytesPerSec),
            fontSize = 13,
            fontWeight = "medium",
            color = "tertiary",
          }),
        }),
        ui.row({ align = "center", gap = 4 }, {
          ui.glyph({ name = "arrow-up", size = 14, color = "secondary" }),
          ui.label({
            text = system.formatRate(s.netTxBytesPerSec),
            fontSize = 13,
            fontWeight = "medium",
            color = "secondary",
          }),
        }),
      }),
    }),
  }

  local hasSwap = (s.swapTotalMb or 0) > 0
  if hasSwap then
    table.insert(
      resLines,
      ui.row({
        align = "center",
        justify = "space_between",
        gap = 8,
      }, {
        ui.row({ align = "center", gap = 8 }, {
          ui.glyph({ name = "arrows-exchange", size = 15, color = "on_surface_variant" }),
          ui.label({ text = noctalia.tr("performance.swap"), fontSize = 13, color = "on_surface_variant" }),
        }),
        ui.label({
          text = string.format(
            "%s / %s GiB",
            system.formatGiBNum(s.swapUsedMb or 0),
            system.formatGiBNum(s.swapTotalMb)
          ),
          fontSize = 13,
          fontWeight = "medium",
          color = "on_surface",
          maxLines = 1,
        }),
      })
    )
  end

  local maxDisks = hasSwap and 3 or 4
  for idx, d in ipairs(s.disks or {}) do
    if idx > maxDisks then
      break
    end
    local dText = string.format(
      "%s / %s GB (%.0f%%)",
      system.formatBytesGBNum(d.usedBytes),
      system.formatBytesGBNum(d.totalBytes),
      d.usagePercent or 0
    )
    table.insert(
      resLines,
      ui.row({
        align = "center",
        justify = "space_between",
        gap = 8,
      }, {
        ui.row({ align = "center", gap = 8, flexGrow = 1 }, {
          ui.glyph({ name = "database", size = 15, color = "on_surface_variant" }),
          ui.label({
            text = d.path,
            fontSize = 13,
            color = "on_surface_variant",
            maxLines = 1,
            maxWidth = 175,
          }),
        }),
        ui.label({ text = dText, fontSize = 13, fontWeight = "medium", color = "on_surface", maxLines = 1 }),
      })
    )
  end

  return ui.column(
    primitives.cardFrame(appearance, {
      key = "perf-res-card",
      flexGrow = 1,
      paddingH = 16,
      paddingV = 12,
      gap = 6,
      justify = "center",
    }),
    resLines
  )
end

--- Render the Performance tab with dual-arc gauges above System and Network/Storage cards.
function M.render(systemStore, appearance)
  local s = systemStore.sys
  local gaugesRow = buildGaugesRow(s)
  local infoRow = ui.row({
    key = "perf-info-row",
    flexGrow = 1,
    gap = 12,
    align = "stretch",
  }, {
    buildSystemCard(systemStore, appearance),
    buildNetworkStorageCard(s, appearance),
  })

  return ui.column({
    key = "tab-view-performance",
    flexGrow = 1,
    gap = 10,
  }, {
    gaugesRow,
    infoRow,
  })
end

return M

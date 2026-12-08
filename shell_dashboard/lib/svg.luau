--!nonstrict
-- Dynamic SVG generation and monotonic file cache using Noctalia's active palette.

local M = {}

local function xmlEscape(text: string): string
  local s = tostring(text or "")
  s = s:gsub("&", "&amp;")
  s = s:gsub("<", "&lt;")
  s = s:gsub(">", "&gt;")
  s = s:gsub('"', "&quot;")
  s = s:gsub("'", "&apos;")
  return s
end

local function paletteHex(role: string): string
  return noctalia.getColor(role) or "currentColor"
end

local cache = {}
local seq = math.floor(noctalia.nowMs())
local svgDirReady = false
local svgDirPath = nil

local function ensureSvgDir()
  if svgDirReady and svgDirPath then
    return svgDirPath
  end
  local base = noctalia.pluginDataDir()
  if not base then
    return nil
  end
  local dir = base .. "/svg"
  local ok = noctalia.mkdirAll(dir)
  if not ok then
    return nil
  end
  local entries = noctalia.listDir(dir)
  if entries then
    for _, fname in ipairs(entries) do
      if type(fname) == "string" and string.sub(fname, -4) == ".svg" then
        noctalia.removeFile(dir .. "/" .. fname)
      end
    end
  end
  svgDirPath = dir
  svgDirReady = true
  return dir
end

-- Write each distinct SVG render to a monotonically versioned filename so Noctalia's
-- texture cache picks up updates cleanly while keeping one prior file for async decode.
local function writeCachedSvg(name: string, key: string, markup: string): string?
  local entry = cache[name]
  if entry and entry.key == key and noctalia.fileExists(entry.path) then
    return entry.path
  end

  local dir = ensureSvgDir()
  if not dir then
    return nil
  end

  seq = seq + 1
  local path = string.format("%s/%s_%d.svg", dir, name, seq)
  local ok = noctalia.writeFile(path, markup)
  if not ok then
    return entry and entry.path or nil
  end

  local prevPath = entry and entry.path or nil
  if entry and entry.prevPath and entry.prevPath ~= path then
    noctalia.removeFile(entry.prevPath)
  end

  cache[name] = {
    key = key,
    path = path,
    prevPath = prevPath,
  }
  return path
end

local function fmt(v: number): string
  return string.format("%.2f", v)
end

-- Sweep an arc clockwise from startDeg by spanDeg (SVG coords: 0 deg = 3 o'clock, +90 = 6 o'clock).
local function arcPath(cx: number, cy: number, r: number, startDeg: number, spanDeg: number): string
  local clamped = math.clamp(spanDeg, 0.1, 359.8)
  local a1 = math.rad(startDeg)
  local a2 = math.rad(startDeg + clamped)
  local x1 = cx + r * math.cos(a1)
  local y1 = cy + r * math.sin(a1)
  local x2 = cx + r * math.cos(a2)
  local y2 = cy + r * math.sin(a2)
  local large = if clamped > 180 then 1 else 0
  return string.format("M %s %s A %s %s 0 %d 1 %s %s", fmt(x1), fmt(y1), fmt(r), fmt(r), large, fmt(x2), fmt(y2))
end

--- Render a circular progress ring with a tip indicator dot for the Overview media card.
function M.mediaProgressRing(progress: number, size: number): string?
  local s = math.floor(size or 136)
  local frac = math.clamp(tonumber(progress) or 0, 0, 1)
  local sw = 4
  local r = (s - 12) / 2
  local cx = s / 2
  local cy = s / 2

  -- Start at 9 o'clock (180 deg) matching the reference media ring.
  local startDeg = 180
  local spanDeg = frac * 360
  local tipRad = math.rad(startDeg + spanDeg)
  local tx = cx + r * math.cos(tipRad)
  local ty = cy + r * math.sin(tipRad)

  local trackColor = paletteHex("surface_container_highest")
  local fillColor = paletteHex("primary")
  local quantized = math.floor(frac * 360 + 0.5)
  local key = string.format("%d|%d|%s|%s", s, quantized, trackColor, fillColor)

  local parts = {
    string.format('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">', s, s, s, s),
    string.format(
      '<circle cx="%s" cy="%s" r="%s" fill="none" stroke="%s" stroke-width="%d" stroke-opacity="0.75"/>',
      fmt(cx),
      fmt(cy),
      fmt(r),
      trackColor,
      sw
    ),
  }

  if frac >= 0.996 then
    table.insert(
      parts,
      string.format(
        '<circle cx="%s" cy="%s" r="%s" fill="none" stroke="%s" stroke-width="%d"/>',
        fmt(cx),
        fmt(cy),
        fmt(r),
        fillColor,
        sw
      )
    )
  elseif frac > 0.005 then
    table.insert(
      parts,
      string.format(
        '<path d="%s" fill="none" stroke="%s" stroke-width="%d" stroke-linecap="round"/>',
        arcPath(cx, cy, r, startDeg, spanDeg),
        fillColor,
        sw
      )
    )
  end

  table.insert(
    parts,
    string.format('<circle cx="%s" cy="%s" r="4" fill="%s"/>', fmt(tx), fmt(ty), fillColor)
  )
  table.insert(parts, "</svg>")

  return writeCachedSvg("media_ring", key, table.concat(parts, ""))
end

--- Render a dual-arc circular performance gauge with centered metric and bottom-right cutout metric.
function M.dualGauge(slotName: string, spec): string?
  local w = math.floor(spec.width or 216)
  local h = math.floor(spec.height or 194)
  local cx = spec.cx or (w * 0.45)
  local cy = spec.cy or (h * 0.50)
  local r = spec.radius or 74
  local sw = spec.strokeWidth or 10

  local topFrac = math.clamp(tonumber(spec.topFrac) or 0, 0, 1)
  local bottomFrac = math.clamp(tonumber(spec.bottomFrac) or 0, 0, 1)

  -- Top arc: 220 deg -> 370 deg (150 deg span). Bottom arc: 62 deg -> 208 deg (146 deg span).
  -- Leaves a clean cutout gap between 10 deg and 62 deg on the bottom-right for the secondary readout.
  local topStart = 220
  local topTotal = 150
  local bottomStart = 62
  local bottomTotal = 146

  local trackColor = paletteHex("surface_container_highest")
  local topColor = paletteHex(spec.topRole or "tertiary")
  local bottomColor = paletteHex(spec.bottomRole or "primary")
  local fgColor = paletteHex("primary")
  local mutedColor = paletteHex("on_surface_variant")

  local centerVal = xmlEscape(spec.centerValue or "--")
  local centerLbl = xmlEscape(spec.centerLabel or "")
  local cornerVal = xmlEscape(spec.cornerValue or "--")
  local cornerLbl = xmlEscape(spec.cornerLabel or "")

  local centerValSize = spec.centerValueSize or 25
  local centerLblSize = spec.centerLabelSize or 11
  local cornerValSize = spec.cornerValueSize or 13
  local cornerLblSize = spec.cornerLabelSize or 10

  local qTop = math.floor(topFrac * 100 + 0.5)
  local qBottom = math.floor(bottomFrac * 100 + 0.5)

  local key = table.concat({
    tostring(w),
    tostring(h),
    tostring(qTop),
    tostring(qBottom),
    centerVal,
    centerLbl,
    cornerVal,
    cornerLbl,
    trackColor,
    topColor,
    bottomColor,
    fgColor,
    mutedColor,
  }, "|")

  local cornerRad = math.rad(36)
  local gx = cx + (r + 3) * math.cos(cornerRad)
  local gy = cy + (r + 3) * math.sin(cornerRad)

  local parts = {
    string.format('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">', w, h, w, h),
    string.format(
      '<path d="%s" fill="none" stroke="%s" stroke-width="%d" stroke-linecap="round"/>',
      arcPath(cx, cy, r, topStart, topTotal),
      trackColor,
      sw
    ),
    string.format(
      '<path d="%s" fill="none" stroke="%s" stroke-width="%d" stroke-linecap="round"/>',
      arcPath(cx, cy, r, bottomStart, bottomTotal),
      trackColor,
      sw
    ),
  }

  if topFrac > 0.005 then
    local span = math.max(3, topFrac * topTotal)
    table.insert(
      parts,
      string.format(
        '<path d="%s" fill="none" stroke="%s" stroke-width="%d" stroke-linecap="round"/>',
        arcPath(cx, cy, r, topStart, span),
        topColor,
        sw
      )
    )
  end

  if bottomFrac > 0.005 then
    local span = math.max(3, bottomFrac * bottomTotal)
    table.insert(
      parts,
      string.format(
        '<path d="%s" fill="none" stroke="%s" stroke-width="%d" stroke-linecap="round"/>',
        arcPath(cx, cy, r, bottomStart, span),
        bottomColor,
        sw
      )
    )
  end

  -- Center metric
  table.insert(
    parts,
    string.format(
      '<text x="%s" y="%s" text-anchor="middle" font-family="sans-serif" font-size="%d" font-weight="600" fill="%s">%s</text>',
      fmt(cx),
      fmt(cy + centerValSize * 0.22),
      centerValSize,
      fgColor,
      centerVal
    )
  )
  table.insert(
    parts,
    string.format(
      '<text x="%s" y="%s" text-anchor="middle" font-family="sans-serif" font-size="%d" font-weight="500" fill="%s">%s</text>',
      fmt(cx),
      fmt(cy + centerValSize * 0.22 + centerLblSize + 8),
      centerLblSize,
      mutedColor,
      centerLbl
    )
  )

  -- Bottom-right gap metric
  table.insert(
    parts,
    string.format(
      '<text x="%s" y="%s" text-anchor="middle" font-family="sans-serif" font-size="%d" font-weight="600" fill="%s">%s</text>',
      fmt(gx),
      fmt(gy - 2),
      cornerValSize,
      fgColor,
      cornerVal
    )
  )
  table.insert(
    parts,
    string.format(
      '<text x="%s" y="%s" text-anchor="middle" font-family="sans-serif" font-size="%d" font-weight="500" fill="%s">%s</text>',
      fmt(gx),
      fmt(gy + cornerLblSize + 2),
      cornerLblSize,
      mutedColor,
      cornerLbl
    )
  )

  table.insert(parts, "</svg>")
  return writeCachedSvg("gauge_" .. slotName, key, table.concat(parts, ""))
end

--- Render the Bongo Cat mascot SVG in the requested pose ("idle", "left", "right", "both", "blink", "sleep").
function M.bongoCat(pose: string, width: number, height: number): string?
  local w = math.floor(width or 172)
  local h = math.floor(height or 118)
  local p = pose or "idle"

  local bodyFill = "#fcf9fa"
  local strokeColor = "#231e21"
  local deskColor = paletteHex("on_surface_variant")
  local accentColor = paletteHex("primary")
  local pawPadColor = paletteHex("tertiary")

  local key = string.format("%s|%d|%d|%s|%s|%s", p, w, h, deskColor, accentColor, pawPadColor)

  local leftDown = (p == "left" or p == "both")
  local rightDown = (p == "right" or p == "both")

  local parts = {
    string.format('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 180 124">', w, h),
    -- Cat head & body fill + outline (kept open at bottom so desk line is a single clean stroke)
    string.format(
      '<path d="M 33 83 C 31 59 40 39 50 25 L 62 12 L 74 28 C 84 25 96 25 106 29 L 119 14 L 129 32 C 142 45 149 67 146 99 Z" fill="%s" stroke="none"/>',
      bodyFill
    ),
    string.format(
      '<path d="M 33 83 C 31 59 40 39 50 25 L 62 12 L 74 28 C 84 25 96 25 106 29 L 119 14 L 129 32 C 142 45 149 67 146 99" fill="none" stroke="%s" stroke-width="3.2" stroke-linejoin="round" stroke-linecap="round"/>',
      strokeColor
    ),
    -- Single clean desk edge extending past both sides of the cat
    string.format(
      '<line x1="12" y1="80" x2="168" y2="102" stroke="%s" stroke-width="3.2" stroke-linecap="round"/>',
      deskColor
    ),
  }

  -- Facial expression
  if p == "sleep" then
    table.insert(
      parts,
      string.format(
        '<path d="M 65 48 Q 70 52 75 48 M 101 52 Q 106 56 111 52" fill="none" stroke="%s" stroke-width="2.6" stroke-linecap="round"/>',
        strokeColor
      )
    )
    table.insert(
      parts,
      string.format(
        '<text x="142" y="28" font-family="sans-serif" font-size="14" font-weight="700" fill="%s">zZ</text>',
        accentColor
      )
    )
  elseif p == "blink" then
    table.insert(
      parts,
      string.format(
        '<path d="M 65 50 Q 70 44 75 50 M 101 54 Q 106 48 111 54" fill="none" stroke="%s" stroke-width="2.6" stroke-linecap="round"/>',
        strokeColor
      )
    )
  else
    table.insert(
      parts,
      string.format(
        '<circle cx="70" cy="49" r="3.4" fill="%s"/><circle cx="106" cy="53" r="3.4" fill="%s"/>',
        strokeColor,
        strokeColor
      )
    )
  end

  -- Cat ":3" mouth
  table.insert(
    parts,
    string.format(
      '<path d="M 80 56 Q 84 62 88 57 Q 92 62 96 57" fill="none" stroke="%s" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>',
      strokeColor
    )
  )

  -- Left paw (viewer's left)
  if leftDown then
    table.insert(
      parts,
      string.format(
        '<path d="M 35 74 C 24 80 24 91 35 92 C 45 92 49 84 44 76" fill="%s" stroke="%s" stroke-width="3.2" stroke-linecap="round"/>',
        bodyFill,
        strokeColor
      )
    )
    table.insert(
      parts,
      string.format(
        '<path d="M 22 97 L 17 101 M 31 100 L 30 106 M 41 99 L 44 104" stroke="%s" stroke-width="2.6" stroke-linecap="round"/>',
        accentColor
      )
    )
  else
    table.insert(
      parts,
      string.format(
        '<path d="M 42 74 C 31 58 24 51 34 45 C 43 41 51 51 54 66" fill="%s" stroke="%s" stroke-width="3.2" stroke-linecap="round"/>',
        bodyFill,
        strokeColor
      )
    )
    table.insert(
      parts,
      string.format(
        '<ellipse cx="38" cy="54" rx="4.2" ry="3.2" fill="%s"/><circle cx="33" cy="48" r="1.6" fill="%s"/><circle cx="39" cy="46" r="1.6" fill="%s"/><circle cx="44" cy="49" r="1.6" fill="%s"/>',
        pawPadColor,
        pawPadColor,
        pawPadColor,
        pawPadColor
      )
    )
  end

  -- Right paw (viewer's right)
  if rightDown then
    table.insert(
      parts,
      string.format(
        '<path d="M 118 82 C 110 92 115 103 126 102 C 137 101 139 90 131 83" fill="%s" stroke="%s" stroke-width="3.2" stroke-linecap="round"/>',
        bodyFill,
        strokeColor
      )
    )
    table.insert(
      parts,
      string.format(
        '<path d="M 114 108 L 109 113 M 124 110 L 123 116 M 134 108 L 138 113" stroke="%s" stroke-width="2.6" stroke-linecap="round"/>',
        accentColor
      )
    )
  else
    table.insert(
      parts,
      string.format(
        '<path d="M 125 84 C 132 67 141 60 149 65 C 156 70 148 82 138 89" fill="%s" stroke="%s" stroke-width="3.2" stroke-linecap="round"/>',
        bodyFill,
        strokeColor
      )
    )
    table.insert(
      parts,
      string.format(
        '<ellipse cx="143" cy="72" rx="4" ry="3" fill="%s"/><circle cx="141" cy="66" r="1.5" fill="%s"/><circle cx="146" cy="67" r="1.5" fill="%s"/><circle cx="149" cy="71" r="1.5" fill="%s"/>',
        pawPadColor,
        pawPadColor,
        pawPadColor,
        pawPadColor
      )
    )
  end

  table.insert(parts, "</svg>")
  return writeCachedSvg(string.format("bongo_%dx%d_%s", w, h, p), key, table.concat(parts, ""))
end

return M

--!nonstrict
-- Declarative UI view for the Wallpaper Picker spotlight, carousel, and theme controls tab.

local wallpaper = require("../../lib/wallpaper.luau")
local primitives = require("../../ui/primitives.luau")

local M = {}

local PALETTE_SWATCHES = {
  { role = "surface", label = "Surface" },
  { role = "on_surface", label = "On Surface" },
  { role = "on_surface_variant", label = "On Surface Variant" },
  { role = "primary", label = "Primary" },
  { role = "secondary", label = "Secondary" },
  { role = "tertiary", label = "Tertiary" },
  { role = "primary_container", label = "Primary Container" },
  { role = "error", label = "Error" },
}

local function buildKeyHint(appearance, keys: { string }, label: string)
  local children = {}
  for i, k in ipairs(keys) do
    table.insert(
      children,
      ui.row({
        key = "hint-key-" .. k .. "-" .. tostring(i),
        align = "center",
        paddingH = 6,
        paddingV = 2,
        radius = primitives.scaledRadius(appearance, 5),
        fill = "surface_container_high",
        border = "outline_variant/0.55",
        borderWidth = 1,
      }, {
        ui.label({
          text = k,
          fontSize = 11,
          fontWeight = "semibold",
          color = "on_surface",
        }),
      })
    )
  end
  table.insert(
    children,
    ui.label({
      text = label,
      fontSize = 12,
      color = "on_surface_variant",
    })
  )
  return ui.row({
    align = "center",
    gap = 5,
  }, children)
end

local function buildHeader(wallState, appearance, focusIdx: number, schemeLabels, schemeIdx: number)
  local totalItems = #wallState.items
  local countLabel = string.format("%d %s", totalItems, totalItems == 1 and "image" or "images")
  local titleChildren = {
    ui.label({
      text = noctalia.tr("wallpaper.title"),
      fontSize = 16,
      fontWeight = "bold",
      color = "on_surface",
    }),
    ui.label({
      text = countLabel,
      fontSize = 13,
      fontWeight = "medium",
      color = "primary",
    }),
  }
  if focusIdx > 0 then
    table.insert(
      titleChildren,
      ui.label({
        text = string.format("· %d / %d", focusIdx, totalItems),
        fontSize = 13,
        fontWeight = "medium",
        color = "on_surface_variant",
      })
    )
  end

  local isDark = appearance.isDarkMode ~= false
  local themeLabel = isDark and noctalia.tr("wallpaper.dark") or noctalia.tr("wallpaper.light")
  local themeGlyph = isDark and "moon" or "sun"

  return ui.row({
    align = "center",
    justify = "space_between",
    gap = 12,
  }, {
    ui.row({
      align = "center",
      gap = 10,
      flexGrow = 1,
    }, {
      ui.glyph({ name = "photo", size = 22, color = "primary" }),
      ui.column({ flexGrow = 1, gap = 2 }, {
        ui.row({ align = "center", gap = 8 }, titleChildren),
        ui.label({
          text = wallState.dir or "",
          fontSize = 12,
          color = "on_surface_variant",
          maxLines = 1,
          maxWidth = 390,
        }),
      }),
    }),
    ui.row({
      align = "center",
      gap = 8,
      flexGrow = 0,
    }, {
      ui.button({
        key = "wall-prev",
        glyph = "chevron-left",
        glyphSize = 16,
        variant = "secondary",
        width = 34,
        height = 32,
        enabled = totalItems > 1,
        tooltip = "Previous",
        onClick = wallState.prev,
      }),
      ui.button({
        key = "wall-next",
        glyph = "chevron-right",
        glyphSize = 16,
        variant = "secondary",
        width = 34,
        height = 32,
        enabled = totalItems > 1,
        tooltip = "Next",
        onClick = wallState.next,
      }),
      ui.select({
        key = "wall-scheme",
        options = schemeLabels,
        selectedIndex = schemeIdx,
        controlSize = "sm",
        width = 140,
        onChange = wallState.setSchemeByIndex,
      }),
      ui.button({
        key = "wall-theme-mode",
        glyph = themeGlyph,
        glyphSize = 15,
        text = themeLabel,
        fontSize = 13,
        variant = "primary",
        controlSize = "sm",
        height = 32,
        tooltip = isDark and "Switch shell to Light mode" or "Switch shell to Dark mode",
        onClick = wallState.toggleTheme,
      }),
      ui.button({
        key = "wall-refresh",
        glyph = "refresh",
        glyphSize = 15,
        text = noctalia.tr("wallpaper.refresh"),
        fontSize = 13,
        variant = "secondary",
        controlSize = "sm",
        height = 32,
        onClick = wallState.hardRefresh,
      }),
    }),
  })
end

local function buildFooter(appearance)
  local swatches = {}
  for idx, sw in ipairs(PALETTE_SWATCHES) do
    local hex = noctalia.getColor(sw.role)
    local tip = hex and string.format("%s (%s)", sw.label, hex) or sw.label
    table.insert(
      swatches,
      ui.box({
        key = "wall-swatch-" .. tostring(idx),
        width = 18,
        height = 18,
        radius = 9,
        fill = sw.role,
        border = "outline_variant/0.6",
        borderWidth = 1,
        tooltip = tip,
      })
    )
  end

  return ui.row({
    align = "center",
    justify = "space_between",
    gap = 12,
  }, {
    ui.row({
      align = "center",
      gap = 12,
      flexGrow = 1,
    }, {
      buildKeyHint(appearance, { "h/j/l", "←/→" }, "Move"),
      buildKeyHint(appearance, { "Enter" }, "Apply"),
      buildKeyHint(appearance, { "r" }, "Random"),
      buildKeyHint(appearance, { "1-4" }, "Tabs"),
    }),
    ui.row({
      align = "center",
      gap = 6,
      flexGrow = 0,
    }, swatches),
  })
end

local function buildEmptyState(appearance)
  return ui.column(
    primitives.cardFrame(appearance, {
      key = "wall-empty",
      flexGrow = 1,
      align = "center",
      justify = "center",
      gap = 10,
    }),
    {
      ui.glyph({ name = "photo", size = 36, color = "on_surface_variant" }),
      ui.label({
        text = noctalia.tr("wallpaper.empty"),
        fontSize = 14,
        color = "on_surface_variant",
      }),
    }
  )
end

local function buildHeroCard(
  wallState,
  appearance,
  focusIdx: number,
  focusedItem,
  isFocusedActive: boolean,
  activeExists: boolean,
  activeName: string,
  activeSchemeLabel: string,
  themeLabel: string
)
  local totalItems = #wallState.items
  local meta = wallState.focusedMeta
  local badges = {}

  if isFocusedActive then
    table.insert(
      badges,
      ui.row({
        key = "wall-hero-status",
        align = "center",
        gap = 5,
        paddingH = 8,
        paddingV = 3,
        radius = primitives.scaledRadius(appearance, 6),
        fill = "primary/0.18",
      }, {
        ui.glyph({ name = "check", size = 13, color = "primary" }),
        ui.label({
          text = "Active Wallpaper",
          fontSize = 12,
          fontWeight = "semibold",
          color = "primary",
        }),
      })
    )
  else
    table.insert(
      badges,
      ui.row({
        key = "wall-hero-status",
        align = "center",
        paddingH = 8,
        paddingV = 3,
        radius = primitives.scaledRadius(appearance, 6),
        fill = "surface_container_high",
        border = "outline_variant/0.45",
        borderWidth = 1,
      }, {
        ui.label({
          text = string.format("Preview · #%d", focusIdx),
          fontSize = 12,
          fontWeight = "semibold",
          color = "on_surface",
        }),
      })
    )
  end

  if meta and meta.ext ~= "" then
    table.insert(
      badges,
      ui.row({
        key = "wall-hero-ext",
        align = "center",
        paddingH = 7,
        paddingV = 3,
        radius = primitives.scaledRadius(appearance, 6),
        fill = "surface_container_high",
      }, {
        ui.label({
          text = meta.ext,
          fontSize = 11,
          fontWeight = "semibold",
          color = "primary",
        }),
      })
    )
  end

  if meta and meta.resolution then
    table.insert(
      badges,
      ui.row({
        key = "wall-hero-res",
        align = "center",
        gap = 4,
      }, {
        ui.glyph({ name = "aspect-ratio", size = 13, color = "on_surface_variant" }),
        ui.label({
          text = meta.resolution,
          fontSize = 12,
          color = "on_surface_variant",
        }),
      })
    )
  end

  if meta and meta.sizeText ~= "" then
    table.insert(
      badges,
      ui.label({
        key = "wall-hero-size",
        text = meta.sizeText,
        fontSize = 12,
        color = "on_surface_variant",
      })
    )
  end

  local activeLine
  if isFocusedActive then
    activeLine = ui.label({
      text = string.format("Applied · Scheme: %s · %s mode", activeSchemeLabel, themeLabel),
      fontSize = 12,
      color = "on_surface_variant",
      maxLines = 1,
      maxWidth = 530,
    })
  else
    activeLine = ui.row({
      align = "center",
      gap = 6,
    }, {
      ui.glyph({ name = "point-filled", size = 10, color = "primary" }),
      ui.label({
        text = string.format("%s: %s", noctalia.tr("wallpaper.active"), activeName),
        fontSize = 12,
        color = "on_surface_variant",
        maxLines = 1,
        maxWidth = 510,
      }),
    })
  end

  local infoBlock = ui.column({
    gap = 6,
  }, {
    ui.row({ align = "center", gap = 8 }, badges),
    ui.label({
      text = focusedItem.name,
      fontSize = 15,
      fontWeight = "bold",
      color = "on_surface",
      maxLines = 1,
      maxWidth = 530,
    }),
    activeLine,
  })

  local actionButtons = {
    ui.button({
      key = "wall-apply-focused",
      glyph = "check",
      glyphSize = 14,
      text = isFocusedActive and "Applied" or "Apply",
      fontSize = 12,
      variant = isFocusedActive and "secondary" or "primary",
      height = 30,
      enabled = not isFocusedActive,
      tooltip = isFocusedActive and "Already active" or "Apply focused wallpaper (Enter)",
      onClick = wallState.applyFocused,
    }),
    ui.button({
      key = "wall-random",
      glyph = "dice",
      glyphSize = 14,
      text = "Random",
      fontSize = 12,
      variant = "secondary",
      height = 30,
      enabled = totalItems > 1,
      tooltip = "Apply a random wallpaper (r)",
      onClick = wallState.random,
    }),
  }
  if not isFocusedActive and activeExists then
    table.insert(
      actionButtons,
      ui.button({
        key = "wall-jump-active",
        glyph = "photo",
        glyphSize = 14,
        text = "Active",
        fontSize = 12,
        variant = "secondary",
        height = 30,
        tooltip = "Jump cursor to active wallpaper",
        onClick = wallState.jumpActive,
      })
    )
  end

  return ui.row(
    primitives.cardFrame(appearance, {
      key = "wall-hero",
      padding = 10,
      gap = 14,
      align = "stretch",
    }),
    {
      ui.image({
        key = "wall-hero-img",
        path = focusedItem.path,
        width = 248,
        height = 140,
        radius = primitives.scaledRadius(appearance, 10),
        fit = "cover",
        border = isFocusedActive and "primary" or "outline_variant/0.5",
        borderWidth = isFocusedActive and 2 or 1,
        tooltip = isFocusedActive and "Currently active wallpaper" or "Click to apply wallpaper",
        onClick = wallState.applyFocused,
      }),
      ui.column({
        flexGrow = 1,
        justify = "space_between",
        gap = 8,
      }, {
        infoBlock,
        ui.row({ align = "center", gap = 8 }, actionButtons),
      }),
    }
  )
end

local function buildCarouselGrid(wallState, appearance, focusIdx: number)
  local items = wallState.items or {}
  local totalItems = #items
  local visibleMax = wallState.visibleCount or 4
  local gridNodes = {}
  local visibleCount = math.min(totalItems, visibleMax)
  local offset = (wallState.offset or 0) % totalItems
  local imgRadius = primitives.scaledRadius(appearance, 8)
  local cardRadius = primitives.scaledRadius(appearance, 12)

  for slot = 1, visibleCount do
    local itemIdx = ((offset + slot - 1) % totalItems) + 1
    local item = items[itemIdx]
    local isActive = (wallState.activePath == item.path)
    local isFocused = (focusIdx == itemIdx)
    local fillCol = if isActive and isFocused
      then "primary/0.22"
      elseif isActive then "primary/0.16"
      elseif isFocused then "surface_container_high"
      else "surface_container"
    local borderCol = if isActive
      then "primary"
      elseif isFocused then "on_surface_variant/0.75"
      elseif appearance.cardBorders ~= false then "outline_variant/0.35"
      else nil
    local borderW = if isActive or isFocused then 2 elseif appearance.cardBorders ~= false then 1 else nil
    local labelWeight = if isActive or isFocused then "semibold" else "medium"
    local labelCol = if isActive then "primary" elseif isFocused then "on_surface" else "on_surface_variant"

    table.insert(
      gridNodes,
      ui.column({
        key = "wall-card-" .. tostring(slot),
        flexGrow = 1,
        padding = 8,
        gap = 6,
        align = "center",
        radius = cardRadius,
        fill = fillCol,
        border = borderCol,
        borderWidth = borderW,
        tooltip = item.name,
        onClick = function()
          wallState.select(item.path, itemIdx)
        end,
      }, {
        ui.image({
          path = item.path,
          width = 176,
          height = 96,
          radius = imgRadius,
          fit = "cover",
        }),
        ui.label({
          text = item.name,
          fontSize = 12,
          fontWeight = labelWeight,
          color = labelCol,
          maxLines = 1,
          maxWidth = 174,
          textAlign = "center",
        }),
      })
    )
  end

  for slot = visibleCount + 1, visibleMax do
    table.insert(gridNodes, ui.spacer({ key = "wall-pad-" .. tostring(slot), flexGrow = 1 }))
  end

  return ui.row({
    key = "wall-grid",
    gap = 10,
    align = "stretch",
  }, gridNodes)
end

--- Render the Wallpaper Picker tab.
function M.render(wallState, appearance)
  local items = wallState.items or {}
  local totalItems = #items
  local _, schemeLabels, schemeIdx = wallpaper.resolveSchemeList(wallState.scheme)

  local focusIdx = wallState.focusIndex or 0
  if totalItems > 0 and (focusIdx < 1 or focusIdx > totalItems) then
    focusIdx = ((wallState.offset or 0) % totalItems) + 1
  elseif totalItems == 0 then
    focusIdx = 0
  end

  local focusedItem = if focusIdx > 0 then items[focusIdx] else nil
  local isFocusedActive = focusedItem ~= nil and (wallState.activePath == focusedItem.path)

  local activeName = wallpaper.basename(wallState.activePath)
  if activeName == "" then
    activeName = noctalia.tr("wallpaper.none")
  end

  local activeExists = false
  if wallState.activePath and wallState.activePath ~= "" then
    for _, item in ipairs(items) do
      if item.path == wallState.activePath then
        activeExists = true
        break
      end
    end
  end

  local isDark = appearance.isDarkMode ~= false
  local themeLabel = isDark and noctalia.tr("wallpaper.dark") or noctalia.tr("wallpaper.light")
  local activeSchemeLabel = schemeLabels[schemeIdx + 1] or ""

  local headerRow = buildHeader(wallState, appearance, focusIdx, schemeLabels, schemeIdx)
  local footerRow = buildFooter(appearance)

  if totalItems == 0 or focusedItem == nil then
    return ui.column({
      key = "tab-view-wallpaper",
      flexGrow = 1,
      gap = 10,
    }, {
      headerRow,
      buildEmptyState(appearance),
      footerRow,
    })
  end

  local heroCard = buildHeroCard(
    wallState,
    appearance,
    focusIdx,
    focusedItem,
    isFocusedActive,
    activeExists,
    activeName,
    activeSchemeLabel,
    themeLabel
  )
  local gridRow = buildCarouselGrid(wallState, appearance, focusIdx)

  return ui.column({
    key = "tab-view-wallpaper",
    flexGrow = 1,
    justify = "space_between",
    gap = 10,
  }, {
    headerRow,
    heroCard,
    gridRow,
    footerRow,
  })
end

return M

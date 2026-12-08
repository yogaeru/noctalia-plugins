--!nonstrict
-- Top or bottom navigation bar builder driven by the tab registry.

local primitives = require("./primitives.luau")

local M = {}

--- Build the top or bottom navigation bar with active tab indicator and settings button.
function M.build(tabs, activeTabId: string, position: string, hoveredTabId: string?, appearance, actions)
  local isBottom = (position == "bottom")
  local items = {}

  for _, tab in ipairs(tabs) do
    local isActive = (activeTabId == tab.id)
    local isHover = (hoveredTabId == tab.id)
    local fgColor = if isActive then "primary" elseif isHover then "on_surface" else "on_surface_variant"
    local iconName = if isActive then tab.activeIcon else tab.icon

    local indicator = ui.box({
      width = 76,
      height = 3,
      radius = primitives.scaledRadius(appearance, 2, 2),
      fill = isActive and "primary" or nil,
    })

    local inner = {
      ui.glyph({ name = iconName, size = 19, color = fgColor }),
      ui.label({
        text = noctalia.tr(tab.labelKey),
        fontSize = 13,
        fontWeight = isActive and "semibold" or "medium",
        color = fgColor,
      }),
    }

    local colChildren
    if isBottom then
      colChildren = { indicator, inner[1], inner[2] }
    else
      colChildren = { inner[1], inner[2], indicator }
    end

    table.insert(
      items,
      ui.column({
        key = "nav-" .. tab.id,
        flexGrow = 1,
        align = "center",
        justify = "center",
        gap = 3,
        paddingV = 2,
        radius = primitives.scaledRadius(appearance, 8),
        fill = isHover and not isActive and "surface_container/0.6" or nil,
        onClick = function()
          actions.onSelectTab(tab.id)
        end,
        onHover = function(entered)
          actions.onTabHover(tab.id, entered == "true")
        end,
      }, colChildren)
    )
  end

  -- Balance the right-side 32px settings button with a 32px left spacer so the tabs center cleanly
  return ui.row({
    align = "center",
    gap = 4,
  }, {
    ui.spacer({ key = "nav-pad-left", width = 32, flexGrow = 0 }),
    ui.row({ flexGrow = 1, align = "center", gap = 4 }, items),
    ui.button({
      key = "nav-settings",
      glyph = "settings",
      glyphSize = 16,
      variant = "ghost",
      controlSize = "sm",
      width = 32,
      height = 32,
      flexGrow = 0,
      tooltip = "Plugin Settings",
      onClick = actions.onOpenSettings,
    }),
  })
end

return M

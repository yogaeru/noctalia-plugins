--!nonstrict
-- Bar widget launcher for Shell Dashboard.

local icon = noctalia.getConfig("icon") or "layout-dashboard"

local function syncPresentation()
  icon = noctalia.getConfig("icon") or "layout-dashboard"
  barWidget.setGlyph(icon)
  barWidget.setTooltip("Shell Dashboard")
end

syncPresentation()

function update()
  -- Presentation is event-driven; keep update lightweight.
end

function onClick()
  noctalia.togglePanel("yogaeru/shell_dashboard:panel")
end

function onConfigChanged()
  syncPresentation()
end

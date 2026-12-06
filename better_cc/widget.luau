--!nonstrict
-- Bar widget launcher for Better Control Center.

local icon = noctalia.getConfig("icon") or "layout-dashboard"

local function syncPresentation()
  icon = noctalia.getConfig("icon") or "layout-dashboard"
  barWidget.setGlyph(icon)
  barWidget.setTooltip("Better Control Center")
end

syncPresentation()

function update()
  -- Presentation is event-driven; keep update lightweight.
end

function onClick()
  noctalia.togglePanel("yogaeru/better_cc:panel")
end

function onConfigChanged()
  syncPresentation()
end

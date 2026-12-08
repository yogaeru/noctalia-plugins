--!nonstrict
-- Plugin configuration loader and shell appearance state.

local M = {}

local function readCornerRadiusScale(): number
  local raw = tonumber(noctalia.getSetting("shell.corner_radius_scale"))
  if raw == nil then
    return 1.0
  end
  return math.clamp(raw, 0, 2)
end

--- Create a new config and shell appearance store.
function M.new()
  local store = {
    cfg = {
      navbar_position = "top",
      default_tab = "overview",
      remember_last_tab = true,
      weather_location = "",
      avatar_path = "",
      show_mascot = true,
      disk_path = "/",
    },
    appearance = {
      cardBorders = noctalia.getSetting("shell.card_borders") ~= false,
      circularAvatar = noctalia.getSetting("shell.circular_avatar") ~= false,
      cornerRadiusScale = readCornerRadiusScale(),
      isDarkMode = noctalia.isDarkMode(),
      showMascot = true,
    },
  }

  --- Sync live shell theme and geometry preferences into `appearance`.
  function store.refreshAppearance()
    store.appearance.cardBorders = noctalia.getSetting("shell.card_borders") ~= false
    store.appearance.circularAvatar = noctalia.getSetting("shell.circular_avatar") ~= false
    store.appearance.cornerRadiusScale = readCornerRadiusScale()
    store.appearance.isDarkMode = noctalia.isDarkMode()
  end

  --- Optimistically update dark mode flag after a user toggle.
  function store.setDarkMode(isDark: boolean)
    store.appearance.isDarkMode = (isDark == true)
  end

  --- Reload all plugin config settings from Noctalia and refresh shell appearance.
  function store.load(validTabs)
    local navPos = noctalia.getConfig("navbar_position")
    store.cfg.navbar_position = (navPos == "bottom") and "bottom" or "top"

    local defTab = noctalia.getConfig("default_tab")
    store.cfg.default_tab = (validTabs and validTabs[defTab]) and defTab or "overview"

    local remember = noctalia.getConfig("remember_last_tab")
    store.cfg.remember_last_tab = (remember ~= false)

    store.cfg.weather_location = tostring(noctalia.getConfig("weather_location") or "")
    store.cfg.avatar_path = tostring(noctalia.getConfig("avatar_path") or "")
    store.cfg.show_mascot = (noctalia.getConfig("show_mascot") ~= false)
    store.cfg.disk_path = tostring(noctalia.getConfig("disk_path") or "/")

    store.appearance.showMascot = store.cfg.show_mascot
    store.refreshAppearance()
  end

  return store
end

return M

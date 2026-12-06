--!nonstrict
-- Main dashboard panel entry for Better Control Center (Overview, Media, Performance).

local system = require("./lib/system.luau")
local weather = require("./lib/weather.luau")
local media = require("./lib/media.luau")
local calendar = require("./lib/calendar.luau")
local wallpaper = require("./lib/wallpaper.luau")
local views = require("./lib/views.luau")

local VALID_TABS = { overview = true, media = true, performance = true, wallpaper = true }
local WALL_VISIBLE = 4

local cfg = {
  navbar_position = "top",
  default_tab = "overview",
  remember_last_tab = true,
  weather_location = "",
  avatar_path = "",
  show_mascot = true,
  disk_path = "/",
}

local isOpen = false
local activeTab = "overview"
local lastTab = nil
local hoveredTab = nil
local gpuMonActive = false
local frameTicksActive = false

local lastFrameRenderMs = 0
local lastUptimeReadMs = 0
local lastPlayersPollMs = 0

local bongoPose = "idle"
local bongoBeatTimer = 0
local bongoBeatLeft = true
local bongoIdleElapsed = 0

local seekActive = false
local seekHoldUntilMs = 0
local seekValueMs = 0
local seekPosText = "0:00"
local volumeDragging = false
local volumeHoldUntilMs = 0
local lastVolumePushMs = 0
local lastMediaBusName = ""

local cachedPlayers = {}
local calYear = tonumber(noctalia.formatTime("%Y")) or 2026
local calMonth = tonumber(noctalia.formatTime("%m")) or 1
local calCacheKey = ""
local calGrid = nil
local calEvents = {}

local function readCornerRadiusScale(): number
  local raw = tonumber(noctalia.getSetting("shell.corner_radius_scale"))
  if raw == nil then
    return 1.0
  end
  return math.clamp(raw, 0, 2)
end

local state = {
  cardBorders = noctalia.getSetting("shell.card_borders") ~= false,
  circularAvatar = noctalia.getSetting("shell.circular_avatar") ~= false,
  cornerRadiusScale = readCornerRadiusScale(),
  weather = weather.getState(),
  avatarPath = nil,
  distroName = "Linux",
  distroIcon = "terminal-2",
  compositorName = system.getCompositorName(),
  uptimeText = "up 0 minutes",
  hourText = "00",
  minuteText = "00",
  dateShortText = "",
  calendar = nil,
  calendarEvents = {},
  sys = system.snapshot("/"),
  hw = system.getHardwareInfo(),
  media = media.snapshot(),
  artPath = nil,
  bongoPose = "idle",
  showMascot = true,
  seekActive = false,
  seekValueMs = 0,
  seekPosText = "0:00",
  mediaShuffle = false,
  mediaLoop = "None",
  mediaVolumePct = 100,
  mediaVolumeMuted = false,
  mediaVolumeAvailable = false,
  mediaStreamIndices = {},
  isDarkMode = noctalia.isDarkMode(),
  wallDir = "",
  wallItems = {},
  wallOffset = 0,
  wallFocusIndex = 0,
  wallFocusedMeta = nil,
  wallActivePath = "",
  wallScheme = wallpaper.getActiveScheme(),
}

local render

local function renderIfOpen()
  if isOpen then
    render()
  end
end

local function centeredWallOffset(idx: number, count: number): number
  if count > WALL_VISIBLE then
    return (idx - 2) % count
  end
  return 0
end

local function syncFocusedWallpaperMeta()
  local count = #state.wallItems
  if count == 0 then
    state.wallFocusedMeta = nil
    return
  end

  local idx = state.wallFocusIndex or 0
  if idx < 1 or idx > count then
    idx = ((state.wallOffset or 0) % count) + 1
  end
  local item = state.wallItems[idx]
  if not item then
    state.wallFocusedMeta = nil
    return
  end

  local targetPath = item.path
  state.wallFocusedMeta = wallpaper.getMeta(targetPath, function(meta)
    local curCount = #state.wallItems
    if curCount == 0 then
      return
    end
    local curIdx = state.wallFocusIndex or 0
    if curIdx < 1 or curIdx > curCount then
      curIdx = ((state.wallOffset or 0) % curCount) + 1
    end
    local curItem = state.wallItems[curIdx]
    if curItem and curItem.path == targetPath then
      state.wallFocusedMeta = meta
      renderIfOpen()
    end
  end)
end

local function loadSettings()
  local navPos = noctalia.getConfig("navbar_position")
  cfg.navbar_position = (navPos == "bottom") and "bottom" or "top"

  local defTab = noctalia.getConfig("default_tab")
  cfg.default_tab = VALID_TABS[defTab] and defTab or "overview"

  local remember = noctalia.getConfig("remember_last_tab")
  cfg.remember_last_tab = (remember ~= false)

  cfg.weather_location = tostring(noctalia.getConfig("weather_location") or "")
  cfg.avatar_path = tostring(noctalia.getConfig("avatar_path") or "")
  cfg.show_mascot = (noctalia.getConfig("show_mascot") ~= false)
  cfg.disk_path = tostring(noctalia.getConfig("disk_path") or "/")

  state.showMascot = cfg.show_mascot
  state.avatarPath = system.resolveAvatar(cfg.avatar_path)
  state.cardBorders = noctalia.getSetting("shell.card_borders") ~= false
  state.circularAvatar = noctalia.getSetting("shell.circular_avatar") ~= false
  state.cornerRadiusScale = readCornerRadiusScale()
end

local function syncGpuMonitoring()
  local want = isOpen and (activeTab == "performance")
  if want ~= gpuMonActive then
    local ok = noctalia.setGpuMonitoring(want)
    if not want or ok then
      gpuMonActive = want
    end
  end
end

local function syncFrameTicks()
  local hasBongo = cfg.show_mascot and (activeTab == "overview" or activeTab == "media")
  local want = isOpen and hasBongo and state.media.isPlaying
  if want ~= frameTicksActive then
    frameTicksActive = want
    panel.setNeedsFrameTick(want)
  end
end

local function refreshClockAndCalendar()
  local nowSec = os.time()
  local tf = noctalia.timeFormat() or ""
  local hourFmt = if tf:find("%I", 1, true) then "%I" else "%H"
  state.hourText = noctalia.formatTime(hourFmt, nowSec)
  state.minuteText = noctalia.formatTime("%M", nowSec)
  local dayName = noctalia.formatTime("%a", nowSec)
  local dayNum = tonumber(noctalia.formatTime("%d", nowSec)) or 1
  state.dateShortText = string.format("%s, %d", dayName, dayNum)

  local todayY = tonumber(noctalia.formatTime("%Y", nowSec)) or calYear
  local todayM = tonumber(noctalia.formatTime("%m", nowSec)) or calMonth
  local todayD = dayNum
  local key = string.format("%d-%d|%d-%d-%d", calYear, calMonth, todayY, todayM, todayD)
  if key ~= calCacheKey or not calGrid then
    calCacheKey = key
    calGrid = calendar.buildMonth(calYear, calMonth, todayY, todayM, todayD)
    calEvents = calendar.eventsByDay()
  end
  state.calendar = calGrid
  state.calendarEvents = calEvents
end

local function refreshPlayerVolume()
  local snap = state.media
  local targetBus = snap.busName
  media.readPlayerVolume(snap, function(info)
    if targetBus ~= state.media.busName then
      return
    end
    state.mediaStreamIndices = info.indices
    if volumeDragging or noctalia.nowMs() < volumeHoldUntilMs then
      return
    end
    local nextAvailable = info.available == true
    local nextPct = if nextAvailable then info.percent else state.mediaVolumePct
    local nextMuted = if nextAvailable then (info.muted == true) else false
    local changed = (nextAvailable ~= state.mediaVolumeAvailable)
      or (nextMuted ~= state.mediaVolumeMuted)
      or (nextAvailable and nextPct ~= state.mediaVolumePct)
    state.mediaVolumeAvailable = nextAvailable
    if nextAvailable then
      state.mediaVolumePct = nextPct
      state.mediaVolumeMuted = nextMuted
    else
      state.mediaVolumeMuted = false
    end
    if changed then
      renderIfOpen()
    end
  end)
end

local function refreshMediaSnapshot()
  local snap = media.snapshot()
  state.media = snap
  state.artPath = media.resolveArt(snap.artUrl, renderIfOpen)
  if not seekActive and noctalia.nowMs() >= seekHoldUntilMs then
    state.seekValueMs = snap.positionMs
    state.seekPosText = snap.posText
  end
  if snap.busName ~= lastMediaBusName then
    lastMediaBusName = snap.busName
    state.mediaStreamIndices = {}
    state.mediaVolumeAvailable = false
    if activeTab == "media" then
      refreshPlayerVolume()
    end
  end
end

local function syncPlayerMetaFromList(players)
  local match = nil
  for _, p in ipairs(players) do
    if p.busName == state.media.busName then
      match = p
      break
    end
  end
  if not match and #players == 1 and state.media.hasPlayer then
    match = players[1]
  end
  if not match then
    return
  end

  local nextShuffle = match.shuffle == true
  local nextLoop = match.loopStatus or "None"
  local changed = (nextShuffle ~= state.mediaShuffle) or (nextLoop ~= state.mediaLoop)
  state.mediaShuffle = nextShuffle
  state.mediaLoop = nextLoop
  if changed then
    renderIfOpen()
  end
end

local function refreshMediaPlayers()
  media.listPlayers(function(players)
    cachedPlayers = players
    syncPlayerMetaFromList(players)
  end)
end

local function refreshWallpapers(focusActive: boolean?)
  local dir = wallpaper.getDirectory()
  local recursive = noctalia.getSetting("wallpaper.automation.recursive") == true
  local items = wallpaper.scan(dir, recursive)
  local active = wallpaper.getActiveWallpaper()

  state.wallDir = dir
  state.wallItems = items
  state.wallActivePath = active
  state.wallScheme = wallpaper.getActiveScheme()
  state.isDarkMode = noctalia.isDarkMode()

  local count = #items
  if count == 0 then
    state.wallOffset = 0
    state.wallFocusIndex = 0
    state.wallFocusedMeta = nil
    return
  end

  local activeIdx = 0
  if active ~= "" then
    for i, item in ipairs(items) do
      if item.path == active then
        activeIdx = i
        break
      end
    end
  end

  if focusActive and activeIdx > 0 then
    state.wallFocusIndex = activeIdx
    state.wallOffset = centeredWallOffset(activeIdx, count)
    syncFocusedWallpaperMeta()
    return
  end

  local focus = state.wallFocusIndex or 0
  if focus < 1 or focus > count then
    focus = if activeIdx > 0 then activeIdx else 1
  end
  state.wallFocusIndex = focus

  if count <= WALL_VISIBLE then
    state.wallOffset = 0
  else
    state.wallOffset = (state.wallOffset or 0) % count
  end
  syncFocusedWallpaperMeta()
end

local function stepWallpaperCursor(delta: number): boolean
  local count = #state.wallItems
  if count <= 1 then
    if count == 1 and state.wallFocusIndex ~= 1 then
      state.wallFocusIndex = 1
      syncFocusedWallpaperMeta()
      return true
    end
    return false
  end

  local visibleCount = math.min(count, WALL_VISIBLE)
  local offset = (state.wallOffset or 0) % count
  local cur = state.wallFocusIndex or 0
  if cur < 1 or cur > count then
    cur = offset + 1
  end

  local nextIdx = ((cur - 1 + delta) % count) + 1
  state.wallFocusIndex = nextIdx

  if ((nextIdx - 1) - offset) % count >= visibleCount then
    if delta > 0 then
      state.wallOffset = (nextIdx - visibleCount) % count
    else
      state.wallOffset = (nextIdx - 1) % count
    end
  end

  syncFocusedWallpaperMeta()
  return true
end

local function refreshDynamicData()
  state.cardBorders = noctalia.getSetting("shell.card_borders") ~= false
  state.circularAvatar = noctalia.getSetting("shell.circular_avatar") ~= false
  state.cornerRadiusScale = readCornerRadiusScale()
  state.isDarkMode = noctalia.isDarkMode()
  state.wallScheme = wallpaper.getActiveScheme()
  state.wallActivePath = wallpaper.getActiveWallpaper()
  state.avatarPath = system.resolveAvatar(cfg.avatar_path)
  state.weather = weather.getState()
  state.distroName, state.distroIcon = system.getDistro()
  state.compositorName = system.getCompositorName()
  state.hw = system.getHardwareInfo()
  state.sys = system.snapshot(cfg.disk_path)
  refreshClockAndCalendar()
  refreshMediaSnapshot()
end

local function selectTab(tabId: string)
  if not VALID_TABS[tabId] or activeTab == tabId then
    return
  end
  activeTab = tabId
  lastTab = tabId
  hoveredTab = nil
  syncGpuMonitoring()
  if tabId == "performance" then
    state.sys = system.snapshot(cfg.disk_path)
  elseif tabId == "media" then
    refreshMediaPlayers()
    refreshPlayerVolume()
  elseif tabId == "wallpaper" then
    if #state.wallItems == 0 or state.wallDir == "" then
      refreshWallpapers(true)
    else
      state.wallActivePath = wallpaper.getActiveWallpaper()
      state.wallScheme = wallpaper.getActiveScheme()
      state.isDarkMode = noctalia.isDarkMode()
      syncFocusedWallpaperMeta()
    end
  end
  syncFrameTicks()
  renderIfOpen()
end

function onPlayerMenuSelect(actionId: string, _context)
  if actionId == "__next__" then
    media.nextPlayer()
  else
    media.selectPlayer(actionId, function()
      refreshMediaSnapshot()
      refreshMediaPlayers()
      refreshPlayerVolume()
      renderIfOpen()
    end)
    return
  end
  refreshMediaSnapshot()
  refreshPlayerVolume()
  renderIfOpen()
end

local function applyWallpaperSelection(path: string, idx: number?)
  state.wallActivePath = path
  if type(idx) == "number" then
    state.wallFocusIndex = idx
  end
  syncFocusedWallpaperMeta()
  wallpaper.applyWallpaper(path)
  state.avatarPath = system.resolveAvatar(cfg.avatar_path)
  renderIfOpen()
end

local actions = {
  onSelectTab = function(tabId)
    selectTab(tabId)
  end,
  onTabHover = function(tabId, entered)
    hoveredTab = entered and tabId or nil
    renderIfOpen()
  end,
  onOpenSettings = function()
    noctalia.openSettings()
  end,
  onRefreshWeather = function()
    weather.refresh(cfg.weather_location, true, function()
      state.weather = weather.getState()
      renderIfOpen()
    end)
  end,
  onPrevMonth = function()
    calYear, calMonth = calendar.shiftMonth(calYear, calMonth, -1)
    refreshClockAndCalendar()
    renderIfOpen()
  end,
  onNextMonth = function()
    calYear, calMonth = calendar.shiftMonth(calYear, calMonth, 1)
    refreshClockAndCalendar()
    renderIfOpen()
  end,
  onResetMonth = function()
    calYear = tonumber(noctalia.formatTime("%Y")) or calYear
    calMonth = tonumber(noctalia.formatTime("%m")) or calMonth
    refreshClockAndCalendar()
    renderIfOpen()
  end,
  onGoMedia = function()
    selectTab("media")
  end,
  onGoPerformance = function()
    selectTab("performance")
  end,
  onTogglePlay = function()
    media.toggle()
    syncFrameTicks()
  end,
  onPrevTrack = function()
    media.previous()
  end,
  onNextTrack = function()
    media.next()
  end,
  onToggleShuffle = function()
    local nextState = not state.mediaShuffle
    state.mediaShuffle = nextState
    media.setShuffle(nextState)
    renderIfOpen()
  end,
  onCycleLoop = function()
    local cur = state.mediaLoop or "None"
    local nextLoop = if cur == "None" then "Playlist" elseif cur == "Playlist" then "Track" else "None"
    state.mediaLoop = nextLoop
    media.setLoopStatus(nextLoop)
    renderIfOpen()
  end,
  onVolumeChange = function(val)
    if not state.mediaVolumeAvailable or #state.mediaStreamIndices == 0 then
      return
    end
    local n = math.clamp(math.floor((tonumber(val) or 0) + 0.5), 0, 100)
    local now = noctalia.nowMs()
    volumeDragging = true
    volumeHoldUntilMs = now + 800
    state.mediaVolumePct = n
    if (now - lastVolumePushMs) >= 60 then
      lastVolumePushMs = now
      media.setPlayerVolume(state.mediaStreamIndices, n)
    end
    renderIfOpen()
  end,
  onVolumeEnd = function()
    local target = state.mediaVolumePct
    local now = noctalia.nowMs()
    volumeDragging = false
    volumeHoldUntilMs = now + 800
    lastVolumePushMs = now
    if #state.mediaStreamIndices > 0 then
      media.setPlayerVolume(state.mediaStreamIndices, target)
    end
    renderIfOpen()
  end,
  onToggleMute = function()
    if not state.mediaVolumeAvailable or #state.mediaStreamIndices == 0 then
      return
    end
    local nextMuted = not state.mediaVolumeMuted
    state.mediaVolumeMuted = nextMuted
    volumeHoldUntilMs = noctalia.nowMs() + 600
    media.setPlayerMute(state.mediaStreamIndices, nextMuted, function()
      media.readPlayerVolume(state.media, function(info)
        if not volumeDragging then
          state.mediaStreamIndices = info.indices
          state.mediaVolumeAvailable = info.available
          if info.available then
            state.mediaVolumePct = info.percent
            state.mediaVolumeMuted = info.muted
          end
          renderIfOpen()
        end
      end)
    end)
    renderIfOpen()
  end,
  onStop = function()
    media.stop()
  end,
  onNextPlayer = function()
    media.nextPlayer()
    refreshMediaPlayers()
    refreshPlayerVolume()
  end,
  onOpenPlayerMenu = function()
    local items = {
      { kind = "header", label = "Media Players" },
    }
    if #cachedPlayers > 0 then
      for _, p in ipairs(cachedPlayers) do
        local isCurrent = (p.busName == state.media.busName)
        local prefix = isCurrent and "● " or ""
        local suffix = (p.status and p.status ~= "") and (" (" .. p.status .. ")") or ""
        table.insert(items, {
          id = p.busName,
          label = prefix .. p.identity .. suffix,
          enabled = true,
        })
      end
      table.insert(items, { kind = "separator" })
    end
    table.insert(items, {
      id = "__next__",
      label = "Cycle Next Player",
      enabled = state.media.hasPlayer,
    })

    panel.openContextMenu({
      items = items,
      onActivate = "onPlayerMenuSelect",
    })
  end,
  onSeekChange = function(val)
    local sec = math.max(0, math.floor((tonumber(val) or 0) + 0.5))
    local ms = sec * 1000
    if state.media.lengthMs > 0 then
      ms = math.clamp(ms, 0, state.media.lengthMs)
    end
    seekActive = true
    seekHoldUntilMs = noctalia.nowMs() + 900
    seekValueMs = ms
    seekPosText = media.formatDuration(ms)
    state.seekActive = true
    state.seekValueMs = seekValueMs
    state.seekPosText = seekPosText
    renderIfOpen()
  end,
  onSeekEnd = function()
    local target = seekValueMs
    seekActive = false
    seekHoldUntilMs = noctalia.nowMs() + 900
    state.seekActive = false
    media.seekMs(target)
    renderIfOpen()
  end,
  onWallPrev = function()
    if stepWallpaperCursor(-1) then
      renderIfOpen()
    end
  end,
  onWallNext = function()
    if stepWallpaperCursor(1) then
      renderIfOpen()
    end
  end,
  onSelectWallpaper = function(path, idx)
    applyWallpaperSelection(path, idx)
  end,
  onWallApplyFocused = function()
    local count = #state.wallItems
    if count == 0 then
      return
    end
    local idx = state.wallFocusIndex or 0
    if idx < 1 or idx > count then
      idx = ((state.wallOffset or 0) % count) + 1
    end
    local item = state.wallItems[idx]
    if item then
      applyWallpaperSelection(item.path, idx)
    end
  end,
  onWallRandom = function()
    local count = #state.wallItems
    if count == 0 then
      return
    end
    local idx = 1
    if count > 1 then
      local cur = state.wallFocusIndex or 0
      local activeIdx = 0
      if state.wallActivePath ~= "" then
        for i, item in ipairs(state.wallItems) do
          if item.path == state.wallActivePath then
            activeIdx = i
            break
          end
        end
      end
      idx = math.random(1, count)
      for _ = 1, 6 do
        if idx ~= cur and idx ~= activeIdx then
          break
        end
        idx = math.random(1, count)
      end
      if idx == cur or (count > 2 and idx == activeIdx) then
        idx = (cur % count) + 1
        if count > 2 and idx == activeIdx then
          idx = (idx % count) + 1
        end
      end
    end
    state.wallOffset = centeredWallOffset(idx, count)
    local chosen = state.wallItems[idx]
    if chosen then
      applyWallpaperSelection(chosen.path, idx)
    end
  end,
  onWallJumpActive = function()
    local count = #state.wallItems
    if count == 0 or state.wallActivePath == "" then
      return
    end
    for i, item in ipairs(state.wallItems) do
      if item.path == state.wallActivePath then
        state.wallFocusIndex = i
        state.wallOffset = centeredWallOffset(i, count)
        syncFocusedWallpaperMeta()
        renderIfOpen()
        return
      end
    end
  end,
  onWallSchemeChange = function(index, _text)
    local schemes = wallpaper.resolveSchemeList(state.wallScheme)
    local idx = math.clamp(math.floor((tonumber(index) or 0) + 1), 1, #schemes)
    local chosen = schemes[idx]
    if chosen then
      state.wallScheme = chosen.id
      wallpaper.setScheme(chosen.id)
      renderIfOpen()
    end
  end,
  onWallToggleTheme = function()
    local nextMode = if state.isDarkMode then "light" else "dark"
    state.isDarkMode = (nextMode == "dark")
    wallpaper.setThemeMode(nextMode)
    renderIfOpen()
  end,
  onWallRefresh = function()
    wallpaper.clearMetaCache()
    refreshWallpapers(true)
    renderIfOpen()
  end,
}

render = function()
  local navbar = views.buildNavbar(activeTab, cfg.navbar_position, hoveredTab, state, actions)
  local sep = ui.separator({ orientation = "horizontal", thickness = 1, color = "outline_variant/0.55" })

  local content
  if activeTab == "media" then
    content = views.buildMediaTab(state, actions)
  elseif activeTab == "performance" then
    content = views.buildPerformanceTab(state)
  elseif activeTab == "wallpaper" then
    content = views.buildWallpaperTab(state, actions)
  else
    content = views.buildOverviewTab(state, actions)
  end

  local rootChildren
  if cfg.navbar_position == "bottom" then
    local navSection = ui.column({ key = "nav-section", flexGrow = 0, gap = 4 }, { sep, navbar })
    rootChildren = { content, navSection }
  else
    local navSection = ui.column({ key = "nav-section", flexGrow = 0, gap = 4 }, { navbar, sep })
    rootChildren = { navSection, content }
  end

  panel.render(ui.column({
    flexGrow = 1,
    gap = 10,
  }, rootChildren))
end

local function updateBongoPose(dt: number)
  if state.media.isPlaying then
    bongoIdleElapsed = 0
    bongoBeatTimer += dt
    if bongoBeatTimer >= 0.28 then
      bongoBeatTimer = 0
      bongoBeatLeft = not bongoBeatLeft
      bongoPose = bongoBeatLeft and "left" or "right"
    end
  else
    bongoIdleElapsed += dt
    if bongoIdleElapsed >= 5.0 then
      bongoPose = "sleep"
    elseif math.floor(bongoIdleElapsed * 2) % 9 == 0 then
      bongoPose = "blink"
    else
      bongoPose = "idle"
    end
  end
  state.bongoPose = bongoPose
end

function onOpen(context)
  isOpen = true
  loadSettings()

  local requested = type(context) == "string" and noctalia.string.trim(context):lower() or ""
  if VALID_TABS[requested] then
    activeTab = requested
    lastTab = requested
  elseif cfg.remember_last_tab and lastTab and VALID_TABS[lastTab] then
    activeTab = lastTab
  else
    activeTab = cfg.default_tab
    lastTab = activeTab
  end

  hoveredTab = nil
  seekActive = false
  seekHoldUntilMs = 0
  volumeDragging = false
  volumeHoldUntilMs = 0
  state.seekActive = false
  calYear = tonumber(noctalia.formatTime("%Y")) or calYear
  calMonth = tonumber(noctalia.formatTime("%m")) or calMonth
  calCacheKey = ""

  system.ensureDistro(function()
    state.distroName, state.distroIcon = system.getDistro()
    renderIfOpen()
  end)

  system.ensureHardwareInfo(function()
    state.hw = system.getHardwareInfo()
    renderIfOpen()
  end)

  system.readUptime(function(up)
    state.uptimeText = up
    renderIfOpen()
  end)
  lastUptimeReadMs = noctalia.nowMs()

  weather.refresh(cfg.weather_location, false, function()
    state.weather = weather.getState()
    renderIfOpen()
  end)

  refreshMediaPlayers()
  lastPlayersPollMs = noctalia.nowMs()

  refreshDynamicData()
  refreshPlayerVolume()
  if activeTab == "wallpaper" then
    refreshWallpapers(true)
  end
  updateBongoPose(0)

  panel.setWantsSecondTicks(true)
  syncGpuMonitoring()
  syncFrameTicks()
  render()
end

function onClose()
  isOpen = false
  volumeDragging = false
  if gpuMonActive then
    noctalia.setGpuMonitoring(false)
    gpuMonActive = false
  end
  if frameTicksActive then
    panel.setNeedsFrameTick(false)
    frameTicksActive = false
  end
  panel.setWantsSecondTicks(false)
end

function onExit(_signal, _reason)
  onClose()
end

function onConfigChanged()
  loadSettings()
  if isOpen then
    weather.refresh(cfg.weather_location, false, function()
      state.weather = weather.getState()
      renderIfOpen()
    end)
    refreshDynamicData()
    if activeTab == "wallpaper" and wallpaper.getDirectory() ~= state.wallDir then
      refreshWallpapers(true)
    end
    render()
  end
end

function update()
  if not isOpen then
    return
  end
  local nowMs = noctalia.nowMs()
  if (nowMs - lastUptimeReadMs) >= 15000 then
    lastUptimeReadMs = nowMs
    system.readUptime(function(up)
      state.uptimeText = up
      renderIfOpen()
    end)
  end

  if activeTab == "media" then
    if (nowMs - lastPlayersPollMs) >= 4000 then
      lastPlayersPollMs = nowMs
      refreshMediaPlayers()
    end
    if not volumeDragging and nowMs >= volumeHoldUntilMs then
      refreshPlayerVolume()
    end
  end

  refreshDynamicData()
  if not frameTicksActive then
    updateBongoPose(1)
  end
  syncFrameTicks()
  render()
end

function onFrameTick(deltaMs)
  if not isOpen then
    return
  end
  local dt = math.clamp((tonumber(deltaMs) or 16) / 1000, 0.004, 0.1)
  updateBongoPose(dt)

  local nowMs = noctalia.nowMs()
  if (nowMs - lastFrameRenderMs) < 140 then
    return
  end
  lastFrameRenderMs = nowMs

  refreshMediaSnapshot()
  syncFrameTicks()
  render()
end

function onKey(chord, pressed)
  if not pressed then
    return
  end
  local key = string.lower(chord)
  if key == "1" then
    selectTab("overview")
  elseif key == "2" then
    selectTab("media")
  elseif key == "3" then
    selectTab("performance")
  elseif key == "4" then
    selectTab("wallpaper")
  elseif key == "space" then
    media.toggle()
    syncFrameTicks()
  elseif activeTab == "wallpaper" then
    if key == "left" or key == "h" then
      actions.onWallPrev()
    elseif key == "right" or key == "l" or key == "j" then
      actions.onWallNext()
    elseif key == "r" then
      actions.onWallRandom()
    elseif key == "return" or key == "enter" or key == "kp_enter" then
      actions.onWallApplyFocused()
    end
  end
end

function onIpc(event, payload)
  if event == "tab" and type(payload) == "string" then
    local target = noctalia.string.trim(payload):lower()
    if VALID_TABS[target] then
      if isOpen then
        selectTab(target)
      else
        activeTab = target
        lastTab = target
      end
    end
  elseif event == "refresh" then
    weather.refresh(cfg.weather_location, true, function()
      state.weather = weather.getState()
      renderIfOpen()
    end)
    if isOpen then
      refreshDynamicData()
      render()
    end
  end
end

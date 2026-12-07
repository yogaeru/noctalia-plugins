--!nonstrict
-- Main dashboard panel orchestrator for Better Control Center.

local configMod = require("./state/config.luau")
local systemStoreMod = require("./state/system_store.luau")
local mediaStoreMod = require("./state/media_store.luau")
local registryMod = require("./tabs/registry.luau")
local navbar = require("./ui/navbar.luau")

local isOpen = false
local activeTabId = "overview"
local lastTabId = nil
local hoveredTabId = nil
local gpuMonActive = false
local frameTicksActive = false
local lastFrameRenderMs = 0

local render
local selectTab

local function renderIfOpen()
  if isOpen then
    render()
  end
end

local configStore = configMod.new()
local systemStore = systemStoreMod.new()
local mediaStore
local tabs

local function syncGpuMonitoring()
  local activeTab = tabs.byId[activeTabId]
  local want = isOpen and activeTab ~= nil and activeTab.usesGpuMonitoring == true
  if want ~= gpuMonActive then
    local ok = noctalia.setGpuMonitoring(want)
    if not want or ok then
      gpuMonActive = want
    end
  end
end

local function syncFrameTicks()
  local activeTab = tabs.byId[activeTabId]
  local hasBongo = configStore.cfg.show_mascot and activeTab ~= nil and activeTab.usesBongoMascot == true
  local want = isOpen and hasBongo and mediaStore.isPlaying()
  if want ~= frameTicksActive then
    frameTicksActive = want
    panel.setNeedsFrameTick(want)
  end
end

mediaStore = mediaStoreMod.new({
  renderIfOpen = renderIfOpen,
  syncFrameTicks = syncFrameTicks,
})

tabs = registryMod.create({
  config = configStore,
  system = systemStore,
  media = mediaStore,
  renderIfOpen = renderIfOpen,
  selectTab = function(tabId: string)
    selectTab(tabId)
  end,
})

selectTab = function(tabId: string)
  local tab = tabs.byId[tabId]
  if not tab or activeTabId == tabId then
    return
  end
  activeTabId = tabId
  lastTabId = tabId
  hoveredTabId = nil
  syncGpuMonitoring()
  if tab.onEnter then
    tab.onEnter()
  end
  syncFrameTicks()
  renderIfOpen()
end

local navActions = {
  onSelectTab = function(tabId: string)
    selectTab(tabId)
  end,
  onTabHover = function(tabId: string, entered: boolean)
    hoveredTabId = entered and tabId or nil
    renderIfOpen()
  end,
  onOpenSettings = function()
    noctalia.openSettings()
  end,
}

render = function()
  local navPos = configStore.cfg.navbar_position
  local navBar = navbar.build(tabs.list, activeTabId, navPos, hoveredTabId, configStore.appearance, navActions)
  local sep = ui.separator({ orientation = "horizontal", thickness = 1, color = "outline_variant/0.55" })

  local activeTab = tabs.byId[activeTabId] or tabs.list[1]
  local content = activeTab.render()

  local rootChildren
  if navPos == "bottom" then
    local navSection = ui.column({ key = "nav-section", flexGrow = 0, gap = 4 }, { sep, navBar })
    rootChildren = { content, navSection }
  else
    local navSection = ui.column({ key = "nav-section", flexGrow = 0, gap = 4 }, { navBar, sep })
    rootChildren = { navSection, content }
  end

  panel.render(ui.column({
    flexGrow = 1,
    gap = 10,
  }, rootChildren))
end

function onPlayerMenuSelect(actionId: string, _context)
  mediaStore.handlePlayerMenuSelect(actionId, activeTabId == "media")
end

function onOpen(context)
  isOpen = true
  configStore.load(tabs.validIds)

  local requested = type(context) == "string" and noctalia.string.trim(context):lower() or ""
  if tabs.validIds[requested] then
    activeTabId = requested
    lastTabId = requested
  elseif configStore.cfg.remember_last_tab and lastTabId and tabs.validIds[lastTabId] then
    activeTabId = lastTabId
  else
    activeTabId = configStore.cfg.default_tab
    lastTabId = activeTabId
  end

  hoveredTabId = nil

  systemStore.hydrate(configStore.cfg.disk_path, configStore.cfg.avatar_path, renderIfOpen)
  mediaStore.onOpen(activeTabId == "media")

  for _, tab in ipairs(tabs.list) do
    if tab.onOpen then
      tab.onOpen(tab.id == activeTabId)
    end
  end

  panel.setWantsSecondTicks(true)
  syncGpuMonitoring()
  syncFrameTicks()
  render()
end

function onClose()
  isOpen = false
  mediaStore.onClose()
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
  configStore.load(tabs.validIds)
  systemStore.refreshAvatar(configStore.cfg.avatar_path)
  if isOpen then
    systemStore.refresh(configStore.cfg.disk_path, configStore.cfg.avatar_path)
    mediaStore.refreshSnapshot(activeTabId == "media")
    for _, tab in ipairs(tabs.list) do
      if tab.onConfigChanged then
        tab.onConfigChanged(tab.id == activeTabId)
      end
    end
    syncFrameTicks()
    render()
  end
end

function update()
  if not isOpen then
    return
  end
  local nowMs = noctalia.nowMs()
  configStore.refreshAppearance()
  systemStore.tickUptime(nowMs, renderIfOpen)
  systemStore.refresh(configStore.cfg.disk_path, configStore.cfg.avatar_path)
  mediaStore.refreshSnapshot(activeTabId == "media")

  local activeTab = tabs.byId[activeTabId]
  if activeTab and activeTab.onTick then
    activeTab.onTick(nowMs)
  end

  if not frameTicksActive then
    mediaStore.updateBongoPose(1)
  end
  syncFrameTicks()
  render()
end

function onFrameTick(deltaMs)
  if not isOpen then
    return
  end
  local dt = math.clamp((tonumber(deltaMs) or 16) / 1000, 0.004, 0.1)
  mediaStore.updateBongoPose(dt)

  local nowMs = noctalia.nowMs()
  if (nowMs - lastFrameRenderMs) < 140 then
    return
  end
  lastFrameRenderMs = nowMs

  mediaStore.refreshSnapshot(activeTabId == "media")
  syncFrameTicks()
  render()
end

function onKey(chord, pressed)
  if not pressed then
    return
  end
  local key = string.lower(chord)
  local targetTabId = tabs.byShortcut[key]
  if targetTabId then
    selectTab(targetTabId)
    return
  end
  if key == "space" then
    mediaStore.togglePlay()
    return
  end
  local activeTab = tabs.byId[activeTabId]
  if activeTab and activeTab.onKey then
    activeTab.onKey(key)
  end
end

function onIpc(event, payload)
  if event == "tab" and type(payload) == "string" then
    local target = noctalia.string.trim(payload):lower()
    if tabs.validIds[target] then
      if isOpen then
        selectTab(target)
      else
        activeTabId = target
        lastTabId = target
      end
    end
  elseif event == "refresh" then
    for _, tab in ipairs(tabs.list) do
      if tab.onRefresh then
        tab.onRefresh()
      end
    end
    if isOpen then
      configStore.refreshAppearance()
      systemStore.refresh(configStore.cfg.disk_path, configStore.cfg.avatar_path)
      mediaStore.refreshSnapshot(activeTabId == "media")
      render()
    end
  end
end

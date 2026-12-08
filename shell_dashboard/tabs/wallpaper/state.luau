--!nonstrict
-- Wallpaper directory state, cursor/offset management, metadata probing, and theme actions.

local wallpaper = require("../../lib/wallpaper.luau")

local M = {}

local WALL_VISIBLE = 4

local function centeredWallOffset(idx: number, count: number): number
  if count > WALL_VISIBLE then
    return (idx - 2) % count
  end
  return 0
end

--- Create a new Wallpaper tab state store.
function M.new(deps)
  local store = {
    dir = "",
    items = {},
    offset = 0,
    focusIndex = 0,
    focusedMeta = nil,
    activePath = "",
    scheme = wallpaper.getActiveScheme(),
    visibleCount = WALL_VISIBLE,
  }

  local function syncFocusedMeta()
    local count = #store.items
    if count == 0 then
      store.focusedMeta = nil
      return
    end

    local idx = store.focusIndex or 0
    if idx < 1 or idx > count then
      idx = ((store.offset or 0) % count) + 1
    end
    local item = store.items[idx]
    if not item then
      store.focusedMeta = nil
      return
    end

    local targetPath = item.path
    store.focusedMeta = wallpaper.getMeta(targetPath, function(meta)
      local curCount = #store.items
      if curCount == 0 then
        return
      end
      local curIdx = store.focusIndex or 0
      if curIdx < 1 or curIdx > curCount then
        curIdx = ((store.offset or 0) % curCount) + 1
      end
      local curItem = store.items[curIdx]
      if curItem and curItem.path == targetPath then
        store.focusedMeta = meta
        deps.renderIfOpen()
      end
    end)
  end

  local function stepCursor(delta: number): boolean
    local count = #store.items
    if count <= 1 then
      if count == 1 and store.focusIndex ~= 1 then
        store.focusIndex = 1
        syncFocusedMeta()
        return true
      end
      return false
    end

    local visibleCount = math.min(count, WALL_VISIBLE)
    local offset = (store.offset or 0) % count
    local cur = store.focusIndex or 0
    if cur < 1 or cur > count then
      cur = offset + 1
    end

    local nextIdx = ((cur - 1 + delta) % count) + 1
    store.focusIndex = nextIdx

    if ((nextIdx - 1) - offset) % count >= visibleCount then
      if delta > 0 then
        store.offset = (nextIdx - visibleCount) % count
      else
        store.offset = (nextIdx - 1) % count
      end
    end

    syncFocusedMeta()
    return true
  end

  local function applySelection(path: string, idx: number?)
    store.activePath = path
    if type(idx) == "number" then
      store.focusIndex = idx
    end
    syncFocusedMeta()
    wallpaper.applyWallpaper(path)
    deps.system.refreshAvatar(deps.config.cfg.avatar_path)
    deps.renderIfOpen()
  end

  --- Rescan the wallpaper directory and synchronize focus/offset state.
  function store.refresh(focusActive: boolean?)
    local dir = wallpaper.getDirectory()
    local recursive = noctalia.getSetting("wallpaper.automation.recursive") == true
    local items = wallpaper.scan(dir, recursive)
    local active = wallpaper.getActiveWallpaper()

    store.dir = dir
    store.items = items
    store.activePath = active
    store.scheme = wallpaper.getActiveScheme()
    deps.config.setDarkMode(noctalia.isDarkMode())

    local count = #items
    if count == 0 then
      store.offset = 0
      store.focusIndex = 0
      store.focusedMeta = nil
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
      store.focusIndex = activeIdx
      store.offset = centeredWallOffset(activeIdx, count)
      syncFocusedMeta()
      return
    end

    local focus = store.focusIndex or 0
    if focus < 1 or focus > count then
      focus = if activeIdx > 0 then activeIdx else 1
    end
    store.focusIndex = focus

    if count <= WALL_VISIBLE then
      store.offset = 0
    else
      store.offset = (store.offset or 0) % count
    end
    syncFocusedMeta()
  end

  --- Sync live active wallpaper path and color scheme without rescanning files.
  function store.syncLiveStatus()
    store.scheme = wallpaper.getActiveScheme()
    store.activePath = wallpaper.getActiveWallpaper()
  end

  --- Prepare wallpaper list or sync metadata when entering the Wallpaper tab.
  function store.onEnter()
    if #store.items == 0 or store.dir == "" then
      store.refresh(true)
    else
      store.activePath = wallpaper.getActiveWallpaper()
      store.scheme = wallpaper.getActiveScheme()
      deps.config.setDarkMode(noctalia.isDarkMode())
      syncFocusedMeta()
    end
  end

  --- Rescan if Noctalia's configured wallpaper directory changed.
  function store.onConfigChanged()
    if wallpaper.getDirectory() ~= store.dir then
      store.refresh(true)
    end
  end

  function store.prev()
    if stepCursor(-1) then
      deps.renderIfOpen()
    end
  end

  function store.next()
    if stepCursor(1) then
      deps.renderIfOpen()
    end
  end

  function store.select(path: string, idx: number?)
    applySelection(path, idx)
  end

  function store.applyFocused()
    local count = #store.items
    if count == 0 then
      return
    end
    local idx = store.focusIndex or 0
    if idx < 1 or idx > count then
      idx = ((store.offset or 0) % count) + 1
    end
    local item = store.items[idx]
    if item then
      applySelection(item.path, idx)
    end
  end

  function store.random()
    local count = #store.items
    if count == 0 then
      return
    end
    local idx = 1
    if count > 1 then
      local cur = store.focusIndex or 0
      local activeIdx = 0
      if store.activePath ~= "" then
        for i, item in ipairs(store.items) do
          if item.path == store.activePath then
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
    store.offset = centeredWallOffset(idx, count)
    local chosen = store.items[idx]
    if chosen then
      applySelection(chosen.path, idx)
    end
  end

  function store.jumpActive()
    local count = #store.items
    if count == 0 or store.activePath == "" then
      return
    end
    for i, item in ipairs(store.items) do
      if item.path == store.activePath then
        store.focusIndex = i
        store.offset = centeredWallOffset(i, count)
        syncFocusedMeta()
        deps.renderIfOpen()
        return
      end
    end
  end

  function store.setSchemeByIndex(index, _text)
    local schemes = wallpaper.resolveSchemeList(store.scheme)
    local idx = math.clamp(math.floor((tonumber(index) or 0) + 1), 1, #schemes)
    local chosen = schemes[idx]
    if chosen then
      store.scheme = chosen.id
      wallpaper.setScheme(chosen.id)
      deps.renderIfOpen()
    end
  end

  function store.toggleTheme()
    local nextMode = if deps.config.appearance.isDarkMode then "light" else "dark"
    deps.config.setDarkMode(nextMode == "dark")
    wallpaper.setThemeMode(nextMode)
    deps.renderIfOpen()
  end

  function store.hardRefresh()
    wallpaper.clearMetaCache()
    store.refresh(true)
    deps.renderIfOpen()
  end

  return store
end

return M

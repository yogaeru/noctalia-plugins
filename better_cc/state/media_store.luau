--!nonstrict
-- MPRIS playback state, seek/volume interaction guards, player switcher, and Bongo Cat animation store.

local media = require("../lib/media.luau")

local M = {}

--- Create a new media playback and interaction store.
function M.new(host)
  local bongoBeatTimer = 0
  local bongoBeatLeft = true
  local bongoIdleElapsed = 0

  local seekHoldUntilMs = 0
  local volumeDragging = false
  local volumeHoldUntilMs = 0
  local lastVolumePushMs = 0
  local lastMediaBusName = ""
  local lastPlayersPollMs = 0
  local cachedPlayers = {}

  local store = {
    snapshot = media.snapshot(),
    artPath = nil,
    bongoPose = "idle",
    seekActive = false,
    seekValueMs = 0,
    seekPosText = "0:00",
    shuffle = false,
    loop = "None",
    volumePct = 100,
    volumeMuted = false,
    volumeAvailable = false,
    streamIndices = {},
  }

  local function syncPlayerMetaFromList(players)
    local match = nil
    for _, p in ipairs(players) do
      if p.busName == store.snapshot.busName then
        match = p
        break
      end
    end
    if not match and #players == 1 and store.snapshot.hasPlayer then
      match = players[1]
    end
    if not match then
      return
    end

    local nextShuffle = match.shuffle == true
    local nextLoop = match.loopStatus or "None"
    local changed = (nextShuffle ~= store.shuffle) or (nextLoop ~= store.loop)
    store.shuffle = nextShuffle
    store.loop = nextLoop
    if changed then
      host.renderIfOpen()
    end
  end

  --- Reset transient drag and hold timers.
  function store.resetInteractions()
    store.seekActive = false
    seekHoldUntilMs = 0
    volumeDragging = false
    volumeHoldUntilMs = 0
  end

  --- Return whether an MPRIS player is currently playing.
  function store.isPlaying(): boolean
    return store.snapshot.isPlaying == true
  end

  --- Query PulseAudio/PipeWire stream volume for the active player.
  function store.refreshVolume()
    local snap = store.snapshot
    local targetBus = snap.busName
    media.readPlayerVolume(snap, function(info)
      if targetBus ~= store.snapshot.busName then
        return
      end
      store.streamIndices = info.indices
      if volumeDragging or noctalia.nowMs() < volumeHoldUntilMs then
        return
      end
      local nextAvailable = info.available == true
      local nextPct = if nextAvailable then info.percent else store.volumePct
      local nextMuted = if nextAvailable then (info.muted == true) else false
      local changed = (nextAvailable ~= store.volumeAvailable)
        or (nextMuted ~= store.volumeMuted)
        or (nextAvailable and nextPct ~= store.volumePct)
      store.volumeAvailable = nextAvailable
      if nextAvailable then
        store.volumePct = nextPct
        store.volumeMuted = nextMuted
      else
        store.volumeMuted = false
      end
      if changed then
        host.renderIfOpen()
      end
    end)
  end

  --- Update current MPRIS snapshot, album art, seek readout, and player change state.
  function store.refreshSnapshot(isMediaTab: boolean?): boolean
    local snap = media.snapshot()
    store.snapshot = snap
    store.artPath = media.resolveArt(snap.artUrl, host.renderIfOpen)
    if not store.seekActive and noctalia.nowMs() >= seekHoldUntilMs then
      store.seekValueMs = snap.positionMs
      store.seekPosText = snap.posText
    end
    if snap.busName ~= lastMediaBusName then
      lastMediaBusName = snap.busName
      store.streamIndices = {}
      store.volumeAvailable = false
      if isMediaTab then
        store.refreshVolume()
        return true
      end
    end
    return false
  end

  --- Refresh the cached list of active MPRIS players and sync shuffle/loop flags.
  function store.refreshPlayers()
    media.listPlayers(function(players)
      cachedPlayers = players
      syncPlayerMetaFromList(players)
    end)
  end

  --- Advance Bongo Cat animation pose based on playback state and elapsed seconds.
  function store.updateBongoPose(dt: number)
    if store.snapshot.isPlaying then
      bongoIdleElapsed = 0
      bongoBeatTimer += dt
      if bongoBeatTimer >= 0.28 then
        bongoBeatTimer = 0
        bongoBeatLeft = not bongoBeatLeft
        store.bongoPose = bongoBeatLeft and "left" or "right"
      end
    else
      bongoIdleElapsed += dt
      if bongoIdleElapsed >= 5.0 then
        store.bongoPose = "sleep"
      elseif math.floor(bongoIdleElapsed * 2) % 9 == 0 then
        store.bongoPose = "blink"
      else
        store.bongoPose = "idle"
      end
    end
  end

  --- Initialize media state when the panel opens.
  function store.onOpen(isMediaTab: boolean)
    store.resetInteractions()
    store.refreshPlayers()
    lastPlayersPollMs = noctalia.nowMs()
    local refreshedVolume = store.refreshSnapshot(isMediaTab)
    if not refreshedVolume then
      store.refreshVolume()
    end
    store.updateBongoPose(0)
  end

  --- Clear active slider drags when the panel closes.
  function store.onClose()
    volumeDragging = false
  end

  --- Periodic 1-second media tab maintenance (player list and volume sync).
  function store.tickMediaTab(nowMs: number)
    if (nowMs - lastPlayersPollMs) >= 4000 then
      lastPlayersPollMs = nowMs
      store.refreshPlayers()
    end
    if not volumeDragging and nowMs >= volumeHoldUntilMs then
      store.refreshVolume()
    end
  end

  function store.togglePlay()
    media.toggle()
    host.syncFrameTicks()
  end

  function store.prevTrack()
    media.previous()
  end

  function store.nextTrack()
    media.next()
  end

  function store.stop()
    media.stop()
  end

  function store.toggleShuffle()
    local nextState = not store.shuffle
    store.shuffle = nextState
    media.setShuffle(nextState)
    host.renderIfOpen()
  end

  function store.cycleLoop()
    local cur = store.loop or "None"
    local nextLoop = if cur == "None" then "Playlist" elseif cur == "Playlist" then "Track" else "None"
    store.loop = nextLoop
    media.setLoopStatus(nextLoop)
    host.renderIfOpen()
  end

  function store.seekChange(val)
    local sec = math.max(0, math.floor((tonumber(val) or 0) + 0.5))
    local ms = sec * 1000
    if store.snapshot.lengthMs > 0 then
      ms = math.clamp(ms, 0, store.snapshot.lengthMs)
    end
    store.seekActive = true
    seekHoldUntilMs = noctalia.nowMs() + 900
    store.seekValueMs = ms
    store.seekPosText = media.formatDuration(ms)
    host.renderIfOpen()
  end

  function store.seekEnd()
    local target = store.seekValueMs
    store.seekActive = false
    seekHoldUntilMs = noctalia.nowMs() + 900
    media.seekMs(target)
    host.renderIfOpen()
  end

  function store.volumeChange(val)
    if not store.volumeAvailable or #store.streamIndices == 0 then
      return
    end
    local n = math.clamp(math.floor((tonumber(val) or 0) + 0.5), 0, 100)
    local now = noctalia.nowMs()
    volumeDragging = true
    volumeHoldUntilMs = now + 800
    store.volumePct = n
    if (now - lastVolumePushMs) >= 60 then
      lastVolumePushMs = now
      media.setPlayerVolume(store.streamIndices, n)
    end
    host.renderIfOpen()
  end

  function store.volumeEnd()
    local target = store.volumePct
    local now = noctalia.nowMs()
    volumeDragging = false
    volumeHoldUntilMs = now + 800
    lastVolumePushMs = now
    if #store.streamIndices > 0 then
      media.setPlayerVolume(store.streamIndices, target)
    end
    host.renderIfOpen()
  end

  function store.toggleMute()
    if not store.volumeAvailable or #store.streamIndices == 0 then
      return
    end
    local nextMuted = not store.volumeMuted
    store.volumeMuted = nextMuted
    volumeHoldUntilMs = noctalia.nowMs() + 600
    media.setPlayerMute(store.streamIndices, nextMuted, function()
      media.readPlayerVolume(store.snapshot, function(info)
        if not volumeDragging then
          store.streamIndices = info.indices
          store.volumeAvailable = info.available
          if info.available then
            store.volumePct = info.percent
            store.volumeMuted = info.muted
          end
          host.renderIfOpen()
        end
      end)
    end)
    host.renderIfOpen()
  end

  function store.nextPlayer()
    media.nextPlayer()
    store.refreshPlayers()
    store.refreshVolume()
  end

  function store.openPlayerMenu()
    local items: { any } = {
      { kind = "header", label = "Media Players" },
    }
    if #cachedPlayers > 0 then
      for _, p in ipairs(cachedPlayers) do
        local isCurrent = (p.busName == store.snapshot.busName)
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
      enabled = store.snapshot.hasPlayer,
    })

    panel.openContextMenu({
      items = items,
      onActivate = "onPlayerMenuSelect",
    })
  end

  function store.handlePlayerMenuSelect(actionId: string, isMediaTab: boolean)
    if actionId == "__next__" then
      media.nextPlayer()
    else
      media.selectPlayer(actionId, function()
        store.refreshSnapshot(isMediaTab)
        store.refreshPlayers()
        store.refreshVolume()
        host.renderIfOpen()
      end)
      return
    end
    store.refreshSnapshot(isMediaTab)
    store.refreshVolume()
    host.renderIfOpen()
  end

  return store
end

return M

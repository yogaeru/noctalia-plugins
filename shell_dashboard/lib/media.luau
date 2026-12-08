--!nonstrict
-- MPRIS media state, cover art caching, playback controls, and audio spectrum resampling.

local M = {}

local artState = {
  url = "",
  path = nil,
  prevPath = nil,
  gen = 0,
}
local artSeq = math.floor(noctalia.nowMs())

local iconCache = {}
local artDirReady = false
local artDirPath = nil

local function ensureArtDir(): string?
  if artDirReady and artDirPath then
    return artDirPath
  end
  local base = noctalia.pluginDataDir()
  if not base then
    return nil
  end
  local dir = base .. "/art"
  if not noctalia.mkdirAll(dir) then
    return nil
  end
  local entries = noctalia.listDir(dir)
  if entries then
    for _, fname in ipairs(entries) do
      if type(fname) == "string" and string.sub(fname, -4) == ".img" then
        noctalia.removeFile(dir .. "/" .. fname)
      end
    end
  end
  artDirPath = dir
  artDirReady = true
  return dir
end

function M.formatDuration(ms: number?): string
  local totalSec = math.max(0, math.floor((tonumber(ms) or 0) / 1000))
  local mins = math.floor(totalSec / 60)
  local secs = totalSec % 60
  return string.format("%d:%02d", mins, secs)
end

local function resolveAppIcon(desktopEntry: string?, identity: string?): string?
  local key = (desktopEntry or "") .. "|" .. (identity or "")
  if iconCache[key] ~= nil then
    return iconCache[key] ~= false and iconCache[key] or nil
  end

  local resolved = nil
  if desktopEntry and desktopEntry ~= "" then
    resolved = noctalia.appIconPath(desktopEntry, 20)
  end
  if not resolved and identity and identity ~= "" then
    resolved = noctalia.appIconPath(identity:lower(), 20) or noctalia.appIconPath(identity, 20)
  end

  iconCache[key] = resolved or false
  return resolved
end

--- Snapshot the active MPRIS player from `noctalia.mediaPlayer()`.
function M.snapshot()
  local p = noctalia.mediaPlayer()
  if not p then
    return {
      hasPlayer = false,
      status = "Stopped",
      isPlaying = false,
      title = noctalia.tr("media.no_track"),
      album = noctalia.tr("media.no_album"),
      artist = noctalia.tr("media.no_artist"),
      identity = noctalia.tr("media.no_player"),
      desktopEntry = "",
      busName = "",
      artUrl = "",
      positionMs = 0,
      lengthMs = 0,
      progress = 0,
      posText = "0:00",
      lenText = "0:00",
      appIconPath = nil,
    }
  end

  local artist = table.concat(p.artists or {}, ", ")
  local title = (p.title and p.title ~= "") and p.title or (p.identity ~= "" and p.identity or "Unknown Track")
  local album = p.album or ""
  local identity = (p.identity and p.identity ~= "") and p.identity or "Player"
  local posMs = math.max(0, tonumber(p.positionMs) or 0)
  local lenMs = math.max(0, tonumber(p.lengthMs) or 0)
  local progress = if lenMs > 0 then math.clamp(posMs / lenMs, 0, 1) else 0

  return {
    hasPlayer = true,
    status = p.status or "Stopped",
    isPlaying = p.status == "Playing",
    title = title,
    album = album,
    artist = artist,
    identity = identity,
    desktopEntry = p.desktopEntry or "",
    busName = p.busName or "",
    artUrl = p.artUrl or "",
    positionMs = posMs,
    lengthMs = lenMs,
    progress = progress,
    posText = M.formatDuration(posMs),
    lenText = M.formatDuration(lenMs),
    appIconPath = resolveAppIcon(p.desktopEntry, identity),
  }
end

--- Resolve local `file://` or download remote `http(s)://` album artwork into a local image path.
function M.resolveArt(artUrl: string?, onReady: () -> ()): string?
  local url = tostring(artUrl or "")
  if url == "" then
    artState.url = ""
    artState.path = nil
    return nil
  end

  if url == artState.url then
    if artState.path and noctalia.fileExists(artState.path) then
      return artState.path
    end
    return nil
  end

  artState.url = url
  artState.gen += 1
  local gen = artState.gen

  if url:sub(1, 7) == "file://" then
    local localPath = noctalia.string.urlDecode(url:sub(8))
    if localPath ~= "" and noctalia.fileExists(localPath) then
      artState.path = localPath
    else
      artState.path = nil
    end
    return artState.path
  end

  if url:sub(1, 7) == "http://" or url:sub(1, 8) == "https://" then
    local dir = ensureArtDir()
    if not dir then
      artState.path = nil
      return nil
    end
    artSeq = artSeq + 1
    local dest = string.format("%s/cover_%d.img", dir, artSeq)
    local prev = artState.path
    artState.path = nil

    noctalia.download(url, dest, function(success)
      if gen ~= artState.gen then
        noctalia.removeFile(dest)
        return
      end
      if success and noctalia.fileExists(dest) then
        if artState.prevPath and artState.prevPath ~= dest then
          noctalia.removeFile(artState.prevPath)
        end
        artState.prevPath = prev
        artState.path = dest
      else
        artState.path = nil
      end
      onReady()
    end)
    return nil
  end

  -- Plain absolute path without file:// scheme
  if noctalia.fileExists(url) then
    artState.path = url
    return url
  end

  artState.path = nil
  return nil
end

function M.toggle()
  noctalia.runAsync({ "noctalia", "msg", "media", "toggle" })
end

function M.next()
  noctalia.runAsync({ "noctalia", "msg", "media", "next" })
end

function M.previous()
  noctalia.runAsync({ "noctalia", "msg", "media", "previous" })
end

function M.stop()
  noctalia.runAsync({ "noctalia", "msg", "media", "stop" })
end

function M.nextPlayer()
  noctalia.runAsync({ "noctalia", "msg", "media", "next-player" })
end

function M.seekMs(positionMs: number)
  if not noctalia.commandExists("busctl") then
    return
  end
  local posUs = math.max(0, math.floor((tonumber(positionMs) or 0) * 1000))
  noctalia.runAsync({
    "busctl",
    "--user",
    "call",
    "dev.noctalia.Mpris",
    "/dev/noctalia/Mpris",
    "dev.noctalia.Mpris",
    "SetPositionActive",
    "x",
    tostring(posUs),
  })
end

function M.setShuffle(enabled: boolean)
  if not noctalia.commandExists("busctl") then
    return
  end
  noctalia.runAsync({
    "busctl",
    "--user",
    "call",
    "dev.noctalia.Mpris",
    "/dev/noctalia/Mpris",
    "dev.noctalia.Mpris",
    "SetShuffleActive",
    "b",
    enabled and "true" or "false",
  })
end

function M.setLoopStatus(status: string)
  if not noctalia.commandExists("busctl") then
    return
  end
  noctalia.runAsync({
    "busctl",
    "--user",
    "call",
    "dev.noctalia.Mpris",
    "/dev/noctalia/Mpris",
    "dev.noctalia.Mpris",
    "SetLoopStatusActive",
    "s",
    status,
  })
end

local function emptyVolumeInfo()
  return {
    available = false,
    indices = {},
    percent = 100,
    muted = false,
  }
end

local function normalizeToken(s: string?): string
  if type(s) ~= "string" then
    return ""
  end
  return noctalia.string.trim(s):lower()
end

local function readParentPid(pid: number): number?
  local content = noctalia.readFile("/proc/" .. tostring(pid) .. "/stat")
  if not content then
    return nil
  end
  local ppid = string.match(content, ".*%)%s+%S+%s+(%d+)")
  return ppid and tonumber(ppid) or nil
end

local function pidMatchesMpris(streamPid: number?, mprisPid: number?): boolean
  if not streamPid or not mprisPid then
    return false
  end
  if streamPid == mprisPid then
    return true
  end
  local cur: number? = streamPid
  for _ = 1, 3 do
    if not cur then
      return false
    end
    cur = readParentPid(cur)
    if cur == mprisPid then
      return true
    end
  end
  return false
end

local function extractStreamPercent(entry): number
  local volMap = entry.volume
  if type(volMap) ~= "table" then
    return 100
  end
  local sum = 0
  local count = 0
  for _, ch in pairs(volMap) do
    if type(ch) == "table" then
      local pctStr = type(ch.value_percent) == "string" and string.match(ch.value_percent, "(%d+)") or nil
      local pct = if pctStr
        then tonumber(pctStr)
        elseif ch.value ~= nil then math.floor(((tonumber(ch.value) or 0) / 65536) * 100 + 0.5)
        else nil
      if pct then
        sum = sum + pct
        count = count + 1
      end
    end
  end
  if count == 0 then
    return 100
  end
  return math.clamp(math.floor(sum / count + 0.5), 0, 100)
end

local function matchPlayerStreams(entries, player)
  local mprisPid = tonumber(string.match(player.busName or "", "%.instance(%d+)$"))
  local ident = normalizeToken(player.identity)
  local desk = normalizeToken(player.desktopEntry)
  local busApp = normalizeToken(string.match(player.busName or "", "^org%.mpris%.MediaPlayer2%.([^%.]+)"))

  local exactCandidates = {}
  local function addCandidate(val: string)
    if val ~= "" then
      table.insert(exactCandidates, val)
    end
  end
  addCandidate(ident)
  addCandidate(desk)
  if busApp ~= "" and not (busApp == "chromium" and ident ~= "" and ident ~= "chromium") then
    addCandidate(busApp)
  end

  local matched = {}
  local bestScore = 0

  for _, entry in ipairs(entries) do
    if type(entry) == "table" and entry.index then
      local props = if type(entry.properties) == "table" then entry.properties else {}
      if props["node.virtual"] ~= "true" then
        local fields = {}
        for _, propKey in ipairs({
          "application.name",
          "application.process.binary",
          "application.icon_name",
          "node.name",
        }) do
          local v = normalizeToken(props[propKey])
          if v ~= "" then
            table.insert(fields, v)
          end
        end

        if #fields > 0 then
          local score = 0
          local streamPid = tonumber(props["application.process.id"])
          if pidMatchesMpris(streamPid, mprisPid) then
            score = score + 100
          end

          local hasExact = false
          local hasSub = false
          for _, cand in ipairs(exactCandidates) do
            for _, f in ipairs(fields) do
              if f == cand then
                hasExact = true
                break
              elseif #cand >= 3 and #f >= 3 and (string.find(f, cand, 1, true) or string.find(cand, f, 1, true)) then
                hasSub = true
              end
            end
            if hasExact then
              break
            end
          end

          if hasExact then
            score = score + 80
          elseif hasSub then
            score = score + 40
          end

          if score > 0 then
            if score > bestScore then
              bestScore = score
            end
            table.insert(matched, { score = score, entry = entry })
          end
        end
      end
    end
  end

  if #matched == 0 then
    return emptyVolumeInfo()
  end

  local indices = {}
  local primary = nil
  local fallback = nil
  for _, item in ipairs(matched) do
    if item.score == bestScore then
      table.insert(indices, tonumber(item.entry.index) or item.entry.index)
      if not fallback then
        fallback = item.entry
      end
      if not primary and item.entry.corked ~= true then
        primary = item.entry
      end
    end
  end

  primary = primary or fallback
  if not primary then
    return emptyVolumeInfo()
  end

  return {
    available = true,
    indices = indices,
    percent = extractStreamPercent(primary),
    muted = primary.mute == true,
  }
end

function M.readPlayerVolume(player, onResult: (info: { available: boolean, indices: { number }, percent: number, muted: boolean }) -> ())
  if not player or not player.hasPlayer or not noctalia.commandExists("pactl") then
    onResult(emptyVolumeInfo())
    return
  end
  noctalia.runAsync({ "pactl", "--format=json", "list", "sink-inputs" }, function(res)
    if res.exitCode ~= 0 or not res.stdout then
      onResult(emptyVolumeInfo())
      return
    end
    local decoded = noctalia.json.decode(res.stdout)
    if type(decoded) ~= "table" then
      onResult(emptyVolumeInfo())
      return
    end
    onResult(matchPlayerStreams(decoded, player))
  end)
end

function M.setPlayerVolume(indices: { number }, percent: number)
  if not indices or #indices == 0 or not noctalia.commandExists("pactl") then
    return
  end
  local pctStr = string.format("%d%%", math.clamp(math.floor((tonumber(percent) or 100) + 0.5), 0, 100))
  for _, idx in ipairs(indices) do
    noctalia.runAsync({ "pactl", "set-sink-input-volume", tostring(idx), pctStr })
  end
end

function M.setPlayerMute(indices: { number }, muted: boolean, onDone: (() -> ())?)
  if not indices or #indices == 0 or not noctalia.commandExists("pactl") then
    return
  end
  local flag = muted and "1" or "0"
  local remaining = #indices
  for _, idx in ipairs(indices) do
    local ok = noctalia.runAsync({ "pactl", "set-sink-input-mute", tostring(idx), flag }, function()
      remaining = remaining - 1
      if remaining == 0 and onDone then
        onDone()
      end
    end)
    if not ok then
      remaining = remaining - 1
      if remaining == 0 and onDone then
        onDone()
      end
    end
  end
end

--- Fetch active MPRIS players from `dev.noctalia.Mpris` for menu selection and extra player controls.
function M.listPlayers(onResult: (players: { { busName: string, identity: string, status: string, title: string, shuffle: boolean, loopStatus: string, volume: number } }) -> ())
  if not noctalia.commandExists("busctl") then
    onResult({})
    return
  end

  noctalia.runAsync({
    "busctl",
    "--user",
    "--json=short",
    "call",
    "dev.noctalia.Mpris",
    "/dev/noctalia/Mpris",
    "dev.noctalia.Mpris",
    "GetPlayers",
  }, function(res)
    if res.exitCode ~= 0 then
      onResult({})
      return
    end
    local parsed = noctalia.json.decode(res.stdout)
    local rawList = type(parsed) == "table" and type(parsed.data) == "table" and parsed.data[1] or nil
    if type(rawList) ~= "table" then
      onResult({})
      return
    end

    local players = {}
    for _, entry in ipairs(rawList) do
      if type(entry) == "table" then
        local busName = entry.bus_name and entry.bus_name.data or ""
        local identity = entry.identity and entry.identity.data or ""
        local status = entry.playback_status and entry.playback_status.data or ""
        local title = entry.title and entry.title.data or ""
        local shuffle = (entry.shuffle and entry.shuffle.data == true)
        local loopStatus = (entry.loop_status and type(entry.loop_status.data) == "string") and entry.loop_status.data or "None"
        local volume = (entry.volume and tonumber(entry.volume.data)) or 1.0
        if busName ~= "" then
          table.insert(players, {
            busName = busName,
            identity = identity ~= "" and identity or busName,
            status = status,
            title = title,
            shuffle = shuffle,
            loopStatus = loopStatus,
            volume = math.clamp(volume, 0, 1),
          })
        end
      end
    end
    onResult(players)
  end)
end

function M.selectPlayer(busName: string, onDone: (() -> ())?)
  if not noctalia.commandExists("busctl") or not busName or busName == "" then
    return
  end
  noctalia.runAsync({
    "busctl",
    "--user",
    "call",
    "dev.noctalia.Mpris",
    "/dev/noctalia/Mpris",
    "dev.noctalia.Mpris",
    "SetActivePlayerPreference",
    "s",
    busName,
  }, function(_res)
    if onDone then
      onDone()
    end
  end)
end

return M

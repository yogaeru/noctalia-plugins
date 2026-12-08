--!nonstrict
-- Asynchronous weather fetcher using Open-Meteo with shell/IP location fallback and disk cache.

local M = {}

local CACHE_TTL_MS = 30 * 60 * 1000 -- 30 minutes
local MIN_RETRY_MS = 30 * 1000 -- avoid rapid retries on transient network failure

local state = {
  tempText = "--°C",
  condition = "Clear",
  glyph = "sun",
  locationLabel = "",
  feelsLike = nil,
  humidity = nil,
  windSpeed = nil,
  status = "idle", -- "idle" | "loading" | "ready" | "offline" | "error"
  fetchedAtMs = 0,
  lastAttemptMs = 0,
  locationKey = "",
}

local inflight = false
local diskLoaded = false

local WMO_MAP = {
  [0] = { day = "sun", night = "moon", text = "Clear" },
  [1] = { day = "sun", night = "moon", text = "Mostly Clear" },
  [2] = { day = "cloud-sun", night = "cloud", text = "Partly Cloudy" },
  [3] = { day = "cloud", night = "cloud", text = "Overcast" },
  [45] = { day = "cloud-fog", night = "cloud-fog", text = "Fog" },
  [48] = { day = "cloud-fog", night = "cloud-fog", text = "Rime Fog" },
  [51] = { day = "cloud-rain", night = "cloud-rain", text = "Light Drizzle" },
  [53] = { day = "cloud-rain", night = "cloud-rain", text = "Drizzle" },
  [55] = { day = "cloud-rain", night = "cloud-rain", text = "Dense Drizzle" },
  [56] = { day = "cloud-snow", night = "cloud-snow", text = "Freezing Drizzle" },
  [57] = { day = "cloud-snow", night = "cloud-snow", text = "Freezing Drizzle" },
  [61] = { day = "cloud-rain", night = "cloud-rain", text = "Light Rain" },
  [63] = { day = "cloud-rain", night = "cloud-rain", text = "Rain" },
  [65] = { day = "cloud-rain", night = "cloud-rain", text = "Heavy Rain" },
  [66] = { day = "cloud-snow", night = "cloud-snow", text = "Freezing Rain" },
  [67] = { day = "cloud-snow", night = "cloud-snow", text = "Freezing Rain" },
  [71] = { day = "cloud-snow", night = "cloud-snow", text = "Light Snow" },
  [73] = { day = "cloud-snow", night = "cloud-snow", text = "Snow" },
  [75] = { day = "cloud-snow", night = "cloud-snow", text = "Heavy Snow" },
  [77] = { day = "cloud-snow", night = "cloud-snow", text = "Snow Grains" },
  [80] = { day = "cloud-rain", night = "cloud-rain", text = "Showers" },
  [81] = { day = "cloud-rain", night = "cloud-rain", text = "Rain Showers" },
  [82] = { day = "cloud-rain", night = "cloud-rain", text = "Heavy Showers" },
  [85] = { day = "cloud-snow", night = "cloud-snow", text = "Snow Showers" },
  [86] = { day = "cloud-snow", night = "cloud-snow", text = "Heavy Snow" },
  [95] = { day = "cloud-storm", night = "cloud-storm", text = "Thunderstorm" },
  [96] = { day = "cloud-storm", night = "cloud-storm", text = "Storm + Hail" },
  [99] = { day = "cloud-storm", night = "cloud-storm", text = "Severe Storm" },
}

local function cacheFilePath(): string?
  local dir = noctalia.pluginDataDir()
  if not dir then
    return nil
  end
  return dir .. "/weather_cache.json"
end

local function saveCache()
  local path = cacheFilePath()
  if not path then
    return
  end
  local encoded = noctalia.json.encode({
    tempText = state.tempText,
    condition = state.condition,
    glyph = state.glyph,
    locationLabel = state.locationLabel,
    feelsLike = state.feelsLike,
    humidity = state.humidity,
    windSpeed = state.windSpeed,
    fetchedAtMs = state.fetchedAtMs,
    locationKey = state.locationKey,
  })
  if encoded then
    noctalia.writeFile(path, encoded)
  end
end

local function loadDiskCache()
  if diskLoaded then
    return
  end
  diskLoaded = true
  local path = cacheFilePath()
  if not path then
    return
  end
  local raw = noctalia.readFile(path)
  if not raw or raw == "" then
    return
  end
  local decoded = noctalia.json.decode(raw)
  if type(decoded) ~= "table" then
    return
  end
  if type(decoded.tempText) == "string" then
    state.tempText = decoded.tempText
    state.condition = decoded.condition or "Clear"
    state.glyph = decoded.glyph or "sun"
    state.locationLabel = decoded.locationLabel or ""
    state.feelsLike = decoded.feelsLike
    state.humidity = decoded.humidity
    state.windSpeed = decoded.windSpeed
    state.fetchedAtMs = tonumber(decoded.fetchedAtMs) or 0
    state.locationKey = decoded.locationKey or ""
    state.status = "ready"
  end
end

local function isImperial(): boolean
  local unit = noctalia.getSetting("weather.unit")
  return unit == "imperial"
end

local function activeLocationKey(locationOverride: string?): string
  local override = noctalia.string.trim(tostring(locationOverride or ""))
  if override ~= "" then
    return "city:" .. override
  end
  local shellAddr = noctalia.string.trim(tostring(noctalia.getSetting("location.address") or ""))
  if shellAddr ~= "" then
    return "city:" .. shellAddr
  end
  return "auto:ip"
end

local function fetchForecast(lat: number, lon: number, label: string, locKey: string, onUpdated: () -> ())
  local imperial = isImperial()
  local unitParam = if imperial then "fahrenheit" else "celsius"
  local windUnit = if imperial then "mph" else "kmh"
  local url = string.format(
    "https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day,wind_speed_10m&temperature_unit=%s&wind_speed_unit=%s",
    lat,
    lon,
    unitParam,
    windUnit
  )

  local ok = noctalia.http({ url = url }, function(resp)
    inflight = false
    if not resp.ok or resp.status < 200 or resp.status >= 300 then
      if state.status ~= "ready" then
        state.status = "error"
      end
      onUpdated()
      return
    end

    local parsed = noctalia.json.decode(resp.body)
    local cur = type(parsed) == "table" and parsed.current or nil
    
    if type(cur) ~= "table" or cur.temperature_2m == nil then
      if state.status ~= "ready" then
        state.status = "error"
      end
      onUpdated()
      return
    end

    local temp = math.floor(tonumber(cur.temperature_2m) + 0.5)
    local unitSuffix = if imperial then "°F" else "°C"
    local code = tonumber(cur.weather_code) or 0
    local isDay = (tonumber(cur.is_day) or 1) == 1
    local mapping = WMO_MAP[code] or { day = "cloud", night = "cloud", text = "Cloudy" }

    state.tempText = string.format("%d%s", temp, unitSuffix)
    state.condition = mapping.text
    state.glyph = if isDay then mapping.day else mapping.night
    state.locationLabel = label
    state.feelsLike = cur.apparent_temperature and string.format("%.0f%s", cur.apparent_temperature, unitSuffix) or nil
    state.humidity = cur.relative_humidity_2m and string.format("%.0f%%", cur.relative_humidity_2m) or nil
    state.windSpeed = cur.wind_speed_10m and string.format("%.0f %s", cur.wind_speed_10m, windUnit) or nil
    state.fetchedAtMs = noctalia.nowMs()
    state.locationKey = locKey
    state.status = "ready"

    saveCache()
    onUpdated()
  end)

  if not ok then
    inflight = false
    if state.status ~= "ready" then
      state.status = "error"
    end
    onUpdated()
  end
end

local function fetchByIp(locKey: string, onUpdated: () -> ())
  local ok = noctalia.http({ url = "https://get.geojs.io/v1/ip/geo.json" }, function(resp)
    if resp.ok and resp.status >= 200 and resp.status < 300 then
      local geo = noctalia.json.decode(resp.body)
      if type(geo) == "table" then
        local lat = tonumber(geo.latitude)
        local lon = tonumber(geo.longitude)
        if lat and lon then
          local city = tostring(geo.city or geo.region or "")
          fetchForecast(lat, lon, city, locKey, onUpdated)
          return
        end
      end
    end

    -- Fallback geolocation endpoint if geojs fails.
    local ok2 = noctalia.http({ url = "https://ipwho.is/" }, function(resp2)
      if resp2.ok and resp2.status >= 200 and resp2.status < 300 then
        local geo2 = noctalia.json.decode(resp2.body)
        if type(geo2) == "table" and geo2.success ~= false then
          local lat = tonumber(geo2.latitude)
          local lon = tonumber(geo2.longitude)
          if lat and lon then
            local city = tostring(geo2.city or geo2.region or "")
            fetchForecast(lat, lon, city, locKey, onUpdated)
            return
          end
        end
      end
      inflight = false
      if state.status ~= "ready" then
        state.status = "error"
      end
      onUpdated()
    end)

    if not ok2 then
      inflight = false
      if state.status ~= "ready" then
        state.status = "error"
      end
      onUpdated()
    end
  end)

  if not ok then
    inflight = false
    if state.status ~= "ready" then
      state.status = "error"
    end
    onUpdated()
  end
end

local function fetchByCity(cityQuery: string, locKey: string, onUpdated: () -> ())
  local url = string.format(
    "https://geocoding-api.open-meteo.com/v1/search?name=%s&count=1&language=en&format=json",
    noctalia.string.urlEncode(cityQuery)
  )
  local ok = noctalia.http({ url = url }, function(resp)
    if not resp.ok or resp.status < 200 or resp.status >= 300 then
      inflight = false
      if state.status ~= "ready" then
        state.status = "error"
      end
      onUpdated()
      return
    end
    local data = noctalia.json.decode(resp.body)
    local first = type(data) == "table" and type(data.results) == "table" and data.results[1] or nil
    if type(first) ~= "table" or not first.latitude or not first.longitude then
      inflight = false
      if state.status ~= "ready" then
        state.status = "error"
      end
      onUpdated()
      return
    end
    fetchForecast(tonumber(first.latitude), tonumber(first.longitude), tostring(first.name or cityQuery), locKey, onUpdated)
  end)

  if not ok then
    inflight = false
    if state.status ~= "ready" then
      state.status = "error"
    end
    onUpdated()
  end
end

function M.getState()
  loadDiskCache()
  return state
end

function M.refresh(locationOverride: string?, force: boolean?, onUpdated: () -> ())
  loadDiskCache()

  if noctalia.getSetting("shell.offline_mode") == true then
    if state.status ~= "ready" then
      state.status = "offline"
      state.condition = noctalia.tr("overview.offline")
      state.glyph = "cloud-fog"
    end
    onUpdated()
    return
  end

  if inflight then
    return
  end

  local now = noctalia.nowMs()
  local locKey = activeLocationKey(locationOverride)
  local unitTag = isImperial() and ":F" or ":C"
  local cacheKey = locKey .. unitTag
  local fresh = (state.status == "ready")
    and (state.locationKey == cacheKey)
    and ((now - state.fetchedAtMs) < CACHE_TTL_MS)

  if not force and fresh then
    return
  end

  if not force and state.lastAttemptMs > 0 and (now - state.lastAttemptMs) < MIN_RETRY_MS then
    return
  end

  inflight = true
  state.lastAttemptMs = now
  if state.status == "idle" then
    state.status = "loading"
  end

  if locKey:sub(1, 5) == "city:" then
    fetchByCity(locKey:sub(6), cacheKey, onUpdated)
  else
    fetchByIp(cacheKey, onUpdated)
  end
end

return M

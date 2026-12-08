--!nonstrict
-- System metrics, hardware info, distro metadata, uptime, and avatar state store.

local system = require("../lib/system.luau")

local M = {}

--- Create a new system telemetry and identity store.
function M.new()
  local lastUptimeReadMs = 0

  local store = {
    avatarPath = nil,
    distroName = "Linux",
    distroIcon = "terminal-2",
    compositorName = system.getCompositorName(),
    uptimeText = "up 0 minutes",
    sys = system.snapshot("/"),
    hw = system.getHardwareInfo(),
  }

  --- Re-resolve the profile avatar image path.
  function store.refreshAvatar(avatarSetting: string?)
    store.avatarPath = system.resolveAvatar(avatarSetting)
  end

  --- Take a fresh CPU/RAM/GPU/disk/network snapshot for the configured disk mount.
  function store.refreshSnapshot(diskPath: string?)
    store.sys = system.snapshot(diskPath or "/")
  end

  --- Refresh all synchronous system fields.
  function store.refresh(diskPath: string?, avatarSetting: string?)
    store.avatarPath = system.resolveAvatar(avatarSetting)
    store.distroName, store.distroIcon = system.getDistro()
    store.compositorName = system.getCompositorName()
    store.hw = system.getHardwareInfo()
    store.sys = system.snapshot(diskPath or "/")
  end

  --- Kick off initial async distro, hardware, and uptime probes on panel open.
  function store.hydrate(diskPath: string?, avatarSetting: string?, onUpdate: (() -> ())?)
    system.ensureDistro(function()
      store.distroName, store.distroIcon = system.getDistro()
      if onUpdate then
        onUpdate()
      end
    end)

    system.ensureHardwareInfo(function()
      store.hw = system.getHardwareInfo()
      if onUpdate then
        onUpdate()
      end
    end)

    system.readUptime(function(up)
      store.uptimeText = up
      if onUpdate then
        onUpdate()
      end
    end)
    lastUptimeReadMs = noctalia.nowMs()

    store.refresh(diskPath, avatarSetting)
  end

  --- Periodically refresh formatted uptime every 15 seconds while the panel is open.
  function store.tickUptime(nowMs: number, onUpdate: (() -> ())?)
    if (nowMs - lastUptimeReadMs) >= 15000 then
      lastUptimeReadMs = nowMs
      system.readUptime(function(up)
        store.uptimeText = up
        if onUpdate then
          onUpdate()
        end
      end)
    end
  end

  return store
end

return M

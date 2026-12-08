--!nonstrict
-- System info, avatar resolution, uptime, and hardware stat snapshots.

local M = {}

local cachedDistroName = nil
local cachedDistroIcon = "terminal-2"
local distroRequested = false

local hwInfo = {
	cpuModel = nil,
	gpuModel = nil,
	kernel = nil,
}
local hwRequested = false

local COMPOSITOR_LABELS = {
	umbriel = "Umbriel",
	hyprland = "Hyprland",
	niri = "Niri",
	sway = "Sway",
	mango = "Mango",
	dwl = "dwl",
	labwc = "labwc",
	kde = "KDE Plasma",
}

local function parseOsRelease(raw: string): (string, string)
	local pretty = raw:match('PRETTY_NAME="([^"]+)"') or raw:match("PRETTY_NAME=([^\r\n]+)")
	local name = raw:match('NAME="([^"]+)"') or raw:match("NAME=([^\r\n]+)")
	local id = (raw:match('^ID="?([%w_%-]+)"?') or raw:match('\nID="?([%w_%-]+)"?') or ""):lower()
	local display = pretty or name or "Linux"

	local icon = "terminal-2"
	if id:find("debian", 1, true) then
		icon = "brand-debian"
	elseif id:find("ubuntu", 1, true) then
		icon = "brand-ubuntu"
	end
	return display, icon
end

--- Read `/etc/os-release` once asynchronously and return cached distro name + glyph.
function M.getDistro()
	return cachedDistroName or "Linux", cachedDistroIcon
end

function M.ensureDistro(onReady: (() -> ())?)
	if distroRequested then
		return
	end
	distroRequested = true
	noctalia.readFileAsync("/etc/os-release", function(contents, _err)
		if contents and contents ~= "" then
			cachedDistroName, cachedDistroIcon = parseOsRelease(contents)
		else
			cachedDistroName = "Linux"
			cachedDistroIcon = "terminal-2"
		end
		if onReady then
			onReady()
		end
	end)
end

function M.getHardwareInfo()
	return hwInfo
end

function M.ensureHardwareInfo(onReady: (() -> ())?)
	if hwRequested then
		return
	end
	hwRequested = true

	noctalia.readFileAsync("/proc/cpuinfo", function(contents, _err)
		if contents and contents ~= "" then
			local model = contents:match("model name%s*:%s*([^\r\n]+)")
			if model then
				hwInfo.cpuModel = noctalia.string.trim((model:gsub("%s+", " ")))
				if onReady then
					onReady()
				end
			end
		end
	end)

	noctalia.readFileAsync("/proc/sys/kernel/osrelease", function(contents, _err)
		if contents and contents ~= "" then
			local rel = noctalia.string.trim(contents)
			if rel ~= "" then
				hwInfo.kernel = "Linux " .. rel
				if onReady then
					onReady()
				end
			end
		end
	end)

	local function queryLspci()
		if not noctalia.commandExists("lspci") then
			return
		end
		noctalia.runAsync({ "lspci" }, function(res)
			if res.exitCode ~= 0 or not res.stdout then
				return
			end
			for line in res.stdout:gmatch("[^\r\n]+") do
				if line:find("VGA", 1, true) or line:find("3D", 1, true) or line:find("Display", 1, true) then
					local bracketed = line:match("%[([^%]]+)%]")
					local afterColon = line:match(":%s*(.+)$")
					local name = bracketed or afterColon
					if name and name ~= "" then
						hwInfo.gpuModel = noctalia.string.trim(name)
						if onReady then
							onReady()
						end
						return
					end
				end
			end
		end)
	end

	if noctalia.commandExists("nvidia-smi") then
		noctalia.runAsync({ "nvidia-smi", "--query-gpu=name", "--format=csv,noheader" }, function(res)
			local line = res.exitCode == 0 and res.stdout and res.stdout:match("([^\r\n]+)") or nil
			if line and noctalia.string.trim(line) ~= "" then
				hwInfo.gpuModel = noctalia.string.trim(line)
				if onReady then
					onReady()
				end
			else
				queryLspci()
			end
		end)
	else
		queryLspci()
	end
end

--- Return a friendly display name for the active Wayland compositor.
function M.getCompositorName(): string
	local comp = noctalia.compositor.name()
	if comp and comp ~= "" and comp ~= "unknown" then
		return COMPOSITOR_LABELS[comp] or (comp:sub(1, 1):upper() .. comp:sub(2))
	end
	local desktop = noctalia.getenv("XDG_CURRENT_DESKTOP")
	if desktop and desktop ~= "" then
		return desktop
	end
	return "Wayland"
end

--- Format seconds into `"up X hours, Y minutes"` matching the reference overview card.
function M.formatUptime(seconds: number): string
	local total = math.max(0, math.floor(seconds or 0))
	local days = math.floor(total / 86400)
	local hours = math.floor((total % 86400) / 3600)
	local mins = math.floor((total % 3600) / 60)

	local parts = {}
	if days > 0 then
		table.insert(parts, string.format("%d %s", days, days == 1 and "day" or "days"))
	end
	if hours > 0 then
		table.insert(parts, string.format("%d %s", hours, hours == 1 and "hour" or "hours"))
	end
	if mins > 0 or #parts == 0 then
		table.insert(parts, string.format("%d %s", mins, mins == 1 and "minute" or "minutes"))
	end

	return "up " .. table.concat(parts, ", ")
end

--- Read `/proc/uptime` asynchronously.
function M.readUptime(onReady: (uptimeText: string) -> ())
	noctalia.readFileAsync("/proc/uptime", function(contents, _err)
		if not contents then
			return
		end
		local secs = tonumber(contents:match("^([%d%.]+)"))
		if secs then
			onReady(M.formatUptime(secs))
		end
	end)
end

local function checkImagePath(raw: any): string?
	if type(raw) ~= "string" or raw == "" then
		return nil
	end
	local expanded = noctalia.expandPath(raw)
	if expanded ~= "" and noctalia.fileExists(expanded) then
		return expanded
	end
	return nil
end

local function resolveActiveWallpaper(): string?
	local focused = noctalia.focusedOutputName()
	if type(focused) == "string" and focused ~= "" then
		local found = checkImagePath(noctalia.wallpaperPath(focused))
		if found then
			return found
		end
	end

	local outputs = noctalia.outputs()
	if type(outputs) == "table" then
		for _, out in ipairs(outputs) do
			if out.focused and type(out.name) == "string" and out.name ~= "" then
				local found = checkImagePath(noctalia.wallpaperPath(out.name))
				if found then
					return found
				end
			end
		end
		for _, out in ipairs(outputs) do
			if type(out.name) == "string" and out.name ~= "" then
				local found = checkImagePath(noctalia.wallpaperPath(out.name))
				if found then
					return found
				end
			end
		end
	end

	return checkImagePath(noctalia.getSetting("wallpaper.default.path"))
		or checkImagePath(noctalia.getSetting("wallpaper.last.path"))
end

--- Resolve user avatar from plugin setting, shell avatar setting, `~/.face`, or active wallpaper.
function M.resolveAvatar(configPath: string?): string?
	local candidates = {
		configPath,
		noctalia.getSetting("shell.avatar_path"),
		"~/.face",
		"~/.face.icon",
	}

	for _, raw in ipairs(candidates) do
		local found = checkImagePath(raw)
		if found then
			return found
		end
	end

	return resolveActiveWallpaper()
end

function M.formatGiB(mb: number?): string
	if mb == nil then
		return "--"
	end
	local gib = mb / 1024
	if gib >= 100 then
		return string.format("%.0fGiB", gib)
	end
	return string.format("%.1fGiB", gib)
end

function M.formatBytesGiB(bytes: number?): string
	if bytes == nil then
		return "--"
	end
	local gib = bytes / (1024 * 1024 * 1024)
	if gib >= 100 then
		return string.format("%.0fGiB", gib)
	elseif gib >= 10 then
		return string.format("%.1fGiB", gib)
	end
	return string.format("%.2fGiB", gib)
end

function M.formatGiBNum(mb: number?): string
	if mb == nil then
		return "--"
	end
	return string.format("%.1f", mb / 1024)
end

function M.formatBytesGBNum(bytes: number?): string
	if bytes == nil then
		return "--"
	end
	return string.format("%.1f", bytes / 1000000000)
end

function M.formatBytesGBCompact(bytes: number?): string
	if bytes == nil then
		return "--"
	end
	local gb = bytes / 1000000000
	if gb >= 1000 then
		return string.format("%.2fTB", gb / 1000)
	elseif gb >= 10 then
		return string.format("%.1fGB", gb)
	end
	return string.format("%.2fGB", gb)
end

local function computeDiskUsage(d: any): (number?, number?)
	if not d or (d.totalBytes or 0) <= 0 then
		return nil, nil
	end
	local avail = if d.availableBytes ~= nil then d.availableBytes else (d.freeBytes or 0)
	local used = math.max(0, d.totalBytes - avail)
	local usagePct = math.clamp((used / d.totalBytes) * 100, 0, 100)
	return used, usagePct
end

function M.formatRate(bytesPerSec: number?): string
	local rate = math.max(0, tonumber(bytesPerSec) or 0)
	if rate >= 1000000000 then
		return string.format("%.1f GB/s", rate / 1000000000)
	elseif rate >= 1000000 then
		return string.format("%.1f MB/s", rate / 1000000)
	elseif rate >= 1000 then
		return string.format("%.1f kB/s", rate / 1000)
	end
	return string.format("%.0f B/s", rate)
end

local function isSystemBootMount(path: string): boolean
	return path == "/boot" or path == "/boot/efi" or path == "/efi" or path:sub(1, 6) == "/boot/"
end

local function collectDisks(fallbackPath: string, fallbackDisk: any)
	local mounts = noctalia.diskMounts()
	local list = {}
	if type(mounts) == "table" then
		for _, m in ipairs(mounts) do
			if type(m.path) == "string" and m.path ~= "" and not isSystemBootMount(m.path) then
				local d = noctalia.diskStats(m.path)
				local used, usagePct = computeDiskUsage(d)
				if used and usagePct then
					table.insert(list, {
						path = m.path,
						usedBytes = used,
						totalBytes = d.totalBytes,
						usagePercent = usagePct,
					})
				end
			end
		end
	end
	if #list == 0 then
		local used, usagePct = computeDiskUsage(fallbackDisk)
		if used and usagePct then
			table.insert(list, {
				path = fallbackPath,
				usedBytes = used,
				totalBytes = fallbackDisk.totalBytes,
				usagePercent = usagePct,
			})
		end
	end
	table.sort(list, function(a, b)
		if a.path == "/" and b.path ~= "/" then
			return true
		elseif b.path == "/" and a.path ~= "/" then
			return false
		end
		return tostring(a.path) < tostring(b.path)
	end)
	return list
end

--- Collect normalized CPU, RAM, Swap, GPU, Network, and Disk stats without faking absent probes.
function M.snapshot(diskPath: string?)
	local stats = noctalia.systemStats()
	local targetPath = (type(diskPath) == "string" and diskPath ~= "") and diskPath or "/"
	local disk = noctalia.diskStats(targetPath)
	local resolvedMount = targetPath

	if disk == nil then
		local mounts = noctalia.diskMounts()
		if mounts and #mounts > 0 then
			resolvedMount = mounts[1].path
			disk = noctalia.diskStats(resolvedMount)
		end
	end

	local cpuUsage = stats and stats.cpu and stats.cpu.usagePercent or nil
	local cpuTemp = stats and stats.cpu and stats.cpu.tempC or nil
	local cpuFreqMhz = stats and stats.cpu and stats.cpu.freqMhz or nil
	local cpuMaxFreqMhz = stats and stats.cpu and stats.cpu.maxFreqMhz or nil

	local ramUsage = stats and stats.ram and stats.ram.usagePercent or nil
	local ramUsedMb = stats and stats.ram and stats.ram.usedMb or nil
	local ramTotalMb = stats and stats.ram and stats.ram.totalMb or nil

	local swapUsedMb = stats and stats.swap and stats.swap.usedMb or nil
	local swapTotalMb = stats and stats.swap and stats.swap.totalMb or nil

	local gpuTemp = stats and stats.gpu and stats.gpu.tempC or nil
	local gpuUsage = stats and stats.gpu and stats.gpu.usagePercent or nil
	local vramUsed = stats and stats.gpu and stats.gpu.vramUsedBytes or nil
	local vramTotal = stats and stats.gpu and stats.gpu.vramTotalBytes or nil

	local netRx = stats and stats.net and stats.net.rxBytesPerSec or 0
	local netTx = stats and stats.net and stats.net.txBytesPerSec or 0

	local diskTotalBytes = disk and disk.totalBytes or nil
	local diskFreeBytes = disk and disk.freeBytes or nil
	local diskUsedBytes, diskUsage = computeDiskUsage(disk)

	return {
		monitorAvailable = stats ~= nil,
		cpuUsage = cpuUsage,
		cpuTemp = cpuTemp,
		cpuFreqMhz = cpuFreqMhz,
		cpuMaxFreqMhz = cpuMaxFreqMhz,
		loadAvg = stats and stats.loadAvg or nil,
		ramUsage = ramUsage,
		ramUsedMb = ramUsedMb,
		ramTotalMb = ramTotalMb,
		swapUsedMb = swapUsedMb,
		swapTotalMb = swapTotalMb,
		gpuTemp = gpuTemp,
		gpuUsage = gpuUsage,
		vramUsedBytes = vramUsed,
		vramTotalBytes = vramTotal,
		netRxBytesPerSec = netRx,
		netTxBytesPerSec = netTx,
		diskPath = resolvedMount,
		diskUsage = diskUsage,
		diskUsedBytes = diskUsedBytes,
		diskTotalBytes = diskTotalBytes,
		diskFreeBytes = diskFreeBytes,
		disks = collectDisks(resolvedMount, disk),
	}
end

return M

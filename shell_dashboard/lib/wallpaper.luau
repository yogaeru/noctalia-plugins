--!nonstrict
-- Wallpaper directory scanner, active wallpaper/scheme lookup, and Noctalia theme controls.

local M = {}

local metaCache: { [string]: { ext: string, sizeText: string, resolution: string?, probed: boolean } } = {}

M.SCHEMES = {
	{ id = "m3-tonal-spot", label = "Tonal Spot" },
	{ id = "m3-content", label = "Content" },
	{ id = "m3-fruit-salad", label = "Fruit Salad" },
	{ id = "m3-rainbow", label = "Rainbow" },
	{ id = "m3-monochrome", label = "Monochrome" },
	{ id = "soft", label = "Soft" },
	{ id = "vibrant", label = "Vibrant" },
	{ id = "faithful", label = "Faithful" },
	{ id = "dysfunctional", label = "Dysfunctional" },
	{ id = "muted", label = "Muted" },
}

local IMAGE_EXTS = {
	png = true,
	jpg = true,
	jpeg = true,
	webp = true,
	bmp = true,
	gif = true,
	avif = true,
	jxl = true,
}

local function isImageFilename(name: string): boolean
	local ext = name:match("%.([^%.]+)$")
	if not ext then
		return false
	end
	return IMAGE_EXTS[ext:lower()] == true
end

function M.resolveSchemeList(activeScheme: string?)
	local list = {}
	local labels = {}
	local foundIdx: number? = nil
	local target = type(activeScheme) == "string" and noctalia.string.trim(activeScheme) or ""

	for i, item in ipairs(M.SCHEMES) do
		table.insert(list, item)
		table.insert(labels, item.label)
		if item.id == target then
			foundIdx = i - 1
		end
	end

	if target ~= "" and foundIdx == nil then
		table.insert(list, { id = target, label = target })
		table.insert(labels, target)
		foundIdx = #list - 1
	end

	return list, labels, (foundIdx or 0)
end

function M.basename(path: string?): string
	if type(path) ~= "string" or path == "" then
		return ""
	end
	local clean = path:gsub("/+$", "")
	local name = clean:match("([^/]+)$")
	return name or clean
end

function M.getDirectory(): string
	local dir = noctalia.wallpaperDirectory()
	if type(dir) == "string" and dir ~= "" then
		return noctalia.expandPath(dir)
	end
	local fallback = tostring(noctalia.getSetting("wallpaper.directory") or "")
	if fallback ~= "" then
		return noctalia.expandPath(fallback)
	end
	return ""
end

function M.getActiveWallpaper(): string
	local focused = noctalia.focusedOutputName()
	-- noctalia.notify("Focused output: " .. focused)
	
	if type(focused) == "string" and focused ~= "" then
		local p = noctalia.wallpaperPath(focused)
		if type(p) == "string" and p ~= "" then
			-- noctalia.notify("Wallpaper path: " .. p)
			return noctalia.expandPath(p)
		end
	end

	local outputs = noctalia.outputs()
	
	if type(outputs) == "table" then
		for _, out in ipairs(outputs) do
			if out.focused and type(out.name) == "string" and out.name ~= "" then
				local p = noctalia.wallpaperPath(out.name)
				
				-- noctalia.notify("Wallpaper path", p)
				
				if type(p) == "string" and p ~= "" then
					return noctalia.expandPath(p)
				end
			end
		end
		for _, out in ipairs(outputs) do
			if type(out.name) == "string" and out.name ~= "" then
				local p = noctalia.wallpaperPath(out.name)
				if type(p) == "string" and p ~= "" then
					return noctalia.expandPath(p)
				end
			end
		end
	end

	local def = noctalia.getSetting("wallpaper.default.path")
	if type(def) == "string" and def ~= "" then
		return noctalia.expandPath(def)
	end
	local last = noctalia.getSetting("wallpaper.last.path")
	if type(last) == "string" and last ~= "" then
		return noctalia.expandPath(last)
	end
	return ""
end -- End for getActiveWallpaper

function M.getActiveScheme(): string
	local scheme = noctalia.getSetting("theme.wallpaper_scheme")
	if type(scheme) == "string" and scheme ~= "" then
		return scheme
	end
	return "m3-tonal-spot"
end

function M.scan(dirPath: string?, recursive: boolean?): { { name: string, path: string } }
	local root = type(dirPath) == "string" and dirPath ~= "" and noctalia.expandPath(dirPath) or M.getDirectory()
	if root == "" then
		return {}
	end
	root = root:gsub("/+$", "")

	local items = {}
	local function walk(dir: string, depth: number)
		local entries = noctalia.listDir(dir)
		if not entries then
			return
		end
		for _, name in ipairs(entries) do
			if type(name) == "string" and name ~= "" and name:sub(1, 1) ~= "." then
				local full = dir .. "/" .. name
				if isImageFilename(name) then
					table.insert(items, { name = name, path = full })
				elseif recursive and depth < 3 then
					local info = noctalia.fileInfo(full)
					if info and info.isDir then
						walk(full, depth + 1)
					end
				end
			end
		end
	end

	walk(root, 0)
	table.sort(items, function(a, b)
		local la = a.name:lower()
		local lb = b.name:lower()
		if la ~= lb then
			return la < lb
		end
		return a.path < b.path
	end)
	return items
end

function M.applyWallpaper(path: string)
	if type(path) == "string" and path ~= "" then
		noctalia.setWallpaper(path)
	end
end

function M.setScheme(schemeId: string)
	if type(schemeId) == "string" and schemeId ~= "" then
		noctalia.runAsync({ "noctalia", "msg", "color-scheme-set", "wallpaper", schemeId })
	end
end

function M.setThemeMode(mode: string)
	if mode == "dark" or mode == "light" then
		noctalia.runAsync({ "noctalia", "msg", "theme-mode-set", mode })
	end
end

function M.clearMetaCache()
	metaCache = {}
end

function M.formatBytes(bytes: number?): string
	if type(bytes) ~= "number" or bytes <= 0 then
		return ""
	end
	if bytes < 1024 then
		return string.format("%d B", bytes)
	elseif bytes < 1048576 then
		return string.format("%.0f KB", bytes / 1024)
	elseif bytes < 1073741824 then
		return string.format("%.1f MB", bytes / 1048576)
	else
		return string.format("%.2f GB", bytes / 1073741824)
	end
end

function M.getExtension(name: string?): string
	if type(name) ~= "string" or name == "" then
		return ""
	end
	local ext = name:match("%.([^%.]+)$")
	return ext and ext:upper() or ""
end

function M.parseNameResolution(name: string?): string?
	if type(name) ~= "string" or name == "" then
		return nil
	end
	local w, h = name:match("(%d%d%d+)[xX](%d%d%d+)")
	if w and h then
		return string.format("%s × %s", w, h)
	end
	return nil
end

function M.getMeta(path: string?, onResolved: ((meta: any) -> ())?)
	if type(path) ~= "string" or path == "" then
		return nil
	end

	local entry = metaCache[path]
	if not entry then
		local name = M.basename(path)
		local info = noctalia.fileInfo(path)
		entry = {
			ext = M.getExtension(name),
			sizeText = info and M.formatBytes(info.size) or "",
			resolution = M.parseNameResolution(name),
			probed = false,
		}
		metaCache[path] = entry
	end

	if entry.resolution == nil and not entry.probed then
		entry.probed = true
		noctalia.runAsync({ "file", "-b", path }, function(res)
			if res and res.ok then
				local w, h = (res.stdout or ""):match("(%d%d%d+)%s*[xX]%s*(%d%d%d+)")
				if w and h then
					entry.resolution = string.format("%s × %s", w, h)
					if onResolved then
						onResolved(entry)
					end
				end
			end
		end)
	end

	return entry
end

return M

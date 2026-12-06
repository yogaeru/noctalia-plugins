--!nonstrict
-- Declarative UI builders for the navbar and Overview, Media, and Performance tabs.

local svg = require("./svg.luau")
local system = require("./system.luau")
local wallpaper = require("./wallpaper.luau")

local M = {}

local TABS = {
	{ id = "overview", labelKey = "tabs.overview", icon = "layout-dashboard", activeIcon = "layout-dashboard-filled" },
	{ id = "media", labelKey = "tabs.media", icon = "playlist", activeIcon = "playlist" },
	{ id = "performance", labelKey = "tabs.performance", icon = "gauge", activeIcon = "gauge-filled" },
	{ id = "wallpaper", labelKey = "tabs.wallpaper", icon = "photo", activeIcon = "photo-filled" },
}

local PALETTE_SWATCHES = {
	{ role = "surface", label = "Surface" },
	{ role = "on_surface", label = "On Surface" },
	{ role = "on_surface_variant", label = "On Surface Variant" },
	{ role = "primary", label = "Primary" },
	{ role = "secondary", label = "Secondary" },
	{ role = "tertiary", label = "Tertiary" },
	{ role = "primary_container", label = "Primary Container" },
	{ role = "error", label = "Error" },
}

local WEEKDAYS = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }

local function pct(v: number?): number
	if v == nil then
		return 0
	end
	return math.clamp(v / 100, 0, 1)
end

local function tempFrac(tempC: number?): number
	if tempC == nil then
		return 0
	end
	-- Map 20C..100C onto 0..1 for arc visualization
	return math.clamp((tempC - 20) / 80, 0, 1)
end

local function scaledRadius(state, base: number, maxRadius: number?): number
	local scale = state and state.cornerRadiusScale
	if scale == nil then
		scale = 1.0
	end
	local r = math.max(0, math.floor(base * scale + 0.5))
	if maxRadius then
		return math.min(maxRadius, r)
	end
	return r
end

local function cardFrame(state, props)
	props.fill = props.fill or "surface_container"
	props.radius = scaledRadius(state, 12)
	if state.cardBorders ~= false then
		props.border = "outline_variant/0.35"
		props.borderWidth = 1
	end
	return props
end

--- Build the top or bottom navigation bar with active tab underline/overline indicator.
function M.buildNavbar(activeTab: string, position: string, hoveredTab: string?, state, actions)
	local isBottom = (position == "bottom")
	local items = {}

	for _, tab in ipairs(TABS) do
		local isActive = (activeTab == tab.id)
		local isHover = (hoveredTab == tab.id)
		local fgColor = if isActive then "primary" elseif isHover then "on_surface" else "on_surface_variant"
		local iconName = if isActive then tab.activeIcon else tab.icon

		local indicator = ui.box({
			width = 76,
			height = 3,
			radius = scaledRadius(state, 2, 2),
			fill = isActive and "primary" or nil,
		})

		local inner = {
			ui.glyph({ name = iconName, size = 19, color = fgColor }),
			ui.label({
				text = noctalia.tr(tab.labelKey),
				fontSize = 13,
				fontWeight = isActive and "semibold" or "medium",
				color = fgColor,
			}),
		}

		local colChildren
		if isBottom then
			colChildren = { indicator, inner[1], inner[2] }
		else
			colChildren = { inner[1], inner[2], indicator }
		end

		table.insert(
			items,
			ui.column({
				key = "nav-" .. tab.id,
				flexGrow = 1,
				align = "center",
				justify = "center",
				gap = 3,
				paddingV = 2,
				radius = scaledRadius(state, 8),
				fill = isHover and not isActive and "surface_container/0.6" or nil,
				onClick = function()
					actions.onSelectTab(tab.id)
				end,
				onHover = function(entered)
					actions.onTabHover(tab.id, entered == "true")
				end,
			}, colChildren)
		)
	end

	-- Balance the right-side 32px settings button with a 32px left spacer so the 3 tabs center cleanly
	local navRow = ui.row({
		align = "center",
		gap = 4,
	}, {
		ui.spacer({ key = "nav-pad-left", width = 32, flexGrow = 0 }),
		ui.row({ flexGrow = 1, align = "center", gap = 4 }, items),
		ui.button({
			key = "nav-settings",
			glyph = "settings",
			glyphSize = 16,
			variant = "ghost",
			controlSize = "sm",
			width = 32,
			height = 32,
			flexGrow = 0,
			tooltip = "Plugin Settings",
			onClick = actions.onOpenSettings,
		}),
	})

	return navRow
end

local function buildWeatherCard(state, actions)
	local w = state.weather
	local tipLines = {}
	if w.locationLabel and w.locationLabel ~= "" then
		table.insert(tipLines, w.locationLabel)
	end
	if w.feelsLike then
		table.insert(tipLines, "Feels like " .. w.feelsLike)
	end
	if w.humidity then
		table.insert(tipLines, "Humidity " .. w.humidity)
	end
	if w.windSpeed then
		table.insert(tipLines, "Wind " .. w.windSpeed)
	end
	table.insert(tipLines, "Click to refresh")

	return ui.row(
		cardFrame(state, {
			width = 212,
			flexGrow = 0,
			paddingH = 16,
			paddingV = 14,
			gap = 12,
			align = "center",
			justify = "center",
			tooltip = table.concat(tipLines, " · "),
			onClick = actions.onRefreshWeather,
		}),
		{
			ui.glyph({
				name = w.glyph or "sun",
				size = 46,
				color = "primary",
			}),
			ui.column({
				flexGrow = 1,
				align = "center",
				justify = "center",
				gap = 2,
			}, {
				ui.label({
					text = w.tempText or "--°C",
					fontSize = 28,
					fontWeight = "bold",
					color = "primary",
					maxLines = 1,
				}),
				ui.label({
					text = w.condition or "",
					fontSize = 13,
					fontWeight = "medium",
					color = "on_surface_variant",
					maxLines = 1,
					textAlign = "center",
				}),
			}),
		}
	)
end

local function infoLine(glyphName: string, glyphColor: string, valueText: string)
	return ui.row({
		align = "center",
		gap = 8,
	}, {
		ui.glyph({ name = glyphName, size = 16, color = glyphColor }),
		ui.label({
			text = ":  " .. valueText,
			fontSize = 14,
			color = "on_surface",
			maxLines = 1,
			flexGrow = 1,
		}),
	})
end

local function buildProfileCard(state)
	local avatarRadius = if state.circularAvatar == true then 36 else scaledRadius(state, 12)
	local avatarNode
	if state.avatarPath then
		avatarNode = ui.image({
			path = state.avatarPath,
			width = 72,
			height = 72,
			radius = avatarRadius,
			fit = "cover",
			border = "primary/0.45",
			borderWidth = 2,
		})
	else
		avatarNode = ui.column({
			width = 72,
			height = 72,
			radius = avatarRadius,
			fill = "surface_container_high",
			border = "primary/0.45",
			borderWidth = 2,
			align = "center",
			justify = "center",
		}, {
			ui.glyph({ name = "user", size = 32, color = "primary" }),
		})
	end

	return ui.row(
		cardFrame(state, {
			flexGrow = 1,
			paddingH = 18,
			paddingV = 14,
			gap = 16,
			align = "center",
		}),
		{
			avatarNode,
			ui.column({
				flexGrow = 1,
				justify = "center",
				gap = 6,
			}, {
				infoLine(state.distroIcon or "terminal-2", "primary", state.distroName or "Linux"),
				infoLine("layers-intersect", "secondary", state.compositorName or "Wayland"),
				infoLine("clock", "tertiary", state.uptimeText or "up 0 minutes"),
			}),
		}
	)
end

local function buildClockCard(state)
	return ui.column(
		cardFrame(state, {
			width = 96,
			flexGrow = 0,
			padding = 12,
			align = "center",
			justify = "center",
			gap = 6,
		}),
		{
			ui.label({
				text = state.hourText or "00",
				fontSize = 36,
				fontWeight = "semibold",
				color = "primary",
				baseline = "textFixedHeight",
			}),
			ui.glyph({ name = "dots", size = 18, color = "primary" }),
			ui.label({
				text = state.minuteText or "00",
				fontSize = 36,
				fontWeight = "semibold",
				color = "primary",
				baseline = "textFixedHeight",
			}),
			ui.spacer({ height = 8 }),
			ui.label({
				text = state.dateShortText or "",
				fontSize = 13,
				fontWeight = "medium",
				color = "tertiary",
				maxLines = 1,
			}),
		}
	)
end

local function buildCalendarCard(state, actions)
	local cal = state.calendar
	local eventsMap = state.calendarEvents or {}

	local weekdayCells = {}
	for _, name in ipairs(WEEKDAYS) do
		table.insert(
			weekdayCells,
			ui.column({ flexGrow = 1, align = "center" }, {
				ui.label({
					text = name,
					fontSize = 12,
					fontWeight = "bold",
					color = "on_surface_variant",
					textAlign = "center",
					maxLines = 1,
				}),
			})
		)
	end

	local gridRows = {
		ui.row({ align = "center", justify = "space_between", gap = 4 }, {
			ui.button({
				glyph = "chevron-left",
				glyphSize = 15,
				variant = "ghost",
				width = 28,
				height = 26,
				tooltip = "Previous month",
				onClick = actions.onPrevMonth,
			}),
			ui.column({
				flexGrow = 1,
				align = "center",
				onClick = actions.onResetMonth,
				tooltip = "Jump to current month",
			}, {
				ui.label({
					text = cal.monthLabel,
					fontSize = 14,
					fontWeight = "semibold",
					color = "on_surface",
					textAlign = "center",
				}),
			}),
			ui.button({
				glyph = "chevron-right",
				glyphSize = 15,
				variant = "ghost",
				width = 28,
				height = 26,
				tooltip = "Next month",
				onClick = actions.onNextMonth,
			}),
		}),
		ui.row({ align = "center" }, weekdayCells),
	}

	for rIdx, week in ipairs(cal.rows) do
		local cells = {}
		for cIdx, cell in ipairs(week) do
			local dayEvents = eventsMap[cell.key]
			local hasEvents = (dayEvents ~= nil and #dayEvents > 0)
			local tip = hasEvents and table.concat(dayEvents, "\n") or nil

			local dayNode
			if cell.isToday then
				dayNode = ui.column({
					width = 28,
					height = 26,
					radius = scaledRadius(state, 8, 13),
					fill = "primary",
					align = "center",
					justify = "center",
					tooltip = tip,
				}, {
					ui.label({
						text = tostring(cell.day),
						fontSize = 13,
						fontWeight = "bold",
						color = "on_primary",
						textAlign = "center",
					}),
				})
			elseif hasEvents then
				dayNode = ui.column({
					width = 28,
					height = 26,
					radius = scaledRadius(state, 8, 13),
					fill = "secondary_container",
					border = "primary/0.45",
					borderWidth = 1,
					align = "center",
					justify = "center",
					tooltip = tip,
				}, {
					ui.label({
						text = tostring(cell.day),
						fontSize = 13,
						fontWeight = "semibold",
						color = "on_secondary_container",
						textAlign = "center",
					}),
				})
			else
				dayNode = ui.label({
					text = tostring(cell.day),
					fontSize = 13,
					fontWeight = "medium",
					color = cell.inMonth and "on_surface" or "on_surface_variant/0.45",
					textAlign = "center",
				})
			end

			table.insert(
				cells,
				ui.column({
					key = string.format("cal-%d-%d", rIdx, cIdx),
					flexGrow = 1,
					height = 26,
					align = "center",
					justify = "center",
				}, { dayNode })
			)
		end
		table.insert(gridRows, ui.row({ flexGrow = 1, align = "center" }, cells))
	end

	return ui.column(
		cardFrame(state, {
			flexGrow = 1,
			paddingH = 14,
			paddingV = 12,
			gap = 2,
		}),
		gridRows
	)
end

local function buildVerticalMeter(frac: number, color: string, glyph: string, tip: string, barRadius: number)
	local trackH = 220
	local fillH = math.max(8, math.floor(math.clamp(frac or 0, 0, 1) * trackH + 0.5))

	return ui.column({
		flexGrow = 1,
		align = "center",
		justify = "end",
		gap = 8,
		tooltip = tip,
	}, {
		ui.column({
			width = 10,
			height = trackH,
			radius = barRadius,
			fill = "surface_container_highest",
			justify = "end",
			align = "stretch",
		}, {
			ui.box({
				height = fillH,
				radius = barRadius,
				fill = color,
			}),
		}),
		ui.glyph({ name = glyph, size = 16, color = color }),
	})
end

local function buildResourceBarsCard(state, actions)
	local s = state.sys
	local cpuTip = string.format("CPU: %s", s.cpuUsage and string.format("%.0f%%", s.cpuUsage) or "N/A")
	local ramTip = string.format("RAM: %s / %s", system.formatGiB(s.ramUsedMb), system.formatGiB(s.ramTotalMb))
	local diskTip =
		string.format("Disk (%s): %s", s.diskPath or "/", s.diskUsage and string.format("%.0f%%", s.diskUsage) or "N/A")
	local barRadius = scaledRadius(state, 5, 5)

	return ui.row(
		cardFrame(state, {
			width = 104,
			flexGrow = 0,
			paddingH = 14,
			paddingV = 16,
			gap = 12,
			align = "center",
			justify = "center",
			tooltip = "Open Performance tab",
			onClick = actions.onGoPerformance,
		}),
		{
			buildVerticalMeter(pct(s.cpuUsage), "primary", "cpu", cpuTip, barRadius),
			buildVerticalMeter(pct(s.ramUsage), "secondary", "server", ramTip, barRadius),
			buildVerticalMeter(pct(s.diskUsage), "tertiary", "database", diskTip, barRadius),
		}
	)
end

local function buildArtCircle(
	artPath: string?,
	size: number,
	iconSize: number,
	translateY: number,
	onClick,
	tooltip: string?
)
	local half = math.floor(size / 2)
	if artPath then
		return ui.image({
			path = artPath,
			width = size,
			height = size,
			radius = half,
			fit = "cover",
			border = "outline_variant/0.4",
			borderWidth = 1,
			translateY = translateY,
			onClick = onClick,
			tooltip = tooltip,
		})
	end

	return ui.column({
		width = size,
		height = size,
		radius = half,
		fill = "surface_container_high",
		border = "outline_variant/0.5",
		borderWidth = 1,
		align = "center",
		justify = "center",
		translateY = translateY,
		onClick = onClick,
		tooltip = tooltip,
	}, {
		ui.glyph({ name = "music", size = iconSize, color = "primary" }),
	})
end

local function buildOverviewMediaCard(state, actions)
	local m = state.media
	local ringSize = 136
	local artSize = 112
	local ringPath = svg.mediaProgressRing(m.progress, ringSize)
	local showCat = state.showMascot == true
	local catPath = if showCat then svg.bongoCat(state.bongoPose, 150, 88) else nil

	local ringVisual
	if ringPath then
		ringVisual = ui.image({
			path = ringPath,
			width = ringSize,
			height = ringSize,
			fit = "contain",
		})
	else
		ringVisual = ui.box({
			width = ringSize,
			height = ringSize,
			radius = math.floor(ringSize / 2),
			border = "surface_container_highest",
			borderWidth = 4,
		})
	end

	local artComposite = ui.column({
		width = ringSize,
		align = "center",
	}, {
		ringVisual,
		ui.column({
			height = 1,
			width = ringSize,
			align = "center",
			justify = "start",
		}, {
			buildArtCircle(
				state.artPath,
				artSize,
				36,
				-math.floor((ringSize + artSize) / 2),
				actions.onGoMedia,
				"Open Media tab"
			),
		}),
	})

	local children = {
		artComposite,
		ui.column({
			align = "center",
			gap = 2,
			paddingH = 4,
		}, {
			ui.label({
				text = m.title,
				fontSize = 15,
				fontWeight = "semibold",
				color = "primary",
				maxLines = 1,
				maxWidth = 224,
				textAlign = "center",
			}),
			ui.label({
				text = (m.album ~= "" and m.album) or (m.hasPlayer and m.identity or noctalia.tr("overview.no_artist")),
				fontSize = 13,
				color = "on_surface",
				maxLines = 1,
				maxWidth = 224,
				textAlign = "center",
			}),
			ui.label({
				text = m.artist ~= "" and m.artist or " ",
				fontSize = 12,
				color = "on_surface_variant",
				maxLines = 1,
				maxWidth = 224,
				textAlign = "center",
			}),
		}),
		ui.row({
			align = "center",
			justify = "center",
			gap = 12,
		}, {
			ui.button({
				glyph = "player-skip-back-filled",
				glyphSize = 17,
				variant = "ghost",
				controlSize = "sm",
				width = 34,
				height = 32,
				enabled = m.hasPlayer,
				onClick = actions.onPrevTrack,
			}),
			ui.button({
				glyph = m.isPlaying and "player-pause-filled" or "player-play-filled",
				glyphSize = 19,
				variant = "ghost",
				controlSize = "sm",
				width = 38,
				height = 32,
				enabled = m.hasPlayer,
				onClick = actions.onTogglePlay,
			}),
			ui.button({
				glyph = "player-skip-forward-filled",
				glyphSize = 17,
				variant = "ghost",
				controlSize = "sm",
				width = 34,
				height = 32,
				enabled = m.hasPlayer,
				onClick = actions.onNextTrack,
			}),
		}),
	}

	if catPath then
		table.insert(
			children,
			ui.image({
				path = catPath,
				width = 150,
				height = 88,
				fit = "contain",
			})
		)
	end

	return ui.column(
		cardFrame(state, {
			key = "ov-media",
			width = 252,
			flexGrow = 0,
			paddingH = 14,
			paddingV = 12,
			align = "center",
			justify = showCat and "space_between" or "center",
			gap = showCat and 4 or 10,
		}),
		children
	)
end

--- Build the Overview/Home bento grid matching the reference dashboard.
function M.buildOverviewTab(state, actions)
	return ui.row({
		key = "tab-view-overview",
		flexGrow = 1,
		gap = 12,
		align = "stretch",
	}, {
		ui.column({
			key = "ov-left",
			flexGrow = 1,
			gap = 12,
		}, {
			ui.row({
				height = 116,
				gap = 12,
				align = "stretch",
			}, {
				buildWeatherCard(state, actions),
				buildProfileCard(state),
			}),
			ui.row({
				flexGrow = 1,
				gap = 12,
				align = "stretch",
			}, {
				buildClockCard(state),
				buildCalendarCard(state, actions),
				buildResourceBarsCard(state, actions),
			}),
		}),
		buildOverviewMediaCard(state, actions),
	})
end

--- Build the Media tab as a two-card bento deck (large cover art + full playback controls).
function M.buildMediaTab(state, actions)
	local m = state.media
	local showCat = state.showMascot == true
	local catPath = if showCat then svg.bongoCat(state.bongoPose, 124, 82) else nil

	local artRadius = scaledRadius(state, 10)
	local artNode
	if state.artPath then
		artNode = ui.image({
			path = state.artPath,
			width = 244,
			height = 244,
			radius = artRadius,
			fit = "cover",
			border = "outline_variant/0.45",
			borderWidth = 1,
		})
	else
		artNode = ui.column({
			width = 244,
			height = 244,
			radius = artRadius,
			fill = "surface_container_high",
			border = "outline_variant/0.45",
			borderWidth = 1,
			align = "center",
			justify = "center",
		}, {
			ui.glyph({ name = "disc", size = 72, color = "primary" }),
		})
	end

	local statusText = if m.hasPlayer
		then string.format("%s · %s", m.status, m.identity)
		else noctalia.tr("media.no_player")
	local statusPill = ui.row({
		height = 30,
		paddingH = 12,
		radius = scaledRadius(state, 12, 15),
		fill = "surface_container_high",
		gap = 7,
		align = "center",
		justify = "center",
	}, {
		ui.glyph({
			name = "point-filled",
			size = 10,
			color = m.isPlaying and "primary" or "on_surface_variant/0.5",
		}),
		ui.label({
			text = statusText,
			fontSize = 12,
			fontWeight = "medium",
			color = m.isPlaying and "on_surface" or "on_surface_variant",
			maxLines = 1,
		}),
	})

	local leftCard = ui.column(
		cardFrame(state, {
			key = "media-left",
			width = 288,
			flexGrow = 0,
			padding = 18,
			align = "center",
			justify = "center",
			gap = 14,
		}),
		{
			artNode,
			statusPill,
		}
	)

	local metaChildren = {
		ui.label({
			text = m.title,
			fontSize = 22,
			fontWeight = "bold",
			color = "primary",
			maxLines = 1,
		}),
		ui.label({
			text = m.artist ~= "" and m.artist or noctalia.tr("media.no_artist"),
			fontSize = 15,
			fontWeight = "medium",
			color = "on_surface",
			maxLines = 1,
		}),
	}
	if m.album ~= "" then
		table.insert(
			metaChildren,
			ui.label({
				text = m.album,
				fontSize = 13,
				color = "on_surface_variant",
				maxLines = 1,
			})
		)
	end

	local headerChildren = {
		ui.column({
			flexGrow = 1,
			justify = "center",
			gap = 4,
		}, metaChildren),
	}
	if catPath then
		table.insert(
			headerChildren,
			ui.image({
				path = catPath,
				width = 124,
				height = 82,
				fit = "contain",
			})
		)
	end

	local headerRow = ui.row({
		align = "center",
		justify = "space_between",
		gap = 14,
	}, headerChildren)

	local maxSec = math.max(1, math.floor(m.lengthMs / 1000))
	local sliderSec = math.clamp(math.floor((state.seekValueMs or m.positionMs) / 1000), 0, maxSec)
	local posLabel = state.seekPosText or m.posText

	local seekSection = ui.column({ gap = 4 }, {
		ui.slider({
			key = "media-seek",
			min = 0,
			max = maxSec,
			step = 1,
			value = sliderSec,
			controlSize = "sm",
			enabled = m.hasPlayer and m.lengthMs > 0,
			onChange = actions.onSeekChange,
			onDragEnd = actions.onSeekEnd,
		}),
		ui.row({
			justify = "space_between",
			align = "center",
		}, {
			ui.label({ text = posLabel, fontSize = 12, fontWeight = "medium", color = "on_surface_variant" }),
			ui.label({ text = m.lenText, fontSize = 12, fontWeight = "medium", color = "on_surface_variant" }),
		}),
	})

	local loopStatus = state.mediaLoop or "None"
	local loopGlyph = if loopStatus == "Track"
		then "repeat-once"
		elseif loopStatus == "Playlist" then "repeat"
		else "repeat-off"

	local transportRow = ui.row({
		align = "center",
		justify = "center",
		gap = 14,
		paddingV = 2,
	}, {
		ui.button({
			key = "media-shuffle",
			glyph = "arrows-shuffle",
			glyphSize = 17,
			variant = state.mediaShuffle and "primary" or "ghost",
			width = 38,
			height = 38,
			enabled = m.hasPlayer,
			tooltip = "Shuffle",
			onClick = actions.onToggleShuffle,
		}),
		ui.button({
			glyph = "player-skip-back-filled",
			glyphSize = 21,
			variant = "ghost",
			width = 42,
			height = 42,
			enabled = m.hasPlayer,
			onClick = actions.onPrevTrack,
		}),
		ui.button({
			glyph = m.isPlaying and "player-pause-filled" or "player-play-filled",
			glyphSize = 25,
			variant = "primary",
			width = 54,
			height = 54,
			enabled = m.hasPlayer,
			onClick = actions.onTogglePlay,
		}),
		ui.button({
			glyph = "player-skip-forward-filled",
			glyphSize = 21,
			variant = "ghost",
			width = 42,
			height = 42,
			enabled = m.hasPlayer,
			onClick = actions.onNextTrack,
		}),
		ui.button({
			key = "media-loop",
			glyph = loopGlyph,
			glyphSize = 17,
			variant = (loopStatus ~= "None") and "primary" or "ghost",
			width = 38,
			height = 38,
			enabled = m.hasPlayer,
			tooltip = "Repeat: " .. loopStatus,
			onClick = actions.onCycleLoop,
		}),
	})

	local volAvailable = state.mediaVolumeAvailable == true
	local volVal = math.clamp(math.floor((state.mediaVolumePct or 100) + 0.5), 0, 100)
	local volMuted = state.mediaVolumeMuted == true
	local volGlyph = if not volAvailable
			or volMuted
			or volVal == 0
		then "volume-off"
		elseif volVal < 50 then "volume-2"
		else "volume"

	local bottomRow = ui.row({
		align = "center",
		justify = "space_between",
		gap = 12,
	}, {
		ui.row({
			align = "center",
			gap = 8,
		}, {
			ui.button({
				key = "media-switch-player",
				glyph = "switch-horizontal",
				glyphSize = 16,
				variant = "secondary",
				width = 36,
				height = 32,
				tooltip = noctalia.tr("media.switch_player"),
				onClick = actions.onNextPlayer,
				onRightClick = actions.onOpenPlayerMenu,
			}),
			ui.button({
				key = "media-player-pill",
				glyph = "disc",
				glyphSize = 16,
				text = m.identity,
				fontSize = 13,
				variant = "secondary",
				controlSize = "sm",
				height = 32,
				tooltip = "Click to cycle · Right-click to select player",
				onClick = actions.onNextPlayer,
				onRightClick = actions.onOpenPlayerMenu,
			}),
			ui.button({
				key = "media-stop",
				glyph = "trash",
				glyphSize = 16,
				variant = "secondary",
				width = 36,
				height = 32,
				tooltip = noctalia.tr("media.stop"),
				enabled = m.hasPlayer,
				onClick = actions.onStop,
			}),
		}),
		ui.row({
			width = 200,
			align = "center",
			gap = 6,
		}, {
			ui.button({
				key = "media-mute",
				glyph = volGlyph,
				glyphSize = 17,
				width = 28,
				height = 28,
				variant = "ghost",
				enabled = volAvailable,
				tooltip = if not volAvailable
					then "No active audio stream"
					elseif volMuted then ("Unmute " .. m.identity)
					else ("Mute " .. m.identity),
				onClick = actions.onToggleMute,
			}),
			ui.slider({
				key = "media-volume",
				flexGrow = 1,
				min = 0,
				max = 100,
				step = 2,
				value = volVal,
				controlSize = "sm",
				enabled = volAvailable,
				onChange = actions.onVolumeChange,
				onDragEnd = actions.onVolumeEnd,
			}),
			ui.label({
				text = if volAvailable then string.format("%d%%", volVal) else "--",
				width = 38,
				fontSize = 12,
				fontWeight = "medium",
				color = "on_surface_variant",
				textAlign = "end",
			}),
		}),
	})

	local rightCard = ui.column(
		cardFrame(state, {
			key = "media-right",
			flexGrow = 1,
			paddingH = 26,
			paddingV = 22,
			justify = "space_between",
			gap = 12,
		}),
		{
			headerRow,
			seekSection,
			transportRow,
			ui.separator({ orientation = "horizontal", thickness = 1, color = "outline_variant/0.35" }),
			bottomRow,
		}
	)

	return ui.row({
		key = "tab-view-media",
		flexGrow = 1,
		gap = 12,
		align = "stretch",
	}, {
		leftCard,
		rightCard,
	})
end

local function perfLine(glyph: string, text: string)
	return ui.row({
		align = "center",
		gap = 8,
	}, {
		ui.glyph({ name = glyph, size = 15, color = "on_surface_variant" }),
		ui.label({
			text = text,
			fontSize = 13,
			color = "on_surface",
			maxLines = 1,
			maxWidth = 385,
			flexGrow = 1,
		}),
	})
end

--- Build the Performance tab: 3 signature dual-arc gauges above compact System and Network/Storage cards.
function M.buildPerformanceTab(state)
	local s = state.sys
	local hw = state.hw or {}
	local na = noctalia.tr("performance.na")

	-- 1. GPU Gauge (top-left)
	local gpuTempText = s.gpuTemp and string.format("%.0f°C", s.gpuTemp) or na
	local gpuUsageText = s.gpuUsage and string.format("%.0f%%", s.gpuUsage) or na
	local gpuSvg = svg.dualGauge("gpu", {
		width = 216,
		height = 194,
		cx = 96,
		cy = 96,
		radius = 74,
		strokeWidth = 10,
		topFrac = pct(s.gpuUsage),
		bottomFrac = tempFrac(s.gpuTemp),
		topRole = "tertiary",
		bottomRole = "primary",
		centerValue = gpuTempText,
		centerLabel = noctalia.tr("performance.gpu_temp"),
		cornerValue = gpuUsageText,
		cornerLabel = noctalia.tr("performance.usage"),
		centerValueSize = 28,
		centerLabelSize = 12,
		cornerValueSize = 15,
		cornerLabelSize = 11,
	})

	local vramSub = (s.vramUsedBytes and s.vramTotalBytes)
			and string.format(
				"VRAM %s / %s GiB",
				system.formatGiBNum((s.vramUsedBytes or 0) / (1024 * 1024)),
				system.formatGiBNum((s.vramTotalBytes or 0) / (1024 * 1024))
			)
		or "GPU"
	local gpuTip = string.format(
		"GPU Temp: %s · Usage: %s · VRAM: %s / %s",
		gpuTempText,
		gpuUsageText,
		system.formatBytesGiB(s.vramUsedBytes),
		system.formatBytesGiB(s.vramTotalBytes)
	)

	-- 2. CPU Hero Gauge (top-center)
	local cpuTempText = s.cpuTemp and string.format("%.0f°C", s.cpuTemp) or na
	local cpuUsageText = s.cpuUsage and string.format("%.0f%%", s.cpuUsage) or na
	local cpuSvg = svg.dualGauge("cpu", {
		width = 240,
		height = 204,
		cx = 108,
		cy = 102,
		radius = 82,
		strokeWidth = 11,
		topFrac = pct(s.cpuUsage),
		bottomFrac = tempFrac(s.cpuTemp),
		topRole = "tertiary",
		bottomRole = "primary",
		centerValue = cpuTempText,
		centerLabel = noctalia.tr("performance.cpu_temp"),
		cornerValue = cpuUsageText,
		cornerLabel = noctalia.tr("performance.usage"),
		centerValueSize = 32,
		centerLabelSize = 13,
		cornerValueSize = 16,
		cornerLabelSize = 11,
	})

	local cpuSubParts = {}
	if s.cpuFreqMhz then
		table.insert(cpuSubParts, string.format("%.2f GHz", s.cpuFreqMhz / 1000))
	end
	if s.loadAvg and s.loadAvg[1] then
		table.insert(cpuSubParts, string.format("Load %.2f", s.loadAvg[1]))
	end
	local cpuSub = #cpuSubParts > 0 and table.concat(cpuSubParts, " · ") or "CPU"
	local cpuTip = string.format("CPU Temp: %s · Usage: %s · %s", cpuTempText, cpuUsageText, cpuSub)

	-- 3. Memory & Storage Gauge (top-right)
	local memText = system.formatGiB(s.ramUsedMb)
	local diskCompactText = system.formatBytesGBCompact(s.diskUsedBytes)
	local memSvg = svg.dualGauge("mem", {
		width = 216,
		height = 194,
		cx = 96,
		cy = 96,
		radius = 74,
		strokeWidth = 10,
		topFrac = pct(s.ramUsage),
		bottomFrac = pct(s.diskUsage),
		topRole = "secondary",
		bottomRole = "primary",
		centerValue = memText,
		centerLabel = noctalia.tr("performance.memory"),
		cornerValue = diskCompactText,
		cornerLabel = noctalia.tr("performance.storage"),
		centerValueSize = 27,
		centerLabelSize = 12,
		cornerValueSize = 15,
		cornerLabelSize = 11,
	})

	local memSub = (s.ramUsedMb and s.ramTotalMb and s.ramUsage)
			and string.format(
				"%s / %s GiB · %.0f%%",
				system.formatGiBNum(s.ramUsedMb),
				system.formatGiBNum(s.ramTotalMb),
				s.ramUsage
			)
		or "Memory"
	local memTip = string.format(
		"RAM: %s · Swap: %s / %s · Root (%s): %s / %s GB (%.0f%%)",
		memSub,
		system.formatGiB(s.swapUsedMb),
		system.formatGiB(s.swapTotalMb),
		s.diskPath or "/",
		system.formatBytesGBNum(s.diskUsedBytes),
		system.formatBytesGBNum(s.diskTotalBytes),
		s.diskUsage or 0
	)

	local gaugesRow = ui.row({
		key = "perf-gauges-row",
		height = 228,
		align = "center",
		justify = "center",
		gap = 28,
	}, {
		ui.column(
			{ key = "perf-gpu", flexGrow = 0, align = "center", justify = "center", gap = 2, tooltip = gpuTip },
			{
				gpuSvg and ui.image({ path = gpuSvg, width = 216, height = 194, fit = "contain" })
					or ui.label({ text = "GPU: " .. gpuTempText }),
				ui.label({
					text = vramSub,
					fontSize = 12,
					fontWeight = "medium",
					color = "on_surface_variant",
					maxLines = 1,
				}),
			}
		),
		ui.column(
			{ key = "perf-cpu", flexGrow = 0, align = "center", justify = "center", gap = 2, tooltip = cpuTip },
			{
				cpuSvg and ui.image({ path = cpuSvg, width = 240, height = 204, fit = "contain" })
					or ui.label({ text = "CPU: " .. cpuTempText }),
				ui.label({
					text = cpuSub,
					fontSize = 12,
					fontWeight = "medium",
					color = "on_surface_variant",
					maxLines = 1,
				}),
			}
		),
		ui.column(
			{ key = "perf-mem", flexGrow = 0, align = "center", justify = "center", gap = 2, tooltip = memTip },
			{
				memSvg and ui.image({ path = memSvg, width = 216, height = 194, fit = "contain" })
					or ui.label({ text = "RAM: " .. memText }),
				ui.label({
					text = memSub,
					fontSize = 12,
					fontWeight = "medium",
					color = "on_surface_variant",
					maxLines = 1,
				}),
			}
		),
	})

	-- 4. Bottom-left System info card
	local sysLines = {
		ui.label({
			text = noctalia.tr("performance.system"),
			fontSize = 14,
			fontWeight = "bold",
			color = "primary",
		}),
	}
	if hw.cpuModel and hw.cpuModel ~= "" then
		table.insert(sysLines, perfLine("gauge", hw.cpuModel))
	end
	if hw.gpuModel and hw.gpuModel ~= "" then
		table.insert(sysLines, perfLine("device-desktop", hw.gpuModel))
	end
	local osText = (hw.kernel and hw.kernel ~= "") and string.format("%s · %s", state.distroName or "Linux", hw.kernel)
		or (state.distroName or "Linux")
	table.insert(sysLines, perfLine(state.distroIcon or "terminal-2", osText))

	local upStr = state.uptimeText or "up 0 minutes"
	local upDisplay = upStr:sub(1, 1):upper() .. upStr:sub(2)
	table.insert(
		sysLines,
		perfLine("app-window", string.format("%s · %s", state.compositorName or "Wayland", upDisplay))
	)

	if s.loadAvg and #s.loadAvg >= 3 then
		table.insert(
			sysLines,
			perfLine("activity", string.format("Load: %.2f / %.2f / %.2f", s.loadAvg[1], s.loadAvg[2], s.loadAvg[3]))
		)
	end

	local sysCard = ui.column(
		cardFrame(state, {
			key = "perf-sys-card",
			flexGrow = 1,
			paddingH = 16,
			paddingV = 12,
			gap = 6,
			justify = "center",
		}),
		sysLines
	)

	-- 5. Bottom-right Network & Storage card
	local resLines = {
		ui.label({
			text = noctalia.tr("performance.network_storage"),
			fontSize = 14,
			fontWeight = "bold",
			color = "primary",
		}),
		ui.row({
			align = "center",
			justify = "space_between",
			gap = 8,
		}, {
			ui.row({ align = "center", gap = 8 }, {
				ui.glyph({ name = "world", size = 15, color = "on_surface_variant" }),
				ui.label({ text = noctalia.tr("performance.network"), fontSize = 13, color = "on_surface_variant" }),
			}),
			ui.row({ align = "center", gap = 12 }, {
				ui.row({ align = "center", gap = 4 }, {
					ui.glyph({ name = "arrow-down", size = 14, color = "tertiary" }),
					ui.label({
						text = system.formatRate(s.netRxBytesPerSec),
						fontSize = 13,
						fontWeight = "medium",
						color = "tertiary",
					}),
				}),
				ui.row({ align = "center", gap = 4 }, {
					ui.glyph({ name = "arrow-up", size = 14, color = "secondary" }),
					ui.label({
						text = system.formatRate(s.netTxBytesPerSec),
						fontSize = 13,
						fontWeight = "medium",
						color = "secondary",
					}),
				}),
			}),
		}),
	}

	local hasSwap = (s.swapTotalMb or 0) > 0
	if hasSwap then
		table.insert(
			resLines,
			ui.row({
				align = "center",
				justify = "space_between",
				gap = 8,
			}, {
				ui.row({ align = "center", gap = 8 }, {
					ui.glyph({ name = "arrows-exchange", size = 15, color = "on_surface_variant" }),
					ui.label({ text = noctalia.tr("performance.swap"), fontSize = 13, color = "on_surface_variant" }),
				}),
				ui.label({
					text = string.format(
						"%s / %s GiB",
						system.formatGiBNum(s.swapUsedMb or 0),
						system.formatGiBNum(s.swapTotalMb)
					),
					fontSize = 13,
					fontWeight = "medium",
					color = "on_surface",
					maxLines = 1,
				}),
			})
		)
	end

	local maxDisks = hasSwap and 3 or 4
	for idx, d in ipairs(s.disks or {}) do
		if idx > maxDisks then
			break
		end
		local dText = string.format(
			"%s / %s GB (%.0f%%)",
			system.formatBytesGBNum(d.usedBytes),
			system.formatBytesGBNum(d.totalBytes),
			d.usagePercent or 0
		)
		table.insert(
			resLines,
			ui.row({
				align = "center",
				justify = "space_between",
				gap = 8,
			}, {
				ui.row({ align = "center", gap = 8, flexGrow = 1 }, {
					ui.glyph({ name = "database", size = 15, color = "on_surface_variant" }),
					ui.label({
						text = d.path,
						fontSize = 13,
						color = "on_surface_variant",
						maxLines = 1,
						maxWidth = 175,
					}),
				}),
				ui.label({ text = dText, fontSize = 13, fontWeight = "medium", color = "on_surface", maxLines = 1 }),
			})
		)
	end

	local resCard = ui.column(
		cardFrame(state, {
			key = "perf-res-card",
			flexGrow = 1,
			paddingH = 16,
			paddingV = 12,
			gap = 6,
			justify = "center",
		}),
		resLines
	)

	local infoRow = ui.row({
		key = "perf-info-row",
		flexGrow = 1,
		gap = 12,
		align = "stretch",
	}, {
		sysCard,
		resCard,
	})

	return ui.column({
		key = "tab-view-performance",
		flexGrow = 1,
		gap = 10,
	}, {
		gaugesRow,
		infoRow,
	})
end

local function buildKeyHint(state, keys: { string }, label: string)
	local children = {}
	for i, k in ipairs(keys) do
		table.insert(
			children,
			ui.row({
				key = "hint-key-" .. k .. "-" .. tostring(i),
				align = "center",
				paddingH = 6,
				paddingV = 2,
				radius = scaledRadius(state, 5),
				fill = "surface_container_high",
				border = "outline_variant/0.55",
				borderWidth = 1,
			}, {
				ui.label({
					text = k,
					fontSize = 11,
					fontWeight = "semibold",
					color = "on_surface",
				}),
			})
		)
	end
	table.insert(
		children,
		ui.label({
			text = label,
			fontSize = 12,
			color = "on_surface_variant",
		})
	)
	return ui.row({
		align = "center",
		gap = 5,
	}, children)
end

--- Build the Wallpaper Picker tab with hero spotlight preview, continuous carousel, scheme/theme controls, key hints, and palette swatches.
function M.buildWallpaperTab(state, actions)
	local items = state.wallItems or {}
	local totalItems = #items
	local visibleMax = 4
	local _, schemeLabels, schemeIdx = wallpaper.resolveSchemeList(state.wallScheme)

	local focusIdx = state.wallFocusIndex or 0
	if totalItems > 0 and (focusIdx < 1 or focusIdx > totalItems) then
		focusIdx = ((state.wallOffset or 0) % totalItems) + 1
	elseif totalItems == 0 then
		focusIdx = 0
	end

	local focusedItem = if focusIdx > 0 then items[focusIdx] else nil
	local isFocusedActive = focusedItem ~= nil and (state.wallActivePath == focusedItem.path)

	local activeName = wallpaper.basename(state.wallActivePath)
	if activeName == "" then
		activeName = noctalia.tr("wallpaper.none")
	end

	local activeExists = false
	if state.wallActivePath and state.wallActivePath ~= "" then
		for _, item in ipairs(items) do
			if item.path == state.wallActivePath then
				activeExists = true
				break
			end
		end
	end

	local countLabel = string.format("%d %s", totalItems, totalItems == 1 and "image" or "images")
	local titleChildren = {
		ui.label({
			text = noctalia.tr("wallpaper.title"),
			fontSize = 16,
			fontWeight = "bold",
			color = "on_surface",
		}),
		ui.label({
			text = countLabel,
			fontSize = 13,
			fontWeight = "medium",
			color = "primary",
		}),
	}
	if focusIdx > 0 then
		table.insert(
			titleChildren,
			ui.label({
				text = string.format("· %d / %d", focusIdx, totalItems),
				fontSize = 13,
				fontWeight = "medium",
				color = "on_surface_variant",
			})
		)
	end

	local isDark = state.isDarkMode ~= false
	local themeLabel = isDark and noctalia.tr("wallpaper.dark") or noctalia.tr("wallpaper.light")
	local themeGlyph = isDark and "moon" or "sun"
	local activeSchemeLabel = schemeLabels[schemeIdx + 1] or ""

	local headerRow = ui.row({
		align = "center",
		justify = "space_between",
		gap = 12,
	}, {
		ui.row({
			align = "center",
			gap = 10,
			flexGrow = 1,
		}, {
			ui.glyph({ name = "photo", size = 22, color = "primary" }),
			ui.column({ flexGrow = 1, gap = 2 }, {
				ui.row({ align = "center", gap = 8 }, titleChildren),
				ui.label({
					text = state.wallDir or "",
					fontSize = 12,
					color = "on_surface_variant",
					maxLines = 1,
					maxWidth = 390,
				}),
			}),
		}),
		ui.row({
			align = "center",
			gap = 8,
			flexGrow = 0,
		}, {
			ui.button({
				key = "wall-prev",
				glyph = "chevron-left",
				glyphSize = 16,
				variant = "secondary",
				width = 34,
				height = 32,
				enabled = totalItems > 1,
				tooltip = "Previous",
				onClick = actions.onWallPrev,
			}),
			ui.button({
				key = "wall-next",
				glyph = "chevron-right",
				glyphSize = 16,
				variant = "secondary",
				width = 34,
				height = 32,
				enabled = totalItems > 1,
				tooltip = "Next",
				onClick = actions.onWallNext,
			}),
			ui.select({
				key = "wall-scheme",
				options = schemeLabels,
				selectedIndex = schemeIdx,
				controlSize = "sm",
				width = 140,
				onChange = actions.onWallSchemeChange,
			}),
			ui.button({
				key = "wall-theme-mode",
				glyph = themeGlyph,
				glyphSize = 15,
				text = themeLabel,
				fontSize = 13,
				variant = "primary",
				controlSize = "sm",
				height = 32,
				tooltip = isDark and "Switch shell to Light mode" or "Switch shell to Dark mode",
				onClick = actions.onWallToggleTheme,
			}),
			ui.button({
				key = "wall-refresh",
				glyph = "refresh",
				glyphSize = 15,
				text = noctalia.tr("wallpaper.refresh"),
				fontSize = 13,
				variant = "secondary",
				controlSize = "sm",
				height = 32,
				onClick = actions.onWallRefresh,
			}),
		}),
	})

	local swatches = {}
	for idx, sw in ipairs(PALETTE_SWATCHES) do
		local hex = noctalia.getColor(sw.role)
		local tip = hex and string.format("%s (%s)", sw.label, hex) or sw.label
		table.insert(
			swatches,
			ui.box({
				key = "wall-swatch-" .. tostring(idx),
				width = 18,
				height = 18,
				radius = 9,
				fill = sw.role,
				border = "outline_variant/0.6",
				borderWidth = 1,
				tooltip = tip,
			})
		)
	end

	local footerRow = ui.row({
		align = "center",
		justify = "space_between",
		gap = 12,
	}, {
		ui.row({
			align = "center",
			gap = 12,
			flexGrow = 1,
		}, {
			buildKeyHint(state, { "h/j/l", "←/→" }, "Move"),
			buildKeyHint(state, { "Enter" }, "Apply"),
			buildKeyHint(state, { "r" }, "Random"),
			buildKeyHint(state, { "1-4" }, "Tabs"),
		}),
		ui.row({
			align = "center",
			gap = 6,
			flexGrow = 0,
		}, swatches),
	})

	if totalItems == 0 or focusedItem == nil then
		local emptyCard = ui.column(
			cardFrame(state, {
				key = "wall-empty",
				flexGrow = 1,
				align = "center",
				justify = "center",
				gap = 10,
			}),
			{
				ui.glyph({ name = "photo", size = 36, color = "on_surface_variant" }),
				ui.label({
					text = noctalia.tr("wallpaper.empty"),
					fontSize = 14,
					color = "on_surface_variant",
				}),
			}
		)

		return ui.column({
			key = "tab-view-wallpaper",
			flexGrow = 1,
			gap = 10,
		}, {
			headerRow,
			emptyCard,
			footerRow,
		})
	end

	local meta = state.wallFocusedMeta
	local badges = {}
	if isFocusedActive then
		table.insert(
			badges,
			ui.row({
				key = "wall-hero-status",
				align = "center",
				gap = 5,
				paddingH = 8,
				paddingV = 3,
				radius = scaledRadius(state, 6),
				fill = "primary/0.18",
			}, {
				ui.glyph({ name = "check", size = 13, color = "primary" }),
				ui.label({
					text = "Active Wallpaper",
					fontSize = 12,
					fontWeight = "semibold",
					color = "primary",
				}),
			})
		)
	else
		table.insert(
			badges,
			ui.row({
				key = "wall-hero-status",
				align = "center",
				paddingH = 8,
				paddingV = 3,
				radius = scaledRadius(state, 6),
				fill = "surface_container_high",
				border = "outline_variant/0.45",
				borderWidth = 1,
			}, {
				ui.label({
					text = string.format("Preview · #%d", focusIdx),
					fontSize = 12,
					fontWeight = "semibold",
					color = "on_surface",
				}),
			})
		)
	end

	if meta and meta.ext ~= "" then
		table.insert(
			badges,
			ui.row({
				key = "wall-hero-ext",
				align = "center",
				paddingH = 7,
				paddingV = 3,
				radius = scaledRadius(state, 6),
				fill = "surface_container_high",
			}, {
				ui.label({
					text = meta.ext,
					fontSize = 11,
					fontWeight = "semibold",
					color = "primary",
				}),
			})
		)
	end

	if meta and meta.resolution then
		table.insert(
			badges,
			ui.row({
				key = "wall-hero-res",
				align = "center",
				gap = 4,
			}, {
				ui.glyph({ name = "aspect-ratio", size = 13, color = "on_surface_variant" }),
				ui.label({
					text = meta.resolution,
					fontSize = 12,
					color = "on_surface_variant",
				}),
			})
		)
	end

	if meta and meta.sizeText ~= "" then
		table.insert(
			badges,
			ui.label({
				key = "wall-hero-size",
				text = meta.sizeText,
				fontSize = 12,
				color = "on_surface_variant",
			})
		)
	end

	local activeLine
	if isFocusedActive then
		activeLine = ui.label({
			text = string.format("Applied · Scheme: %s · %s mode", activeSchemeLabel, themeLabel),
			fontSize = 12,
			color = "on_surface_variant",
			maxLines = 1,
			maxWidth = 530,
		})
	else
		activeLine = ui.row({
			align = "center",
			gap = 6,
		}, {
			ui.glyph({ name = "point-filled", size = 10, color = "primary" }),
			ui.label({
				text = string.format("%s: %s", noctalia.tr("wallpaper.active"), activeName),
				fontSize = 12,
				color = "on_surface_variant",
				maxLines = 1,
				maxWidth = 510,
			}),
		})
	end

	local infoBlock = ui.column({
		gap = 6,
	}, {
		ui.row({ align = "center", gap = 8 }, badges),
		ui.label({
			text = focusedItem.name,
			fontSize = 15,
			fontWeight = "bold",
			color = "on_surface",
			maxLines = 1,
			maxWidth = 530,
		}),
		activeLine,
	})

	local actionButtons = {
		ui.button({
			key = "wall-apply-focused",
			glyph = "check",
			glyphSize = 14,
			text = isFocusedActive and "Applied" or "Apply",
			fontSize = 12,
			variant = isFocusedActive and "secondary" or "primary",
			height = 30,
			enabled = not isFocusedActive,
			tooltip = isFocusedActive and "Already active" or "Apply focused wallpaper (Enter)",
			onClick = actions.onWallApplyFocused,
		}),
		ui.button({
			key = "wall-random",
			glyph = "dice",
			glyphSize = 14,
			text = "Random",
			fontSize = 12,
			variant = "secondary",
			height = 30,
			enabled = totalItems > 1,
			tooltip = "Apply a random wallpaper (r)",
			onClick = actions.onWallRandom,
		}),
	}
	if not isFocusedActive and activeExists then
		table.insert(
			actionButtons,
			ui.button({
				key = "wall-jump-active",
				glyph = "photo",
				glyphSize = 14,
				text = "Active",
				fontSize = 12,
				variant = "secondary",
				height = 30,
				tooltip = "Jump cursor to active wallpaper",
				onClick = actions.onWallJumpActive,
			})
		)
	end

	local heroCard = ui.row(
		cardFrame(state, {
			key = "wall-hero",
			padding = 10,
			gap = 14,
			align = "stretch",
		}),
		{
			ui.image({
				key = "wall-hero-img",
				path = focusedItem.path,
				width = 248,
				height = 140,
				radius = scaledRadius(state, 10),
				fit = "cover",
				border = isFocusedActive and "primary" or "outline_variant/0.5",
				borderWidth = isFocusedActive and 2 or 1,
				tooltip = isFocusedActive and "Currently active wallpaper" or "Click to apply wallpaper",
				onClick = actions.onWallApplyFocused,
			}),
			ui.column({
				flexGrow = 1,
				justify = "space_between",
				gap = 8,
			}, {
				infoBlock,
				ui.row({ align = "center", gap = 8 }, actionButtons),
			}),
		}
	)

	local gridNodes = {}
	local visibleCount = math.min(totalItems, visibleMax)
	local offset = (state.wallOffset or 0) % totalItems
	local imgRadius = scaledRadius(state, 8)
	local cardRadius = scaledRadius(state, 12)

	for slot = 1, visibleCount do
		local itemIdx = ((offset + slot - 1) % totalItems) + 1
		local item = items[itemIdx]
		local isActive = (state.wallActivePath == item.path)
		local isFocused = (focusIdx == itemIdx)
		local fillCol = if isActive and isFocused
			then "primary/0.22"
			elseif isActive then "primary/0.16"
			elseif isFocused then "surface_container_high"
			else "surface_container"
		local borderCol = if isActive
			then "primary"
			elseif isFocused then "on_surface_variant/0.75"
			elseif state.cardBorders ~= false then "outline_variant/0.35"
			else nil
		local borderW = if isActive or isFocused
			then 2
			elseif state.cardBorders ~= false then 1
			else nil
		local labelWeight = if isActive or isFocused then "semibold" else "medium"
		local labelCol = if isActive
			then "primary"
			elseif isFocused then "on_surface"
			else "on_surface_variant"

		table.insert(
			gridNodes,
			ui.column({
				key = "wall-card-" .. tostring(slot),
				flexGrow = 1,
				padding = 8,
				gap = 6,
				align = "center",
				radius = cardRadius,
				fill = fillCol,
				border = borderCol,
				borderWidth = borderW,
				tooltip = item.name,
				onClick = function()
					actions.onSelectWallpaper(item.path, itemIdx)
				end,
			}, {
				ui.image({
					path = item.path,
					width = 176,
					height = 96,
					radius = imgRadius,
					fit = "cover",
				}),
				ui.label({
					text = item.name,
					fontSize = 12,
					fontWeight = labelWeight,
					color = labelCol,
					maxLines = 1,
					maxWidth = 174,
					textAlign = "center",
				}),
			})
		)
	end

	for slot = visibleCount + 1, visibleMax do
		table.insert(gridNodes, ui.spacer({ key = "wall-pad-" .. tostring(slot), flexGrow = 1 }))
	end

	local gridRow = ui.row({
		key = "wall-grid",
		gap = 10,
		align = "stretch",
	}, gridNodes)

	return ui.column({
		key = "tab-view-wallpaper",
		flexGrow = 1,
		justify = "space_between",
		gap = 10,
	}, {
		headerRow,
		heroCard,
		gridRow,
		footerRow,
	})
end

return M

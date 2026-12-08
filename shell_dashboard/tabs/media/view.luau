--!nonstrict
-- Declarative UI view for the Media playback deck tab.

local svg = require("../../lib/svg.luau")
local primitives = require("../../ui/primitives.luau")

local M = {}

local function buildCoverCard(mediaStore, appearance)
  local m = mediaStore.snapshot
  local artRadius = primitives.scaledRadius(appearance, 10)
  local artNode
  if mediaStore.artPath then
    artNode = ui.image({
      path = mediaStore.artPath,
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
    radius = primitives.scaledRadius(appearance, 12, 15),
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

  return ui.column(
    primitives.cardFrame(appearance, {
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
end

local function buildTrackHeader(m, catPath: string?)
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

  return ui.row({
    align = "center",
    justify = "space_between",
    gap = 14,
  }, headerChildren)
end

local function buildSeekSection(mediaStore)
  local m = mediaStore.snapshot
  local maxSec = math.max(1, math.floor(m.lengthMs / 1000))
  local sliderSec = math.clamp(math.floor((mediaStore.seekValueMs or m.positionMs) / 1000), 0, maxSec)
  local posLabel = mediaStore.seekPosText or m.posText

  return ui.column({ gap = 4 }, {
    ui.slider({
      key = "media-seek",
      min = 0,
      max = maxSec,
      step = 1,
      value = sliderSec,
      controlSize = "sm",
      enabled = m.hasPlayer and m.lengthMs > 0,
      onChange = mediaStore.seekChange,
      onDragEnd = mediaStore.seekEnd,
    }),
    ui.row({
      justify = "space_between",
      align = "center",
    }, {
      ui.label({ text = posLabel, fontSize = 12, fontWeight = "medium", color = "on_surface_variant" }),
      ui.label({ text = m.lenText, fontSize = 12, fontWeight = "medium", color = "on_surface_variant" }),
    }),
  })
end

local function buildTransportRow(mediaStore)
  local m = mediaStore.snapshot
  local loopStatus = mediaStore.loop or "None"
  local loopGlyph = if loopStatus == "Track"
    then "repeat-once"
    elseif loopStatus == "Playlist" then "repeat"
    else "repeat-off"

  return ui.row({
    align = "center",
    justify = "center",
    gap = 14,
    paddingV = 2,
  }, {
    ui.button({
      key = "media-shuffle",
      glyph = "arrows-shuffle",
      glyphSize = 17,
      variant = mediaStore.shuffle and "primary" or "ghost",
      width = 38,
      height = 38,
      enabled = m.hasPlayer,
      tooltip = "Shuffle",
      onClick = mediaStore.toggleShuffle,
    }),
    ui.button({
      glyph = "player-skip-back-filled",
      glyphSize = 21,
      variant = "ghost",
      width = 42,
      height = 42,
      enabled = m.hasPlayer,
      onClick = mediaStore.prevTrack,
    }),
    ui.button({
      glyph = m.isPlaying and "player-pause-filled" or "player-play-filled",
      glyphSize = 25,
      variant = "primary",
      width = 54,
      height = 54,
      enabled = m.hasPlayer,
      onClick = mediaStore.togglePlay,
    }),
    ui.button({
      glyph = "player-skip-forward-filled",
      glyphSize = 21,
      variant = "ghost",
      width = 42,
      height = 42,
      enabled = m.hasPlayer,
      onClick = mediaStore.nextTrack,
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
      onClick = mediaStore.cycleLoop,
    }),
  })
end

local function buildBottomBar(mediaStore)
  local m = mediaStore.snapshot
  local volAvailable = mediaStore.volumeAvailable == true
  local volVal = math.clamp(math.floor((mediaStore.volumePct or 100) + 0.5), 0, 100)
  local volMuted = mediaStore.volumeMuted == true
  local volGlyph = if not volAvailable
      or volMuted
      or volVal == 0
    then "volume-off"
    elseif volVal < 50 then "volume-2"
    else "volume"

  return ui.row({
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
        onClick = mediaStore.nextPlayer,
        onRightClick = mediaStore.openPlayerMenu,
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
        onClick = mediaStore.nextPlayer,
        onRightClick = mediaStore.openPlayerMenu,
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
        onClick = mediaStore.stop,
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
        onClick = mediaStore.toggleMute,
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
        onChange = mediaStore.volumeChange,
        onDragEnd = mediaStore.volumeEnd,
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
end

--- Render the Media tab as a two-card bento deck.
function M.render(mediaStore, appearance)
  local showCat = appearance.showMascot == true
  local catPath = if showCat then svg.bongoCat(mediaStore.bongoPose, 124, 82) else nil

  local leftCard = buildCoverCard(mediaStore, appearance)
  local rightCard = ui.column(
    primitives.cardFrame(appearance, {
      key = "media-right",
      flexGrow = 1,
      paddingH = 26,
      paddingV = 22,
      justify = "space_between",
      gap = 12,
    }),
    {
      buildTrackHeader(mediaStore.snapshot, catPath),
      buildSeekSection(mediaStore),
      buildTransportRow(mediaStore),
      ui.separator({ orientation = "horizontal", thickness = 1, color = "outline_variant/0.35" }),
      buildBottomBar(mediaStore),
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

return M

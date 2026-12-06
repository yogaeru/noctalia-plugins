# Better Control Center (`yogaeru/better_cc`)

A sleek, theme-aware dashboard panel plugin for **Noctalia Shell** (v5.6+, `plugin_api = 54`) featuring three tabs (**Overview**, **Media**, **Performance**) and configurable top or bottom tab bar placement.

## Features

- **Overview Tab**:
  - Live weather card (Open-Meteo with shell location or IP fallback)
  - System profile card (avatar, Linux distribution, active Wayland compositor, live uptime)
  - Vertical digital clock & interactive monthly calendar with synced calendar event indicators
  - Quick CPU / RAM / Disk capsule bars (click to jump to Performance)
  - Compact Now Playing card with circular progress ring, playback controls, and optional Bongo Cat mascot
- **Media Tab**:
  - Two-card playback deck with large rounded album artwork and live player status pill
  - Track metadata, Play/Pause/Previous/Next, Shuffle, Repeat (`None`/`Playlist`/`Track`), and interactive seek slider
  - Player switcher button & player pill (left-click to cycle, right-click to pick a specific player), Stop control, and player volume slider
  - Compact animated Bongo Cat mascot synchronized to playback
- **Performance Tab**:
  - Dual-arc circular gauges for **GPU** (temp + usage + VRAM), **CPU** (temp + usage + clock/load), and **Memory / Storage** (used RAM + storage)
  - Compact **System** info card (CPU model, GPU model, OS + kernel, compositor + uptime, load averages) and **Network & Storage** card (live RX/TX rates, swap, and disk mount usage bars)
- **Navbar Position**:
  - Switch between **Top** and **Bottom** tab bar placement in plugin settings

## Usage

### Bar Widget

Add `yogaeru/better_cc:widget` to your Noctalia bar configuration:

```toml
[widget.dashboard]
type = "yogaeru/better_cc:widget"
```

### IPC

Toggle or open directly to a specific tab:

```sh
noctalia msg panel-toggle yogaeru/better_cc:panel
noctalia msg panel-open yogaeru/better_cc:panel media
noctalia msg panel-open yogaeru/better_cc:panel performance
```

Switch tabs while the panel is open:

```sh
noctalia msg plugin yogaeru/better_cc:panel all tab overview
noctalia msg plugin yogaeru/better_cc:panel all tab media
noctalia msg plugin yogaeru/better_cc:panel all tab performance
```

### Keyboard Shortcuts

- `1`, `2`, `3`, `4`: Jump to Overview, Media, Performance, or Wallpaper
- `Left` / `Right` (`h` / `l` / `j`): Move focus index in the Wallpaper tab
- `Enter`: Apply the focused wallpaper in the Wallpaper tab
- `r`: Apply a random wallpaper in the Wallpaper tab
- `Space`: Toggle media playback
- `Escape`: Close the panel

## Settings

Configured under **Settings → Plugins → Better Control Center**:

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `navbar_position` | select | `top` | Place the tab bar at the `top` or `bottom` |
| `default_tab` | select | `overview` | Initial tab (`overview`, `media`, `performance`) |
| `remember_last_tab` | bool | `true` | Reopen on the last visited tab |
| `weather_location` | string | `""` | City override (empty auto-detects) |
| `avatar_path` | file | `""` | Custom avatar image path (defaults to shell avatar, `~/.face`, or active wallpaper) |
| `show_mascot` | bool | `true` | Show the Bongo Cat mascot |
| `disk_path` | string | `"/"` | Mount path for disk statistics |

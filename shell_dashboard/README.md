# Shell Dashboard 

A sleek, theme-aware dashboard panel plugin for **Noctalia Shell** (v5.6+, `plugin_api = 54`) featuring four tabs (**Overview**, **Media**, **Performance**, **Wallpaper**) and configurable top or bottom tab bar placement.

## Preview

| Overview | Media |
| :---: | :---: |
| ![Overview tab](preview/overview.png) | ![Media tab](preview/media.png) |

| Performance | Wallpaper |
| :---: | :---: |
| ![Performance tab](preview/performance.png) | ![Wallpaper tab](preview/wallpaper.png) |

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
- **Wallpaper Tab**:
  - Hero spotlight preview card with metadata badges (index, format, resolution, file size), active wallpaper indicator, and **Apply**, **Random**, and **Active** quick actions
  - Unlimited wrap-around 4-card wallpaper carousel with dual highlight for active wallpaper and focused selection
  - Color scheme selector, Dark/Light theme toggle, refresh button, live active palette swatches, and keyboard shortcut hints
- **Navbar Position**:
  - Switch between **Top** and **Bottom** tab bar placement in plugin settings

## Usage

### Bar Widget

Add `yogaeru/shell_dashboard:widget` to your Noctalia bar configuration:

```toml
[widget.dashboard]
type = "yogaeru/shell_dashboard:widget"
```

### IPC

Toggle or open directly to a specific tab:

```sh
noctalia msg panel-toggle yogaeru/shell_dashboard:panel
noctalia msg panel-open yogaeru/shell_dashboard:panel media
noctalia msg panel-open yogaeru/shell_dashboard:panel performance
noctalia msg panel-open yogaeru/shell_dashboard:panel wallpaper
```

Switch tabs while the panel is open:

```sh
noctalia msg plugin yogaeru/shell_dashboard:panel all tab overview
noctalia msg plugin yogaeru/shell_dashboard:panel all tab media
noctalia msg plugin yogaeru/shell_dashboard:panel all tab performance
noctalia msg plugin yogaeru/shell_dashboard:panel all tab wallpaper
```

### Keyboard Shortcuts

- `1`, `2`, `3`, `4`: Jump to Overview, Media, Performance, or Wallpaper
- `Left` / `Right` (`h` / `l` / `j`): Move focus index in the Wallpaper tab
- `Enter`: Apply the focused wallpaper in the Wallpaper tab
- `r`: Apply a random wallpaper in the Wallpaper tab
- `Space`: Toggle media playback
- `Escape`: Close the panel

## Settings

Configured under **Settings → Plugins → Shell Dashboard**:

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `navbar_position` | select | `top` | Place the tab bar at the `top` or `bottom` |
| `default_tab` | select | `overview` | Initial tab (`overview`, `media`, `performance`, `wallpaper`) |
| `remember_last_tab` | bool | `true` | Reopen on the last visited tab |
| `weather_location` | string | `""` | City override (empty auto-detects) |
| `avatar_path` | file | `""` | Custom avatar image path (defaults to shell avatar, `~/.face`, or active wallpaper) |
| `show_mascot` | bool | `true` | Show the Bongo Cat mascot |
| `disk_path` | string | `"/"` | Mount path for disk statistics |

# sleekcopy

A clipboard history for Hyprland that shows real previews of copied images,
screenshots and photos, next to your copied text. Pick an entry and it goes
back on the clipboard.

- History is stored by [cliphist](https://github.com/sentriz/cliphist), so it
  survives reboots and works with anything else that uses cliphist
- The window is a [Quickshell](https://quickshell.org) overlay: a searchable list,
  with thumbnails for images and two-line previews for text
- Colours come from [matugen](https://github.com/InioX/matugen), so it follows your wallpaper
- Works with [sleekshot](https://github.com/kazi-kaz/sleekshot): every screenshot shows up here

## Install

```sh
git clone https://github.com/kazi-kaz/sleekcopy
cd sleekcopy
./install.sh
```

Needs `cliphist`, `wl-clipboard` and `quickshell`.

## Hyprland setup

Start it at login and bind a key to open it. In a Lua config:

```lua
hl.exec_cmd("~/.local/bin/sleekcopy daemon")

hl.bind(mainMod .. " + V", hl.dsp.exec_cmd("~/.local/bin/sleekcopy"))

-- Blur behind the window (only the card, not the transparent area around it)
hl.layer_rule({
    name = "blur-sleekcopy",
    match = { namespace = "sleekcopy" },
    blur = true,
    ignore_alpha = 0.5,
})
```

If your config already runs `wl-paste --watch cliphist store`, sleekcopy uses
that instead of starting a second recorder, and your existing history shows up.
Remove any old clipboard keybind that used the same key.

## Colours

sleekcopy reads `~/.config/sleekcopy/colors.json`. To have matugen write it,
add this to `~/.config/matugen/config.toml` and run matugen once:

```toml
[templates.sleekcopy]
input_path = '~/.config/sleekcopy/matugen-template.json'
output_path = '~/.config/sleekcopy/colors.json'
```

The window updates as soon as the file changes. Until that file exists,
sleekcopy uses ML4W's colours if they're there, otherwise a built-in dark theme.

## Keys

| Key | |
|---|---|
| Type | Search (type `image` to see only pictures) |
| `↑` `↓` / `Tab` | Move |
| `Enter` or click | Copy the entry and close |
| `Shift+Del` (or `Del` with an empty search), middle-click | Remove the entry |
| `Esc` or click outside | Close |

## Commands

```
sleekcopy                 open or close the window
sleekcopy show | hide     open or close it explicitly
sleekcopy daemon          start recording the clipboard and the window
sleekcopy stop            stop everything sleekcopy started
sleekcopy wipe            delete the whole history
```

Image previews are cached in `~/.cache/sleekcopy`, and removed when their entry
leaves the history.

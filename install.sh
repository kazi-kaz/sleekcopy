#!/usr/bin/env bash
# Installs sleekcopy for the current user:
#   ~/.local/bin/sleekcopy
#   ~/.local/share/sleekcopy/ui.qml
#   ~/.config/sleekcopy/matugen-template.json
# Run with --uninstall to remove them (your clipboard history is kept).
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
bin_dir=${BIN_DIR:-$HOME/.local/bin}
share_dir=${XDG_DATA_HOME:-$HOME/.local/share}/sleekcopy
config_dir=${XDG_CONFIG_HOME:-$HOME/.config}/sleekcopy

if [[ ${1:-} == --uninstall ]]; then
    "$bin_dir/sleekcopy" stop 2>/dev/null || true
    rm -f "$bin_dir/sleekcopy"
    rm -rf "$share_dir" "${XDG_CACHE_HOME:-$HOME/.cache}/sleekcopy"
    printf 'Removed sleekcopy. %s and your cliphist history were left alone.\n' "$config_dir"
    exit 0
fi

install -Dm755 "$here/sleekcopy" "$bin_dir/sleekcopy"
install -Dm644 "$here/share/ui.qml" "$share_dir/ui.qml"
install -Dm644 "$here/matugen/sleekcopy.json" "$config_dir/matugen-template.json"
printf 'Installed sleekcopy to %s\n' "$bin_dir/sleekcopy"

# Restart a running window so it picks up the new version.
if pgrep -f 'sleekcopy/ui\.qml' >/dev/null; then
    "$bin_dir/sleekcopy" stop 2>/dev/null || true
    "$bin_dir/sleekcopy" daemon 2>/dev/null || true
fi

missing=()
for cmd in cliphist wl-copy wl-paste quickshell; do
    command -v "$cmd" >/dev/null || missing+=("$cmd")
done
if ((${#missing[@]})); then
    printf '\nMissing: %s\n' "${missing[*]}"
    printf 'On Arch/CachyOS: sudo pacman -S cliphist wl-clipboard, and quickshell from the AUR\n'
fi

if [[ ! -f $config_dir/colors.json ]]; then
    printf '\nFor matugen colours, add this to ~/.config/matugen/config.toml and rerun matugen:\n\n'
    printf "  [templates.sleekcopy]\n"
    printf "  input_path = '%s/matugen-template.json'\n" "$config_dir"
    printf "  output_path = '%s/colors.json'\n" "$config_dir"
fi

case ":$PATH:" in
    *":$bin_dir:"*) ;;
    *) printf '\nNote: %s is not on your PATH. Use the full path in your keybind.\n' "$bin_dir" ;;
esac

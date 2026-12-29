#!/usr/bin/env bash
set -euo pipefail

theme_apply="${1:?usage: theme-commands.test.sh <theme-apply> <theme-toggle> <theme-switch> <theme-state> <matugen-config>}"
theme_toggle="${2:?missing theme-toggle}"
theme_switch="${3:?missing theme-switch}"
theme_state="${4:?missing theme-state}"
matugen_config="${5:?missing matugen config}"
repo_root="$(cd "$(dirname "$0")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export HOME="$tmp/home"
mkdir -p "$HOME/.config/matugen" "$HOME/.config/lkasper-hyprland"
mkdir -p "$HOME/.local/share/lkasper-hyprland/wallpapers/dark" "$HOME/.local/share/lkasper-hyprland/wallpapers/light"
cp "$matugen_config" "$HOME/.config/matugen/config.toml"
cp "$repo_root/wallpapers/dark/beach.png" "$HOME/.local/share/lkasper-hyprland/wallpapers/dark/beach.png"
cp "$repo_root/wallpapers/dark/ghibli.png" "$HOME/.local/share/lkasper-hyprland/wallpapers/dark/ghibli.png"
cp "$repo_root/wallpapers/light/beach.png" "$HOME/.local/share/lkasper-hyprland/wallpapers/light/beach.png"

run_quiet() {
  LKH_THEME_SKIP_RELOAD=1 "$@"
}

mkdir -p "$HOME/old-static-bundle"
ln -s "$HOME/old-static-bundle" "$HOME/.config/lkasper-hyprland/current"
printf 'beach dark\n' > "$HOME/.config/lkasper-hyprland/state"
mv "$HOME/.config/matugen/config.toml" "$HOME/.config/matugen/config.toml.bak"
if run_quiet "$theme_apply" ghibli dark >/dev/null 2>&1; then
  echo "migration apply should fail without matugen config" >&2
  exit 1
fi
[ "$(readlink "$HOME/.config/lkasper-hyprland/current")" = "$HOME/old-static-bundle" ]
[ "$(cat "$HOME/.config/lkasper-hyprland/state")" = "beach dark" ]
mv "$HOME/.config/matugen/config.toml.bak" "$HOME/.config/matugen/config.toml"

run_quiet "$theme_apply" beach dark
[ "$(run_quiet "$theme_state")" = "beach dark" ]
[ "$(cat "$HOME/.config/lkasper-hyprland/state")" = "beach dark" ]
[ "$(readlink "$HOME/.config/lkasper-hyprland/current")" = "$HOME/.local/share/lkasper-hyprland/themes/beach/dark" ]
for file in ui-theme.json wallpaper.path colors.json colors-ansi.json nvim.lua foot.ini ghostty tmux.conf fish.fish btop.theme clipse-theme.json starship.toml hypr.lua hyprlock.conf gtk.css opencode.json yazi-theme.toml; do
  [ -s "$HOME/.local/share/lkasper-hyprland/themes/beach/dark/$file" ]
done
jq -e '
  (.schema == 1) and (.mode == "dark") and
  ([.background, .surface, .foreground, .muted, .accent, .red, .yellow, .green, .blue]
    | all(.[]; (type == "string") and test("^#[0-9a-f]{6}$")))
' "$HOME/.local/share/lkasper-hyprland/themes/beach/dark/ui-theme.json" >/dev/null

run_quiet "$theme_switch" ghibli
[ "$(run_quiet "$theme_state")" = "ghibli dark" ]
[ "$(cat "$HOME/.config/lkasper-hyprland/state")" = "ghibli dark" ]
[ "$(readlink "$HOME/.config/lkasper-hyprland/current")" = "$HOME/.local/share/lkasper-hyprland/themes/ghibli/dark" ]

run_quiet "$theme_toggle"
[ "$(run_quiet "$theme_state")" = "beach light" ]
[ "$(cat "$HOME/.config/lkasper-hyprland/state")" = "beach light" ]
[ "$(readlink "$HOME/.config/lkasper-hyprland/current")" = "$HOME/.local/share/lkasper-hyprland/themes/beach/light" ]

mv "$HOME/.config/matugen/config.toml" "$HOME/.config/matugen/config.toml.bak"
if run_quiet "$theme_apply" ghibli dark >/dev/null 2>&1; then
  echo "apply should fail without matugen config" >&2
  exit 1
fi
[ "$(cat "$HOME/.config/lkasper-hyprland/state")" = "beach light" ]
[ "$(readlink "$HOME/.config/lkasper-hyprland/current")" = "$HOME/.local/share/lkasper-hyprland/themes/beach/light" ]
mv "$HOME/.config/matugen/config.toml.bak" "$HOME/.config/matugen/config.toml"

run_quiet "$theme_apply" beach dark
rm -rf "$HOME/.local/share/lkasper-hyprland/wallpapers/light"
mkdir -p "$HOME/.local/share/lkasper-hyprland/wallpapers/light"
if run_quiet "$theme_toggle" >/dev/null 2>&1; then
  echo "toggle to empty mode should fail" >&2
  exit 1
fi
[ "$(cat "$HOME/.config/lkasper-hyprland/state")" = "beach dark" ]
[ "$(readlink "$HOME/.config/lkasper-hyprland/current")" = "$HOME/.local/share/lkasper-hyprland/themes/beach/dark" ]

cp "$repo_root/wallpapers/dark/beach.png" "$HOME/.local/share/lkasper-hyprland/wallpapers/dark/Studio Ghibli Style.jpg"
cp "$repo_root/wallpapers/light/beach.png" "$HOME/.local/share/lkasper-hyprland/wallpapers/light/beach.png"
run_quiet "$theme_apply" "Studio Ghibli Style" dark
[ "$(run_quiet "$theme_state")" = "Studio Ghibli Style dark" ]
[ "$(cat "$HOME/.config/lkasper-hyprland/state")" = "Studio Ghibli Style dark" ]
[ "$(readlink "$HOME/.config/lkasper-hyprland/current")" = "$HOME/.local/share/lkasper-hyprland/themes/Studio Ghibli Style/dark" ]
run_quiet "$theme_toggle"
[ "$(run_quiet "$theme_state")" = "beach light" ]

if find "$HOME/.local/share/lkasper-hyprland/themes" \( -name '.stage.*' -o -name '.old.*' \) | grep -q .; then
  echo "staging leftovers found" >&2
  exit 1
fi
echo "theme-commands harness passed"

#!/usr/bin/env bash
set -euo pipefail

remove="${1:?usage: wallpaper-remove.test.sh <wallpaper-remove> <wallpaper-add>}"
add="${2:?missing wallpaper-add}"
repo_root="$(cd "$(dirname "$0")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export HOME="$tmp/home"
mkdir -p "$HOME/.config/lkasper-hyprland" "$tmp/src"
git config --global user.email "test@example.com"
git config --global user.name "Test User"
git init --bare -b main "$tmp/remote.git" >/dev/null
git init -b main "$tmp/repo" >/dev/null
git -C "$tmp/repo" config user.email "test@example.com"
git -C "$tmp/repo" config user.name "Test User"
printf 'base\n' > "$tmp/repo/README.md"
git -C "$tmp/repo" add README.md
git -C "$tmp/repo" commit -m "Initial commit" >/dev/null
git -C "$tmp/repo" remote add origin "$tmp/remote.git"
git -C "$tmp/repo" push -u origin main >/dev/null 2>&1

export LKH_WALLPAPER_SYNC_REPO_DIR="$tmp/repo"
export LKH_WALLPAPER_SYNC_REMOTE="origin"
export LKH_WALLPAPER_SYNC_BRANCH="main"

cp "$repo_root/wallpapers/light/beach.png" "$tmp/src/other.png"
cp "$repo_root/wallpapers/dark/beach.png" "$tmp/src/Studio Ghibli Style.jpg"
cp "$repo_root/wallpapers/light/ghibli.png" "$tmp/src/beach.png"
cp "$repo_root/wallpapers/dark/ghibli.png" "$tmp/src/pending-remove.png"

"$add" light "$tmp/src/other.png" >/dev/null
"$add" dark "$tmp/src/Studio Ghibli Style.jpg" >/dev/null
"$add" light "$tmp/src/beach.png" >/dev/null
"$add" light "$tmp/src/pending-remove.png" >/dev/null

printf 'Studio Ghibli Style dark\n' > "$HOME/.config/lkasper-hyprland/state"
if "$remove" dark "Studio Ghibli Style.jpg" >"$tmp/active.out" 2>"$tmp/active.err"; then
  echo "removing active wallpaper should fail" >&2
  exit 1
fi
grep -q "cannot remove active wallpaper" "$tmp/active.err"
[ -f "$HOME/.local/share/lkasper-hyprland/wallpapers/dark/Studio Ghibli Style.jpg" ]
[ -f "$tmp/repo/wallpapers/dark/Studio Ghibli Style.jpg" ]
git -C "$tmp/remote.git" show main:"wallpapers/dark/Studio Ghibli Style.jpg" >/dev/null

mkdir -p "$HOME/.local/share/lkasper-hyprland/themes/other/light" "$HOME/.local/share/lkasper-hyprland/themes/other/dark"
printf 'cached\n' > "$HOME/.local/share/lkasper-hyprland/themes/other/light/ui-theme.json"
printf 'keep\n' > "$HOME/.local/share/lkasper-hyprland/themes/other/dark/ui-theme.json"
printf 'staged change\n' > "$tmp/repo/unrelated.txt"
git -C "$tmp/repo" add unrelated.txt
out="$("$remove" light other.png)"
[ "$out" = $'OK\tlight/other.png' ] || { echo "unexpected remove output: $out" >&2; exit 1; }
[ ! -f "$HOME/.local/share/lkasper-hyprland/wallpapers/light/other.png" ]
[ ! -f "$tmp/repo/wallpapers/light/other.png" ]
[ ! -d "$HOME/.local/share/lkasper-hyprland/themes/other/light" ]
[ -f "$HOME/.local/share/lkasper-hyprland/themes/other/dark/ui-theme.json" ]
git -C "$tmp/repo" show --pretty=format: --name-only HEAD | grep -qx 'wallpapers/light/other.png'
if git -C "$tmp/repo" show --pretty=format: --name-only HEAD | grep -qx 'unrelated.txt'; then
  echo "unrelated staged file was committed" >&2
  exit 1
fi
git -C "$tmp/repo" diff --cached --name-only | grep -qx 'unrelated.txt'
if git -C "$tmp/remote.git" cat-file -e 'main:wallpapers/light/other.png' 2>/dev/null; then
  echo "removed light wallpaper still on remote" >&2
  exit 1
fi

printf 'beach light\n' > "$HOME/.config/lkasper-hyprland/state"
out="$("$remove" dark "Studio Ghibli Style.jpg")"
[ "$out" = $'OK\tdark/Studio Ghibli Style.jpg' ] || { echo "unexpected spaced remove output: $out" >&2; exit 1; }
[ ! -f "$HOME/.local/share/lkasper-hyprland/wallpapers/dark/Studio Ghibli Style.jpg" ]
[ ! -f "$tmp/repo/wallpapers/dark/Studio Ghibli Style.jpg" ]
if git -C "$tmp/remote.git" cat-file -e 'main:wallpapers/dark/Studio Ghibli Style.jpg' 2>/dev/null; then
  echo "removed spaced wallpaper still on remote" >&2
  exit 1
fi

git -C "$tmp/repo" remote set-url origin "$tmp/missing.git"
out="$("$remove" light pending-remove.png)"
[ "$out" = $'PENDING\tlight/pending-remove.png\tpush failed' ] || { echo "unexpected pending remove output: $out" >&2; exit 1; }
[ -f "$HOME/.local/share/lkasper-hyprland/wallpaper-sync.status" ]
[ "$(cat "$HOME/.local/share/lkasper-hyprland/wallpaper-sync.status")" = "light pending-remove.png" ]
[ ! -f "$HOME/.local/share/lkasper-hyprland/wallpapers/light/pending-remove.png" ]
[ ! -f "$tmp/repo/wallpapers/light/pending-remove.png" ]
git -C "$tmp/remote.git" show main:wallpapers/light/pending-remove.png >/dev/null
git -C "$tmp/repo" remote set-url origin "$tmp/remote.git"
out="$("$remove" --retry)"
[ "$out" = $'RETRIED\tlight/pending-remove.png' ] || { echo "unexpected retry output: $out" >&2; exit 1; }
[ ! -f "$HOME/.local/share/lkasper-hyprland/wallpaper-sync.status" ]
if git -C "$tmp/remote.git" cat-file -e 'main:wallpapers/light/pending-remove.png' 2>/dev/null; then
  echo "removed wallpaper still on remote after retry" >&2
  exit 1
fi

if "$remove" light missing.png >"$tmp/missing.out" 2>"$tmp/missing.err"; then
  echo "removing missing wallpaper should fail" >&2
  exit 1
fi
grep -q "not found in light" "$tmp/missing.err"
if "$remove" blue other.png >"$tmp/mode.out" 2>"$tmp/mode.err"; then
  echo "invalid mode should fail" >&2
  exit 1
fi
if "$remove" light other.txt >"$tmp/ext.out" 2>"$tmp/ext.err"; then
  echo "invalid extension should fail" >&2
  exit 1
fi
grep -q "unsupported image extension" "$tmp/ext.err"
if "$remove" light "../other.png" >"$tmp/path.out" 2>"$tmp/path.err"; then
  echo "path traversal should fail" >&2
  exit 1
fi
grep -q "invalid wallpaper filename" "$tmp/path.err"

echo "wallpaper-remove harness passed"

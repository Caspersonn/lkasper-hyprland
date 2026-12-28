#!/usr/bin/env bash
set -euo pipefail

helper="${1:?usage: wallpaper-add.test.sh <wallpaper-add-binary>}"
repo_root="$(cd "$(dirname "$0")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export HOME="$tmp/home"
mkdir -p "$HOME" "$tmp/src"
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

cp "$repo_root/wallpapers/light/beach.png" "$tmp/src/sunset.png"
cp "$repo_root/wallpapers/dark/beach.png" "$tmp/src/pending.png"
cp "$repo_root/wallpapers/light/ghibli.png" "$tmp/src/conflict.png"
cp "$repo_root/wallpapers/light/beach.png" "$tmp/src/sunset.jpg"

printf 'staged change\n' > "$tmp/repo/unrelated.txt"
git -C "$tmp/repo" add unrelated.txt
printf 'unstaged change\n' >> "$tmp/repo/README.md"

out="$("$helper" light "$tmp/src/sunset.png")"
[ "$out" = $'OK\tlight/sunset.png' ] || { echo "unexpected output: $out" >&2; exit 1; }
[ -f "$HOME/.local/share/lkasper-hyprland/wallpapers/light/sunset.png" ]
git -C "$tmp/repo" show --pretty=format: --name-only HEAD | grep -qx 'wallpapers/light/sunset.png'
if git -C "$tmp/repo" show --pretty=format: --name-only HEAD | grep -qx 'unrelated.txt'; then
  echo "unrelated staged file was committed" >&2
  exit 1
fi
git -C "$tmp/repo" diff --cached --name-only | grep -qx 'unrelated.txt'
git -C "$tmp/remote.git" show --pretty=format: --name-only main | grep -qx 'wallpapers/light/sunset.png'

if "$helper" light "$tmp/src/sunset.jpg" >"$tmp/dup.out" 2>"$tmp/dup.err"; then
  echo "duplicate import should fail" >&2
  exit 1
fi
grep -q "already exists in light" "$tmp/dup.err"
[ ! -f "$tmp/repo/wallpapers/light/sunset.jpg" ]

git -C "$tmp/repo" remote set-url origin "$tmp/missing.git"
out="$("$helper" dark "$tmp/src/pending.png")"
[ "$out" = $'PENDING\tdark/pending.png\tpush failed' ] || { echo "unexpected pending output: $out" >&2; exit 1; }
[ -f "$HOME/.local/share/lkasper-hyprland/wallpaper-sync.status" ]
[ "$(cat "$HOME/.local/share/lkasper-hyprland/wallpaper-sync.status")" = "dark pending.png" ]
[ -f "$HOME/.local/share/lkasper-hyprland/wallpapers/dark/pending.png" ]
[ -f "$tmp/repo/wallpapers/dark/pending.png" ]
if git -C "$tmp/remote.git" show --pretty=format: --name-only main | grep -qx 'wallpapers/dark/pending.png'; then
  echo "offline image reached remote" >&2
  exit 1
fi
git -C "$tmp/repo" remote set-url origin "$tmp/remote.git"
out="$("$helper" --retry)"
[ "$out" = $'RETRIED\tdark/pending.png' ] || { echo "unexpected retry output: $out" >&2; exit 1; }
[ ! -f "$HOME/.local/share/lkasper-hyprland/wallpaper-sync.status" ]
git -C "$tmp/remote.git" show --pretty=format: --name-only main | grep -qx 'wallpapers/dark/pending.png'

git clone "$tmp/remote.git" "$tmp/other" >/dev/null 2>&1
git -C "$tmp/other" config user.email "test@example.com"
git -C "$tmp/other" config user.name "Test User"
printf 'other\n' > "$tmp/other/other.txt"
git -C "$tmp/other" add other.txt
git -C "$tmp/other" commit -m "Other change" >/dev/null
git -C "$tmp/other" push origin main >/dev/null 2>&1
before="$(git --git-dir="$tmp/remote.git" rev-parse main)"
out="$("$helper" light "$tmp/src/conflict.png")"
case "$out" in
  $'PENDING\tlight/conflict.png\tpush failed') ;;
  *) echo "unexpected conflict output: $out" >&2; exit 1 ;;
esac
after="$(git --git-dir="$tmp/remote.git" rev-parse main)"
[ "$before" = "$after" ]
[ -f "$tmp/repo/wallpapers/light/conflict.png" ]
[ -f "$HOME/.local/share/lkasper-hyprland/wallpapers/light/conflict.png" ]
[ "$(cat "$HOME/.local/share/lkasper-hyprland/wallpaper-sync.status")" = "light conflict.png" ]

echo "wallpaper-add harness passed"

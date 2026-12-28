#!/usr/bin/env bash
set -euo pipefail

script="${1:?usage: lkasper-flake-sync.test.sh <lkasper-flake-sync>}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

remote="$tmp/remote.git"
work="$tmp/work"
flake="$tmp/lkasper-flake"
fake_bin="$tmp/bin"
mkdir -p "$flake" "$fake_bin"
git init --bare "$remote" >/dev/null 2>&1
git init "$work" >/dev/null 2>&1
git -C "$work" config user.email test@example.invalid
git -C "$work" config user.name test
printf 'initial\n' > "$work/README.md"
git -C "$work" add README.md
git -C "$work" commit -m initial >/dev/null 2>&1
git -C "$work" branch -M main
git -C "$work" remote add origin "$remote"
git -C "$work" push -u origin main >/dev/null 2>&1
old_rev="$(git -C "$work" rev-parse HEAD)"

printf 'next\n' >> "$work/README.md"
git -C "$work" add README.md
git -C "$work" commit -m next >/dev/null 2>&1
git -C "$work" push origin main >/dev/null 2>&1
new_rev="$(git -C "$work" rev-parse HEAD)"

cat > "$fake_bin/nix" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'nix %s\n' "$*" >> "$FAKE_LOG"
if [ "$1" = "flake" ] && [ "$2" = "update" ]; then
  flake_dir=""
  shift 2
  while [ "$#" -gt 0 ]; do
    if [ "$1" = "--flake" ]; then
      flake_dir="$2"
      shift 2
    else
      shift
    fi
  done
  lock_file="$flake_dir/flake.lock"
  jq --arg rev "$FAKE_NEW_REV" '.nodes["lkasper-hyprland"].locked.rev = $rev' "$lock_file" > "$lock_file.tmp"
  mv "$lock_file.tmp" "$lock_file"
  exit 0
fi
exit 1
EOF
cat > "$fake_bin/nixos-rebuild" <<'EOF'
#!/usr/bin/env bash
printf 'nixos-rebuild %s\n' "$*" >> "$FAKE_LOG"
exit "${FAKE_REBUILD_EXIT:-0}"
EOF
chmod +x "$fake_bin/nix" "$fake_bin/nixos-rebuild"

write_lock() {
  printf '{"nodes":{"lkasper-hyprland":{"locked":{"rev":"%s"}}}}\n' "$1" > "$flake/flake.lock"
}

run_sync() {
  PATH="$fake_bin:$PATH" \
  FAKE_LOG="$tmp/calls.log" \
  FAKE_NEW_REV="$new_rev" \
  LKH_SYNC_LOCK="$tmp/sync.lock" \
  LKH_NIX_BIN="$fake_bin/nix" \
  LKH_NIXOS_REBUILD_BIN="$fake_bin/nixos-rebuild" \
  "$script" "$flake" "$remote" main
}

write_lock "$new_rev"
: > "$tmp/calls.log"
run_sync >/dev/null 2>&1
if [ -s "$tmp/calls.log" ]; then
  echo "unchanged revision should skip update and rebuild" >&2
  exit 1
fi

write_lock "$old_rev"
: > "$tmp/calls.log"
FAKE_REBUILD_EXIT=0 run_sync >/dev/null 2>&1
now_rev="$(jq -r '.nodes["lkasper-hyprland"].locked.rev' "$flake/flake.lock")"
[ "$now_rev" = "$new_rev" ]
grep -q 'nix flake update lkasper-hyprland' "$tmp/calls.log"
grep -q 'nixos-rebuild switch --flake' "$tmp/calls.log"

write_lock "$old_rev"
: > "$tmp/calls.log"
if FAKE_REBUILD_EXIT=1 run_sync >/dev/null 2>&1; then
  echo "failed rebuild should return nonzero" >&2
  exit 1
fi
restored_rev="$(jq -r '.nodes["lkasper-hyprland"].locked.rev' "$flake/flake.lock")"
[ "$restored_rev" = "$old_rev" ]
grep -q 'nixos-rebuild switch --flake' "$tmp/calls.log"

echo "lkasper-flake-sync harness passed"

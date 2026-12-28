{ pkgs, ... }:
pkgs.writeShellApplication {
  name = "lkasper-flake-sync";
  runtimeInputs = [
    pkgs.coreutils
    pkgs.git
    pkgs.jq
    pkgs.nix
    pkgs.util-linux
  ];
  text = ''
    flake_dir="''${1:-}"
    remote_url="''${2:-''${LKH_HYPRLAND_REMOTE:-}}"
    branch="''${3:-''${LKH_HYPRLAND_BRANCH:-main}}"
    input_name="''${LKH_FLAKE_INPUT:-lkasper-hyprland}"
    lock_path="''${LKH_SYNC_LOCK:-/run/lock/lkasper-flake-sync.lock}"
    nix_bin="''${LKH_NIX_BIN:-nix}"
    nixos_rebuild="''${LKH_NIXOS_REBUILD_BIN:-nixos-rebuild}"
    lock_file="$flake_dir/flake.lock"

    log() {
      printf '%s lkasper-flake-sync: %s\n' "$(date -u +%FT%TZ)" "$*" >&2
    }

    fail() {
      log "$*"
      exit 1
    }

    [ -n "$flake_dir" ] || fail "usage: lkasper-flake-sync <flake-dir> [remote-url] [branch]"
    [ -d "$flake_dir" ] || fail "flake directory not found: $flake_dir"
    [ -f "$lock_file" ] || fail "flake.lock not found in $flake_dir"
    [ -n "$remote_url" ] || fail "remote URL is required as argument 2 or LKH_HYPRLAND_REMOTE"

    mkdir -p "$(dirname "$lock_path")"
    exec 9>"$lock_path"
    flock -w 120 9 || fail "another wallpaper sync is already running"

    latest="$(git ls-remote "$remote_url" "refs/heads/$branch" | awk 'NR == 1 { print $1 }')"
    [ -n "$latest" ] || fail "could not resolve remote head for $remote_url $branch"
    current="$(jq -r --arg input "$input_name" '.nodes[$input].locked.rev // empty' "$lock_file")"
    [ -n "$current" ] || fail "flake input $input_name has no locked revision"

    if [ "$latest" = "$current" ]; then
      log "unchanged $input_name at $current"
      exit 0
    fi

    backup="$(mktemp)"
    cp "$lock_file" "$backup"
    cleanup() {
      rm -f "$backup"
    }
    trap cleanup EXIT

    log "updating $input_name from $current to $latest"
    if ! "$nix_bin" flake update "$input_name" --flake "$flake_dir"; then
      cp "$backup" "$lock_file"
      fail "flake update failed; previous generation remains active"
    fi

    updated="$(jq -r --arg input "$input_name" '.nodes[$input].locked.rev // empty' "$lock_file")"
    if [ "$updated" != "$latest" ]; then
      cp "$backup" "$lock_file"
      fail "flake update locked $updated instead of expected $latest"
    fi

    if ! "$nixos_rebuild" switch --flake "$flake_dir"; then
      cp "$backup" "$lock_file"
      fail "rebuild failed; previous generation remains active"
    fi

    log "updated and rebuilt $input_name at $latest"
  '';
}

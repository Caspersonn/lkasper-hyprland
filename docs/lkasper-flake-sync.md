# lkasper-flake automatic update contract

`lkasper-flake` is the external host configuration repository that consumes this flake as an
input named `lkasper-hyprland`. It is not checked out in this workspace. This document defines
the host-side service needed to follow new wallpaper commits automatically once
`lkasper-hyprland.wallpaperSync.repoDir` pushes to the configured remote.

The reusable script is `lib/lkasper-flake-sync.nix` (`pkgs.writeShellApplication` with
coreutils, git, jq, nix, and util-linux runtime inputs). Build it in `lkasper-flake` or call it
from a systemd service with `LKH_HYPRLAND_REMOTE` set.

## Behaviour

- Resolves the remote branch head with `git ls-remote`.
- Compares it with `flake.lock` at `nodes.lkasper-hyprland.locked.rev`.
- Exits successfully without running `nix flake update` or rebuilding when the revision is unchanged.
- Updates only the `lkasper-hyprland` input with `nix flake update`.
- Verifies the lock file now contains the expected revision.
- Runs `nixos-rebuild switch --flake <lkasper-flake>`.
- If update or rebuild fails, restores the previous `flake.lock` so the previous generation stays
  active and the next timer run retries.
- Serializes runs with `flock` on `/run/lock/lkasper-flake-sync.lock` and writes timestamped log
  lines to stderr (captured by journald when run as a service).

## Example NixOS service and timer in `lkasper-flake`

```nix
let
  lkasperFlakeSync = pkgs.callPackage ./lib/lkasper-flake-sync.nix { };
in
{
  systemd.services.lkasper-flake-sync = {
    description = "Update lkasper-hyprland input and rebuild lkasper-flake";
    path = with pkgs; [
      coreutils
      git
      jq
      nix
      util-linux
    ];
    environment = {
      LKH_HYPRLAND_REMOTE = "https://github.com/Caspersonn/lkasper-hyprland.git";
      LKH_HYPRLAND_BRANCH = "main";
      LKH_NIXOS_REBUILD_BIN = "${config.system.build.nixos-rebuild}/bin/nixos-rebuild";
    };
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${lkasperFlakeSync}/bin/lkasper-flake-sync /home/casper/git/gh.caspersonn/lkasper-flake";
    };
  };

  systemd.timers.lkasper-flake-sync = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "5min";
      OnUnitActiveSec = "5min";
      Persistent = true;
    };
  };
}
```

`systemd.services.lkasper-flake-sync.path` plus `LKH_NIXOS_REBUILD_BIN` ensures the script has
`nixos-rebuild` even though its own runtimeInputs only contain the tools listed above.

The fallback source of the script under `lib/lkasper-flake-sync.nix` can be copied into
`lkasper-flake` until that repository references this contract. Its update-decision logic is
covered by `scripts/tests/lkasper-flake-sync.test.sh`.

Test tiers touched: **eval/build** (flake evaluates, the script builds through `writeShellApplication`'s shellcheck), **script** (backend logic, run against a stub `HYPRLAND_INSTANCE_SIGNATURE`/sysfs where possible), **live** (real monitors on `technative-casper`).

## 1. DDC access (NixOS)

- [x] 1.1 Add `i2c-dev` to `boot.kernelModules` and `pkgs.ddcutil` to `services.udev.packages` in `modules/nixos/hyprland.nix`, keeping the user's uncommitted changes. Evidence: `nix eval` of `boot.kernelModules` and `services.udev.packages` for `technative-casper` in `~/lkasper-flake` with `--override-input omarchy-nix path:$PWD`
- [ ] 1.2 Verify DDC access after the switch. Evidence: `ddcutil detect` as the user lists the PHL 243B1 on `/dev/i2c-23`

## 2. brightness script

- [x] 2.1 New `modules/home-manager/brightness.nix` with `brightness` via `writeShellApplication` (runtimeInputs: hyprland, jq, brightnessctl, ddcutil, systemd for busctl, util-linux, coreutils, gnugrep, gawk); expose it as a homeManagerModule and import it. Evidence: `nix build` of the HM activation package succeeds (shellcheck passes)
- [x] 2.2 Focused-connector resolution and the backlight backend (D1, D7). Evidence: `brightness down` on eDP-1 changes `/sys/class/drm/card1-eDP-1/amdgpu_bl1/brightness`
- [ ] 2.3 `ddc-map` build/parse from `ddcutil detect`, including the no-DDC marking (D2). Evidence: `cat $XDG_RUNTIME_DIR/brightness/ddc-map` shows `DP-9 23` and `eDP-1 none`
- [ ] 2.4 Value file, seeding and coalescing writer (D4, D5). Evidence: 10 `brightness up` calls in a tight loop leave DP-9 at `getvcp 10` = seed + 50 (clamped), with at most one `ddcutil` running at any time (`pgrep -c ddcutil` sampled during the loop)
- [ ] 2.5 Failure retry and fallback (D3). Evidence: corrupt `ddc-map` to `DP-9 99`; the next `brightness up` rebuilds the map and succeeds
- [x] 2.6 Software backend via wl-gammarelay-rs D-Bus with the 10 % floor (D6, D7). Evidence: force `DP-9 none` in the map; `busctl --user get-property rs.wl-gammarelay /outputs/DP_9 rs.wl.gammarelay Brightness` tracks presses and stops at 0.1. Verified on `DP-10` (the dock's connector name changes between docks) while `/dev/i2c-23` lacked its ACL: `ddc-map` became `DP-10 none`, Brightness went 0.95, 0.9, stopped at 0.1 and returned to 1, presses after the map existed took 27 ms
- [ ] 2.7 Write `last` as `<connector> <percent>` after every change (D8). Evidence: `cat $XDG_RUNTIME_DIR/brightness/last` after each backend

## 3. Services

- [ ] 3.1 `wl-gammarelay-rs` user service bound to the graphical session. Evidence: `systemctl --user status wl-gammarelay-rs` is active and `busctl --user tree rs.wl-gammarelay` lists `/outputs/eDP_1` and `/outputs/DP_9`
- [ ] 3.2 `brightness-hotplug` user service: `socat` on `.socket2.sock`, deletes `ddc-map` on `monitoradded`/`monitorremoved` (D3). Evidence: unplug and replug the dock; `ddc-map` is gone after replug, rebuilt on the next press, and `journalctl --user -u brightness-hotplug` shows both events

## 4. Keybinds

- [ ] 4.1 `SUPER + CTRL + minus/equal` → `brightness down/up` and `XF86MonBrightnessDown/Up` → `brightness down/up` (keeping `mediaKeys`) in `_hyprland/bindings.nix`, removing any comments in touched code. Evidence: `hyprctl binds -j | jq '.[] | select(.arg|test("brightness"))'` lists four binds
- [ ] 4.2 Resize binds unchanged. Evidence: the same `hyprctl binds -j` query for `resizeactive` still lists `SUPER + -/=` and `SUPER + SHIFT + -/=`

## 5. OSD and live verification

- [ ] 5.1 `quickshell/osd/OSD.qml`: replace the sysfs backlight discovery with a `FileView` on `$XDG_RUNTIME_DIR/brightness/last`, and show the OSD on the screen matching the connector (D8). Remove comments in the file. Evidence: `qs` log has no warnings on reload, and pressing on each monitor shows the OSD on that monitor with the matching percentage
- [ ] 5.2 Live: laptop panel and DDC monitor each respond only when focused. Evidence: screen recording, or `getvcp 10` plus the sysfs value before and after a press on each
- [ ] 5.3 Live: wl-gammarelay-rs dimming combined with hyprsunset active (D6 risk). Evidence: `hyprctl hyprsunset temperature 4000` while DP-9 is software-dimmed to 50 %; a screenshot (`grim -o DP-9`) shows both warm tint and dimming
- [ ] 5.4 Link the change in bean `lkasper-hyprland-1bxm` and mark tasks done there. Evidence: `beans show lkasper-hyprland-1bxm`

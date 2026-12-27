## Why

The brightness keys only drive the laptop panel: `XF86MonBrightnessUp/Down` run `brightnessctl -e4 -n2 set 5%±` with no device, so brightnessctl picks the first backlight and an external monitor on a dock never responds. The user moves between desks and monitors of every kind (laptop panels with a kernel backlight, external monitors with DDC/CI, and monitors with neither), so the right backend changes with every dock.

The Quickshell OSD has the same blind spot. `quickshell/osd/OSD.qml` finds the first `/sys/class/backlight/*/brightness` and watches it, so it can only ever show the laptop panel.

We want two keybinds that turn brightness up and down by 5% on the **focused** monitor, whatever kind of monitor it is, with the OSD showing that monitor's value.

## What Changes

- **A `brightness` command.** `brightness up|down [output]` (built with `pkgs.writeShellApplication`) finds the focused monitor with `hyprctl monitors -j` and picks a backend for that connector:
  1. **backlight**: a backlight device under `/sys/class/drm/card*-<connector>/` is driven with `brightnessctl -d <device>`.
  2. **ddc**: the connector's I²C bus, taken from a cached map built by parsing one `ddcutil detect`, is driven with `ddcutil --bus N setvcp 10 <value>`.
  3. **software**: anything else is dimmed per output through `wl-gammarelay-rs` (`/outputs/<connector>` `Brightness` over D-Bus).
- **Instant, coalesced writes.** Each keypress updates a per-monitor value file at once. A single background writer per monitor pushes the latest value to the hardware, so slow DDC writes (~0.4 s) never drop or queue presses.
- **Hotplug-safe DDC cache.** The connector→bus map is dropped when Hyprland reports `monitoradded`/`monitorremoved`, and rebuilt (then retried once) when a DDC write fails, so a dock that renumbers connectors or buses never dims the wrong screen.
- **Keybinds.** `SUPER + CTRL + -` / `SUPER + CTRL + =` and `XF86MonBrightnessDown/Up` call `brightness down/up`. The resize binds on `SUPER + -/=` and `SUPER + SHIFT + -/=` are unchanged.
- **OSD follows the focused monitor.** The brightness OSD stops reading sysfs and instead watches the runtime value directory written by `brightness`, showing the percentage for the monitor that was just adjusted.
- **DDC access on every host.** The NixOS module loads `i2c-dev` and installs ddcutil's udev rules (seat ACL on DDC I²C devices), so any host using this flake can reach external monitors without an `i2c` group.

## Capabilities

### New Capabilities
- `monitor-brightness`: per-monitor brightness control of the focused monitor across backlight, DDC/CI and software backends, with the OSD showing that monitor's value.

## Impact

- **Nix modules**: new `modules/home-manager/brightness.nix` (script, `wl-gammarelay-rs` and hotplug-listener user services), `modules/home-manager/_hyprland/bindings.nix` (keybinds), `modules/nixos/hyprland.nix` (`i2c-dev`, ddcutil udev rules; this file currently has uncommitted user changes that must be kept).
- **Quickshell**: `quickshell/osd/OSD.qml` (brightness source).
- **Packages**: `wl-gammarelay-rs`, `ddcutil`, `brightnessctl`, `jq`, `socat`, `util-linux` (flock) as script runtime inputs.
- **Theme bundle**: not touched. No `(pair, mode)` output is added or changed.
- **Cross-repo**: `lkasper-flake`'s host-level `i2c-dev` / ddcutil udev settings for `technative-casper` become redundant but harmless.
- **Beans epic**: `lkasper-hyprland-1bxm` (per-monitor brightness control for the focused monitor).

## Non-goals

- AGS removal, and any bar redesign. Both are permanently out of scope for this programme.
- A brightness slider or per-monitor brightness widget in the bar.
- Tracking changes made with a monitor's own hardware buttons.
- HDR `sdrbrightness`, ambient-light auto-brightness and night-light/colour temperature (hyprsunset stays as it is).
- Persisting brightness across reboots or re-docks.
- Migrating `osd/` off the Theme.qml compatibility aliases.

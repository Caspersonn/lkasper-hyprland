## Context

Measured on `technative-casper` (Hyprland 0.56.0):

| Monitor | Connector | Hyprland id | Backend |
|---|---|---|---|
| BOE laptop panel | eDP-1 | 0 | `amdgpu_bl1` at `/sys/class/drm/card1-eDP-1/amdgpu_bl1`, max 65535; ddcutil marks eDP invalid |
| Philips PHL 243B1 | DP-9 (MST dock) | 1 | DDC on `/dev/i2c-23` (`DPMST`); `/sys/class/drm/card1-DP-9` has no `ddc` link |

ddcutil timings: `detect` 7.5 s; `--bus 23 getvcp 10` 0.27 s; `--bus 23 setvcp 10` ~0.38 s warm (1.4 s cold); any other selector (`--display`, `--mfg`) ~5 s because it rescans; `--sn` with Hyprland's serial fails, because Hyprland and ddcutil report different serials.

Reference scripts studied: maietta's waybar gist (hard-coded connector map, `/tmp` cache that is never invalidated, `pkill` of in-flight writes), albertnis/hypr-brightness (focused monitor via `hyprctl -j`, but `--display=<hyprland id>`, which costs 5 s and only works when the two numberings happen to match), Fennek115's `brightness.sh` (hard-coded buses, `flock -n` drops presses while busy, not per-monitor), OmmyZhang's gist (edits `sdrbrightness` in the config file).

## Decisions

### D1 Backend is chosen per connector, in a fixed order
backlight, then ddc, then software. The backlight is found under the DRM connector directory (`/sys/class/drm/card*-<connector>/*/` containing `brightness` and `max_brightness`), never "the first backlight", so a laptop with two panels or a docked laptop with its lid closed still resolves the right device.

*Rejected*: Hyprland id as `ddcutil --display` (wrong mapping, 5 s); `--sn` (serials differ); `--mfg`/`--model` (5 s rescan, ambiguous with two identical monitors).

### D2 Connector→bus map comes from one `ddcutil detect`
`detect` is the only source that maps an MST connector to its bus (`DRM connector: card1-DP-9` → `I2C bus: /dev/i2c-23`); sysfs has no `ddc` link for MST outputs. It costs 7.5 s, so it is run at most once per topology and cached in `$XDG_RUNTIME_DIR/brightness/ddc-map`. Connectors that `detect` lists as invalid, or does not list, are recorded as having no DDC so the software backend is used without rescanning on every press.

### D3 The map is invalidated by events, plus a failure retry
A `brightness-hotplug` user service reads Hyprland's `.socket2.sock` with `socat` and deletes `ddc-map` and the `value/` directory on `monitoradded`/`monitorremoved`, so a reconnected monitor is re-seeded from hardware. This is event-driven, not polled. If a `getvcp`/`setvcp` fails anyway, the map is rebuilt once and the write retried; a second failure marks the connector as having no DDC for this topology.

*Rejected*: a cache that is never invalidated (maietta). On a dock, buses and MST connector names get renumbered, and a stale entry would dim a different monitor with no error.

### D4 Value file plus a coalescing writer, instead of dropping or killing writes
The coalescing writer applies to DDC only; software writes are D-Bus-fast. Backlight presses take the same per-connector `flock` around `brightnessctl set N%±`, because parallel relative sets race and lose steps (measured: 10 parallel presses moved the panel 5 % instead of 50 %). A keypress takes a short `flock` on `value/<connector>.lock`, reads `value/<connector>` (`<percent> <vcp max>`), applies ±5 clamped to range, writes it back atomically and publishes it. A separate `flock -n` on `value/<connector>.writer` guards one writer per monitor, which loops "read value → `setvcp`" until the value it last wrote equals the file, then unlocks and re-checks once so a press that lost the `flock -n` race is never dropped. Holding the key then costs one DDC write per ~0.4 s and always ends at the final value.

*Rejected*: `flock -n` around the whole command (Fennek), which silently drops presses; `pkill` of in-flight `ddcutil` (maietta), which can leave the I²C transaction half-done.

### D5 Writes are absolute, from the cached value
Relative `setvcp 10 + 5` does not return the new value, and the OSD would need an extra 0.27 s `getvcp`. The DDC value file is seeded once per topology with `getvcp 10 --terse` and later writes are absolute. Backlight uses `brightnessctl -m set N%±`, whose machine-readable output already carries the new percentage, and software reads the D-Bus `Brightness` property on every press (cheap, and it can never go stale), so neither needs a value file.

### D6 Software fallback is wl-gammarelay-rs
It exposes one D-Bus object per output (`/outputs/DP_9`, `/outputs/eDP_1`) with a `Brightness` property, using the wlr gamma-control protocol. hyprsunset uses `hyprland-ctm-control-v1` (a colour transform matrix) instead, and both acquired their outputs without conflict when run side by side. Whether they combine visually (gamma ramp plus CTM) is still unverified and is a task.

*Rejected*: a dimming overlay layer in Quickshell (it shows up in screenshots and screen shares, and does not dim the cursor); Hyprland `sdrbrightness` (only applies to HDR/colour-managed output); hyprsunset gamma (one global value, not per output).

### D7 Ranges
Backlight and DDC span 0–100 %. The software backend has a floor of 10 %, because gamma brightness 0 makes the output fully black, with no on-screen way back. Backlight writes use brightnessctl's exponent (`-e4`) and a 1 % minimum (`-n1`), so 0 never turns the laptop panel off.

### D8 OSD reads the runtime value directory
`brightness` writes `$XDG_RUNTIME_DIR/brightness/last` as `<connector> <percent>` after every change. `OSD.qml` watches that one file with `FileView` and shows the percentage on the screen named by `<connector>`. This replaces first-backlight discovery and needs no polling. A user tmpfiles rule creates the (empty) file at login so the watch exists before the first press.

*Rejected*: the OSD querying hardware (DDC is too slow, and it would race the writer).

### D9 Keybinds
`SUPER + CTRL + -` / `=`, because `SUPER + -/=` and `SUPER + SHIFT + -/=` already resize width and height. `XF86MonBrightnessUp/Down` keep the `mediaKeys` options (repeat, works when locked) and now also follow the focused monitor.

### D10 DDC access comes from ddcutil's packaged rule at priority 60
`services.udev.packages = [ pkgs.ddcutil ]` installs `60-ddcutil-i2c.rules`, which adds the `uaccess` tag to video-adapter I²C devices. The ACL itself is applied by `RUN{builtin}+="uaccess"` in `73-seat-late.rules`, so the tag has to be set before priority 73. Measured on `technative-casper`: the rule from lkasper-flake's `hardware-udevddcutil` lands in `99-local.rules` (`services.udev.extraRules`). Devices that exist at login still get their ACL from logind, but the MST bus that appears when docking (`/dev/i2c-23`) only gets the `uaccess` tag, with no ACL. Every DDC press then fails with `EACCES`, and the monitor falls back to software dimming.

*Rejected*: an `i2c` group (needs a user-module change on every host and a re-login), and `services.udev.extraRules` (priority 99, so too late on hotplug).

## Bundle contract

Not touched. Nothing is added to or changed in the `(pair, mode)` bundle or in `current/`.

## Risks

- The wl-gammarelay-rs gamma ramp and the hyprsunset CTM may not combine cleanly. Mitigation: verify live (task 5.3); if they do conflict, the software backend is the only one affected.
- `ddcutil detect` blocks the first DDC press after hotplug for ~7.5 s. The OSD also waits for it, because the backend (and so the seed) is unknown until the map exists. Mitigation: it happens once per topology, presses during the scan queue on the map lock instead of starting more scans.
- MST docks occasionally refuse DDC. This is covered by the failure path in D3, which falls back to software.
- If `detect` runs while the bus has no ACL (D10), the connector is cached as `none` and stays software-dimmed until the next `monitoradded`/`monitorremoved`. Not caching would instead cost a 5 s rescan on every press. Accepted, because with D10 the ACL and the hotplug event arrive together.

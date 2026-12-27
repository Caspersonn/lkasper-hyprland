---
# lkasper-hyprland-48rq
title: Monitor enable state does not apply
status: completed
type: bug
priority: normal
created_at: 2026-12-27T16:44:22Z
updated_at: 2026-12-27T18:48:47Z
---

## Summary
Toggling a monitor's enable/disable state in the Quickshell monitor manager reports `<monitor>: enabled state did not apply` and the change is not applied.

## Location
- `quickshell/monitor-manager/MonitorService.qml`: `buildMonitorLuaLine()`, `apply()`, `verifyApply()`
- `quickshell/monitor-manager/MonitorManager.qml`
- Persisted monitor config: `~/.config/hypr/monitors.lua` or `~/.config/hypr/monitors.conf`

## Steps to reproduce
1. Open the monitor manager with `SUPER + D`.
2. Select a monitor and toggle Enable/Disable.
3. Apply the changes.

## Current behaviour
The apply error banner shows `<monitor>: enabled state did not apply`. The Lua config includes `hl.monitor({ output = "<name>", disabled = true })` when disabling a monitor, but verification compares the live disabled state from `hyprctl -j monitors all` against the requested edit and treats the mismatch as a failure.

## Expected behaviour
Enabling or disabling a monitor applies successfully, persists to the monitor config, and survives Hyprland reloads and restarts. Verification succeeds for the real live state and no `enabled state did not apply` error is shown on success.

## Constraints
- Do not add code comments; remove existing comments from files touched.
- Keep monitor persistence in `monitors.lua` on Lua configs and `monitors.conf` on conf configs.


## Resolution
In `quickshell/monitor-manager/MonitorService.qml`, `buildMonitorLuaLine()` now emits `disabled = false` explicitly for enabled monitors and always includes `transform` and `mirror` fields. Hyprland's `hl.monitor` copies fields from the existing monitor rule for the same output before applying supplied fields, so omitting `disabled = false` left a previously disabled monitor disabled; omitting cleared `transform`/`mirror` could likewise preserve stale values. Explicit fields make enabling persist and verification pass.

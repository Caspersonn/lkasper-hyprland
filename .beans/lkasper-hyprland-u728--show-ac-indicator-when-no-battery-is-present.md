---
# lkasper-hyprland-u728
title: Show AC indicator when no battery is present
status: completed
type: bug
priority: normal
created_at: 2026-12-27T16:44:22Z
updated_at: 2026-12-28T11:10:49Z
---

## Summary
On a device without a battery, the Quickshell bar shows a battery percentage of `99%` instead of an AC indicator.

## Location
- `quickshell/bar/SystemInfo.qml`: battery polling command and battery properties
- `quickshell/bar/Bar.qml`: battery pill rendering
- `quickshell/bar/BatteryPopup.qml`: battery popup using `UPower.displayDevice`

## Current behaviour
`SystemInfo.qml` polls `/sys/class/power_supply/BAT*/capacity` and `/sys/class/power_supply/BAT*/status`, falling back to `99` and `Discharging` when no `BAT*` device exists. The bar therefore renders a normal 99% battery indicator on desktops and other devices without a battery.

## Expected behaviour
When no battery is present, the bar battery pill shows the AC indicator `󱐥 AC` instead of a battery icon and percentage. Devices with a battery keep the existing percentage, icon, charging state, and colour behaviour. The battery popup must not display fake battery data on a device without a battery.

## Constraints
- Do not add code comments; remove existing comments from files touched.
- Use the existing semantic theme tokens for the AC indicator colour.


## Resolution
`quickshell/bar/SystemInfo.qml` now detects `/sys/class/power_supply/BAT*`; when absent it sets `hasBattery = false`, `batteryLevel = "AC"`, and `batteryIcon = "󱐥"`. `quickshell/bar/Bar.qml` uses `Theme.textSecondary` for the AC indicator, labels the pill `Power: AC`, and disables opening `BatteryPopup` when no battery exists. Existing battery parsing and charging/level icons are preserved.

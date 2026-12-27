---
# lkasper-hyprland-1bxm
title: Per-monitor brightness control for the focused monitor
status: in-progress
type: feature
priority: normal
created_at: 2026-12-09T09:19:03Z
updated_at: 2026-12-09T10:22:38Z
---

SUPER+CTRL+-/= and XF86MonBrightness keys adjust brightness of the focused monitor by 5%: backlight via brightnessctl, external via cached ddcutil bus, wl-gammarelay-rs software fallback. Quickshell OSD shows the focused monitor's value. OpenSpec change: openspec/changes/per-monitor-brightness/



## Progress
- [x] 1.1 i2c-dev + ddcutil udev rules (nix eval)
- [x] 2.1 lkh-brightness module, script builds (shellcheck)
- [x] 2.2 backlight backend on eDP-1, serialised with flock
- [ ] DDC (2.3-2.5), software (2.6), services (3.x), binds (4.x), OSD (5.x): need home-manager switch and the DP-9 dock

---
# lkasper-hyprland-44rr
title: Undescribed Lua keybinds show Run command in overlay
status: completed
type: bug
priority: normal
created_at: 2026-12-27T17:07:45Z
updated_at: 2026-12-27T17:07:45Z
openspec-link: openspec/changes/archive/2026-12-27-quickshell-keybind-overlay/proposal.md
---

## Summary
In the Quickshell keybind overlay, binds created by Lua hl.dsp.exec_cmd without a description all render as "Run command" in the Other group. hyprctl binds -j reports only a numeric internal callback id as arg, so the dispatcher fallback cannot distinguish them.

## Location
- modules/home-manager/_hyprland/bindings.nix
- config.nix default quick_app_bindings
- quickshell/keybind-overlay/KeybindModel.js

## Expected behaviour
Every default bind has a meaningful [Group] Label description, so quick app, mouse/wheel, media, and power profile binds show readable groups and labels. Undescribed external binds keep the dispatcher fallback.

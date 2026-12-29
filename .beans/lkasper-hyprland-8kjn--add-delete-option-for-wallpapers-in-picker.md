---
# lkasper-hyprland-8kjn
title: Add delete option for wallpapers in picker
status: completed
type: feature
priority: normal
created_at: 2026-12-29T17:42:43Z
updated_at: 2026-12-29T17:50:42Z
---

## Summary
Add a delete action to the Quickshell wallpaper picker so wallpapers can be removed without manual filesystem or git commands.

## Expected behaviour
- Delete a wallpaper from the runtime library and synced Git repository.
- Handle the active wallpaper safely (switch first or refuse deletion).
- Reuse the wallpaper-add helper lock, retry status, and no-force push semantics.
- Clean up the cached theme bundle and ensure removed wallpapers are pruned on other devices after sync.

## Constraints
- Do not add code comments; remove existing comments in touched files.
- Use semantic Theme tokens and preserve the existing overlay style.
- Do not touch AGS.


## Resolution
Added Delete action to `quickshell/wallpaper-picker/WallpaperPicker.qml` and Nix-managed `wallpaper-remove` helper in `lib/theme-commands.nix`, installed via `modules/home-manager/themes.nix` along with runtime-library pruning during activation. Delete refuses the active wallpaper, removes runtime and synced Git copies using the shared lock/status/retry/no-force push flow, cleans the cached theme bundle, and reports inline status. Verified with `scripts/tests/wallpaper-remove.test.sh`, `scripts/tests/wallpaper-add.test.sh`, `scripts/tests/theme-commands.test.sh`, isolated `qs -p` QML delete/refusal test, 40/40 Node tests, nixfmt, and git diff check.

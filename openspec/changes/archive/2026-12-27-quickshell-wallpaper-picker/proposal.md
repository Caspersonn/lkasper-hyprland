## Why

The Quickshell shell has no wallpaper picker. The only existing picker lives in the legacy AGS shell (`ags/windows/wallpaper-picker/`), which is out of scope and cannot be reused. Wallpapers currently sit in a flat `wallpapers/` directory and are paired through `wallpapers/pairs.nix`. The user wants two explicit mode directories (`light/` and `dark/`) and a Quickshell popup in the same visual style as the launcher and monitor editor that shows wallpapers and lets a new background be selected. Theme state and `(pair, mode)` bundles remain the single source of truth, so selection must go through `theme-switch` rather than writing wallpaper state directly.

## What Changes

- Reorganize source images into `wallpapers/light/` and `wallpapers/dark/`, keeping the explicit pair registry in `wallpapers/pairs.nix` with light members in the light directory and dark members in the dark directory. Evaluation rejects unpaired, duplicate, missing, malformed, and wrong-role images with the offending path or pair role named.
- Deploy runtime mode directories at `~/.local/share/lkasper-hyprland/wallpapers/light/` and `.../dark/`, while keeping the existing `pairs.json` shape and flat compatibility copies so the out-of-scope AGS picker is not changed.
- Add a Quickshell wallpaper picker overlay under `quickshell/wallpaper-picker/` in the launcher/monitor-editor style: full-screen overlay, centered 900x620 card, backdrop/Escape close, exclusive keyboard focus, keyboard navigation, 3-column thumbnail grid, current-pair marker, loading/error/empty states, and switch-error handling. It reads the active mode's runtime directory and consumes semantic `Theme` tokens directly.
- Load state, `pairs.json`, and the runtime mode directory listing through one on-open snapshot command parsed by `WallpaperModel.js`; refresh on open with no polling timer.
- Selecting a pair runs `theme-switch <pair>` through the existing theme command, preserves the active mode, updates wallpaper/palette/state through that command, and closes the popup on success. On failure the popup stays open with an error. The picker never writes `state`, relinks `current`, or calls hyprpaper directly.
- Instantiate the popup in `quickshell/shell.qml`, expose `qs ipc call wallpapers toggle`, and bind `SUPER + W` in `modules/home-manager/quickshell.nix`.
- Add `quickshell/wallpaper-picker/tests/model.test.js` and `wallpapers/tests/validation.test.js` for the model and directory validation.
- Keep `(pair, mode)` bundle outputs and meanings unchanged: `wallpaper.path`, `ui-theme.json`, `current`, `state`, and all existing files keep their contracts. No breaking changes.

## Capabilities

### New Capabilities
- `quickshell-wallpaper-picker`: light/dark wallpaper directory layout and a Quickshell overlay that selects wallpapers through the existing theme switch.

### Modified Capabilities
None.

## Impact

- **Wallpaper sources and generator**: images moved to `wallpapers/light/` and `wallpapers/dark/`; `wallpapers/pairs.nix` role filenames remain unchanged; `wallpapers/regenerate-palettes.sh`, `lib/themes.nix` updated; `wallpapers/tests/validation.test.js` added.
- **Home Manager**: `modules/home-manager/themes.nix` deploys the mode directories, flat compatibility copies, and unchanged `pairs.json`; `modules/home-manager/hyprpaper.nix` preloads images from the mode directories; `modules/home-manager/quickshell.nix` gains the `SUPER + W` binding.
- **Quickshell**: new `quickshell/wallpaper-picker/` popup, model, and tests; `quickshell/shell.qml` instantiates it.
- **Runtime paths**: mode directories under `~/.local/share/lkasper-hyprland/wallpapers/`; `pairs.json` keeps its existing map shape.
- **Theme contract**: `(pair, mode)` bundles, `wallpaper.path`, `ui-theme.json`, `state`, and `current` semantics are unchanged.
- **Out of scope and untouched**: `ags/` (including the legacy AGS picker), `openspec/changes/light-dark-mode-switch/`, and theme state ownership.
- **Beans**: no feature epic bean was requested for this feature (OpenSpec-only request). Related existing beans: `lkasper-hyprland-2m3q` (wallpaper pair registry) and `lkasper-hyprland-o51v` (light/dark theming).

## Non-goals

- Removing or changing AGS or its wallpaper-picker capability.
- Redesigning the bar or the monitor manager.
- Changing palette generation math, contrast rules, or any `(pair, mode)` bundle output.
- Browsing arbitrary external folders or adding images from the popup; the picker shows the deployed light/dark directories.
- Changing `state`, `current`, or `theme-apply`/`theme-switch`/`theme-toggle` contracts.
- Editing or completing `openspec/changes/light-dark-mode-switch/`.

## Context

Wallpapers were flat files in `wallpapers/` with an explicit pair registry in `wallpapers/pairs.nix`. `lib/themes.nix` validates that every image belongs to exactly one pair and generates a complete bundle for every `(pair, mode)` in the Nix store. `modules/home-manager/themes.nix` deploys wallpapers to `~/.local/share/lkasper-hyprland/wallpapers/<image>` and writes `pairs.json`; `hyprpaper.nix` preloads all pair images. Theme state is `<pair> <mode>` in `~/.config/lkasper-hyprland/state`; `current` is a symlink to the active bundle, and `theme-apply`, `theme-state`, `theme-toggle`, and `theme-switch` are the only supported theme-state writers.

The legacy AGS picker reads `pairs.json` and flat runtime files, shows a 3-column grid with arrow/Enter/Escape handling, marks the current pair, and invokes `theme-switch <slug>`. AGS is permanently out of scope and must not be touched. The Quickshell shell (`quickshell/`) had no wallpaper picker. Existing Quickshell overlays (`AppLauncher.qml`, `MonitorManager.qml`, `KeybindOverlay.qml`) establish the visual pattern: full-screen overlay PanelWindow, exclusive keyboard focus, backdrop click and Escape close, centered card with radius 16 and semantic `Theme` tokens.

## Goals / Non-Goals

**Goals:**
- Organize wallpaper sources into `wallpapers/light/` and `wallpapers/dark/` while keeping pair semantics and eval-time validation.
- Provide a Quickshell wallpaper picker in the launcher/monitor-editor style that lists the active mode directory and selects a wallpaper through `theme-switch`.
- Preserve AGS compatibility without modifying AGS, and preserve the `(pair, mode)` bundle contract.

**Non-Goals:**
- AGS changes or removal, including the legacy AGS picker.
- Changing palette generation or any bundle output.
- Browsing arbitrary folders or adding wallpapers from the UI.
- Changing theme command/state contracts.

## Decisions

### D1 — Explicit pairs with source images under mode directories
Source images moved to `wallpapers/light/` and `wallpapers/dark/`. `wallpapers/pairs.nix` was left unchanged because its values are already role filenames (for example `light = "beach-light.png"`), which are now resolved inside the matching mode directory. Eval-time validation checks each directory separately and also preserves the global basename uniqueness required by the legacy flat copies: every image in a mode directory must be claimed by exactly one pair's matching role, every reference must exist in the right directory, and duplicate, missing, malformed, or wrong-role claims fail evaluation with the offending path or pair role named. A wrong-role reference to an image that exists in the other mode directory reports that it is in the wrong mode directory.

Explicit pair entries are retained rather than inferring pairs from filenames because pair names, palette files, and bundle names must stay stable, and unrelated filenames can be paired. A single flat directory is rejected because the requirement is two distinct mode directories; storing only one directory per mode without pair metadata would break palette generation.

### D2 — Runtime deployment exposes mode directories and keeps legacy flat copies
`modules/home-manager/themes.nix` deploys each image to `~/.local/share/lkasper-hyprland/wallpapers/light/<file>` or `.../dark/<file>`, matching the source layout, using `wallpaperPath mode image` from `lib/themes.nix`. It also keeps the existing flat path `.../wallpapers/<file>` and unchanged `pairs.json` shape. The flat copies are Home Manager file links to the same Nix store sources, so they add no image data and the out-of-scope AGS picker continues to resolve its paths untouched. `modules/home-manager/hyprpaper.nix` preloads from the mode directories and keeps the default dark beach wallpaper path under `dark/`.

### D3 — Selection goes through theme-switch, never direct writes
The picker reads `state` to get `<pair> <mode>`, renders thumbnails from that mode's runtime directory, and invokes `theme-switch <pair>` on selection. The command runs through `["sh", "-c", "theme-switch \"$1\"", "theme-switch", pendingPair]` so a missing or failing command exits with a nonzero status instead of leaving the picker stuck. On success the picker closes; on failure it stays open and shows `Unable to switch wallpaper`. `theme-switch` preserves mode, writes `state`, relinks `current`, updates the wallpaper via `hyprpaper`, and reloads themed applications. The picker itself never writes `state`, never modifies `current`, and never invokes `hyprpaper` directly. Rejected alternatives: writing `state` plus relinking directly (duplicates theme-command logic and breaks the single-writer rule); calling `hyprctl hyprpaper wallpaper` alone (leaves palette and app configs stale and splits the source of truth); calling `theme-apply <pair> <mode>` from a stale mode read (risks overwriting a newer mode).

### D4 — Picker styling and snapshot loading
`quickshell/wallpaper-picker/` uses the same overlay structure as `AppLauncher.qml` and `MonitorManager.qml`: a full-screen `PanelWindow` overlay with exclusive keyboard focus, backdrop click/Escape close, and a centered 900x620 card radius 16 with semantic `Theme` surfaces and border. On each open, one `Process` runs `sh -c` to print three marker sections: `STATE` (the state file), `PAIRS` (`pairs.json`), and `FILES` (runtime listing lines `<mode>/<filename>`). `WallpaperModel.parseSnapshot` parses those sections with `parseState`, `parseManifest`, `parseListing`, and `resolveWallpaper`, sorting pairs deterministically and returning only entries whose active-mode image exists in the runtime directory. The 3-column `GridView` supports arrow-key movement, Enter to select, hover/click selection, a visible current-pair marker, switching-error text, and loading/empty/error states for malformed or missing state, manifest, or empty directories. It consumes semantic `Theme` tokens directly (`Theme.background`, `Theme.surface`, `Theme.surfaceHover`/`surfaceSelected`, `Theme.text`, `Theme.border`, `Theme.overlay`, `Theme.accent`, `Theme.error`) and introduces no compatibility aliases, palette indexes, hardcoded colours, or polling timers. Data is refreshed only when the popup opens, so a changed mode or manifest appears on the next open.

### D5 — Bundle contract and theme state remain unchanged
This change does not alter `(pair, mode)` bundle generation or any bundle output name or meaning. `wallpaper.path` still points to the active wallpaper image (now located under a mode directory in the Nix store), `ui-theme.json` and all config files are unchanged, and `state` still contains `<pair> <mode>`. No new bundle output is added. The existing `light-dark-mode-switch` capability deltas are left untouched; this change adds a Quickshell-specific capability rather than modifying the legacy AGS `wallpaper-picker` capability. The change is non-breaking.

## Risks / Trade-offs

- The compatibility flat copies add duplicate path entries in the runtime tree; both point to the same Nix store files, so disk usage does not grow, but path-listing checks must expect both layouts. Global basename uniqueness is still enforced to avoid collisions between these flat copies.
- A wallpaper added to a directory without a pair entry fails evaluation rather than appearing in the picker; this matches the existing pair-registry invariant.
- Reading `pairs.json`, `state`, or the runtime directory listing in QML must tolerate malformed or missing runtime files; the parser and empty/error state cover that without crashing the shell.
- The popup relies on `theme-switch` being on the shell `PATH`; the command wrapper makes a missing command fail visibly, and task verification uses a sandbox mock so the user's real wallpaper/state is untouched.

## Migration

Move the existing wallpaper images into `wallpapers/light/` and `wallpapers/dark/` and update path references in `wallpapers/regenerate-palettes.sh`, `lib/themes.nix`, `hyprpaper.nix`, and `themes.nix`. `wallpapers/pairs.nix` role filenames, palette files, and bundle names remain valid; no user state migration is required. `pairs.json` keeps its map shape so existing consumers continue reading filenames unchanged.

## Why

The wallpaper overlay currently lists paired wallpapers from a static Nix-generated `(pair, mode)` bundle pipeline. Adding a wallpaper requires pairing light and dark images, running the custom `wallust`/Python palette scripts, committing generated palettes, and rebuilding the host. Themes are also split between wallpaper-derived outputs and hardcoded retrobox values, and there is no way to bring a new wallpaper in from the overlay or carry it to other devices automatically.

The user wants the wallpaper overlay expanded into a zero-manual workflow: wallpaper colors generated automatically by matugen across all themed applications, new wallpapers added from the `SUPER + W` popup and synced automatically through Git to the `lkasper-hyprland` repository, and automatic flake update/rebuild on devices using `lkasper-flake`.

## What Changes

- **BREAKING** Replace the static custom palette/pair pipeline with runtime matugen generation. Add the official `InioX/matugen-themes` repository as a non-flake flake input and generate `~/.config/matugen/config.toml` with Nix-pointed template inputs and runtime bundle outputs. Remove `wallpapers/regenerate-palettes.sh`, `wallpapers/palette-tool.py`, committed `wallpapers/palettes/`, `wallpapers/base16-template.json`, and `wallpapers/pairs.nix` pairing requirements.
- Use official matugen templates for ghostty, btop, Clipse, GTK, opencode, Yazi, and Hyprland, and minimal declarative matugen templates in the repository for outputs whose official templates do not preserve the existing public contracts or tmux popup transparency (`ui-theme.json`, `wallpaper.path`, colors JSON, `nvim.lua`, foot, fish, tmux, Starship, Hyprlock). No custom color math or manual palette regeneration scripts remain.
- Materialize runtime bundles at `~/.local/share/lkasper-hyprland/themes/<wallpaper-id>/<mode>/` through `theme-apply`, preserving public file names and contracts, including `ui-theme.json` schema 1 with nine lowercase `#rrggbb` roles. `theme-apply`, `theme-state`, `theme-toggle`, and `theme-switch` remain the only writers of `state` and `current`; generation failures leave the previous state, symlink, and bundle intact, and old static `<pair> <mode>` state migrates automatically on activation or apply.
- Store light and dark wallpapers as independent mode directories (`wallpapers/light/`, `wallpapers/dark/`) with `.png`, `.jpg`, and `.jpeg` support and filename-stem IDs. No opposite-mode sibling, pair entry, or committed palette is required; duplicate IDs within one mode fail validation.
- Add `lkasper-hyprland.wallpaperSync.repoDir`, `remote`, and `branch` options and a Nix `writeShellApplication` `wallpaper-add` helper. It validates images, copies to the runtime library and repository, serializes concurrent imports, commits only the new wallpaper path, pushes without force, keeps local files on push failure, records retryable status, and retries on the next add or overlay open.
- Extend the `SUPER + W` Quickshell overlay with an Add wallpaper action using the active mode, a `.png/.jpg/.jpeg` file chooser, inline progress/error/status, duplicate-submit protection, grid refresh, and retry feedback. The picker uses semantic `Theme` tokens directly and continues selecting through `theme-switch <wallpaper-id>`; it never writes theme state, calls matugen, or invokes Git directly.
- Provide the external `lkasper-flake` auto-update/rebuild contract as `lib/lkasper-flake-sync.nix`, documentation, and a shell test harness. The external service compares the configured remote branch with the `lkasper-hyprland` lock revision, updates only that input, verifies the lock, rebuilds, and restores the lock on failure.
- Update README and docs for the zero-manual matugen workflow, independent wallpaper library, sync configuration, and external host prerequisite. Keep AGS untouched and out of scope.

## Capabilities

### New Capabilities
- `wallpaper-matugen-theming`: runtime matugen generation of all themed application outputs from the selected wallpaper using official templates plus minimal contract-preserving templates.
- `wallpaper-library-sync`: independent mode wallpaper library plus locked, commit-only-new-path Git synchronization to the `lkasper-hyprland` repository and the external `lkasper-flake` update/rebuild contract.
- `quickshell-wallpaper-import`: the Quickshell wallpaper overlay Add action and import flow, including file chooser, status/error handling, grid refresh, and selection through theme commands.

### Modified Capabilities
None.

## Impact

- **Wallpaper library and tests**: new independent images `wallpapers/{light,dark}/{beach.png,ghibli.png}`; removed old images, pairs, palettes, base16 template, and custom scripts; rewritten `wallpapers/tests/validation.test.js`.
- **Nix and theme generation**: `flake.nix`/`flake.lock` add the `matugen-themes` non-flake input; `config.nix` adds `wallpaperSync`; `lib/themes.nix` validates independent mode directories; `lib/theme-commands.nix` implements runtime matugen bundle generation, atomic state/current updates, migration, toggle/switch behavior, and `wallpaper-add`; `modules/home-manager/themes.nix` installs matugen, generates the matugen config, seeds the runtime library, and keeps runtime symlinks; `modules/home-manager/matugen-templates/` contains minimal declarative gap templates.
- **Compositor, wallpaper, and picker**: `modules/home-manager/hyprpaper.nix` uses independent runtime image paths; `modules/home-manager/_hyprland/configuration.nix` consumes the returned Hyprland color table; `modules/home-manager/quickshell.nix` installs zenity; `quickshell/wallpaper-picker/WallpaperPicker.qml`, `WallpaperModel.js`, and `tests/model.test.js` support independent images and import status.
- **External sync contract and documentation**: `lib/lkasper-flake-sync.nix`, `docs/lkasper-flake-sync.md`, `scripts/tests/lkasper-flake-sync.test.sh`, `scripts/tests/theme-commands.test.sh`, `scripts/tests/wallpaper-add.test.sh`, and README updates.
- **Runtime state**: new runtime wallpaper library and matugen bundles under `~/.local/share/lkasper-hyprland/`; `~/.config/lkasper-hyprland/state` and `current` keep their existing contracts; wallpaper sync status lives at `~/.local/share/lkasper-hyprland/wallpaper-sync.status`.
- **Out of scope and untouched**: `ags/`, bar redesign, legacy AGS wallpaper picker, and the external `lkasper-flake` host checkout (not present in this workspace).
- **Beans**: no feature epic bean was requested for this OpenSpec-only request; create and link one if the user confirms.

## Non-goals

- Removing or changing AGS; AGS removal and the legacy AGS picker are permanently out of scope.
- Redesigning the bar or monitor manager beyond preserving existing contracts and semantic tokens.
- Keeping custom palette-generation scripts, committed palettes, manual regeneration commands, or `wallust`/`pywal`.
- Cloud storage sync services such as Syncthing or Nextcloud; synchronization is Git-based through the configured repository.
- Browsing arbitrary folders beyond the file chooser for importing supported image files into the active mode.
- Automatically editing or rebuilding the external `lkasper-flake` repository from this checkout.

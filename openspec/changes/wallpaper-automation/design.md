## Context

The previous theme pipeline declared wallpaper pairs in `wallpapers/pairs.nix`, generated committed base16 palettes per image with `wallust` and `wallpapers/palette-tool.py`, and rendered complete static `(pair, mode)` bundles into the Nix store from `lib/themes.nix`. `theme-apply` only selected an already-built Nix-store bundle and repointed `current`. The Quickshell picker could only select existing pairs and could not import new images.

This change replaces that static generator with runtime generation from matugen 4.2.0. Wallpaper sources are independent images in `wallpapers/light/` and `wallpapers/dark/` and are seeded into a writable runtime library. Theme commands generate runtime bundles under `~/.local/share/lkasper-hyprland/themes/<wallpaper-id>/<mode>/`; the active selection remains `state` plus the `current` symlink. New wallpapers are added through the Quickshell overlay and synchronized with Git through a Nix-managed helper.

## Goals / Non-Goals

**Goals:**
- Generate all themed application outputs at runtime from the selected wallpaper and mode using matugen and official `InioX/matugen-themes` templates.
- Keep no manual palette generation, no committed palettes, and no custom color-math scripts.
- Allow importing wallpapers from the `SUPER + W` popup with automatic Git commit/push sync and retry on failure.
- Preserve the public `current/` file contract, `ui-theme.json` schema 1, lowercase `#rrggbb` roles, and `state` format.
- Keep the Quickshell UI on semantic `Theme` tokens and independent of direct theme-state or Git writes.

**Non-Goals:**
- AGS changes or removal; AGS is permanently out of scope.
- Changing the bar or redesigning existing monitor/notification components.
- Cloud sync services or arbitrary external folder browsing.
- Running the external `lkasper-flake` service from this repository.

## Decisions

### D1 — matugen is the only color generator and official templates are consumed via a non-flake flake input

`flake.nix` adds `matugen-themes = { url = "github:InioX/matugen-themes"; flake = false; };`. The official repository has no `flake.nix`, so it is consumed as a plain source input and its template paths point into the Nix store. `modules/home-manager/themes.nix` generates `~/.config/matugen/config.toml` with `[config] version_check = false`, `prefer = "saturation"`, and template entries whose `input_path` values reference the flake input templates or the repository's minimal declarative templates. `theme-apply` runs `matugen --config ~/.config/matugen/config.toml --prefer saturation --prefix "$stage/" --mode "$mode" image "$image"`.

Official templates are used directly for Ghostty, btop, Clipse (`clipse_theme.json` -> `clipse-theme.json`), GTK (`gtk-colors.css` -> `gtk.css`), opencode (`opencode-colors.json` -> `opencode.json`), Yazi, and Hyprland (`hyprland-colors.lua` -> `hypr.lua`). The official Quickshell, foot, tmux, Starship, Neovim, and Hyprlock templates either target a different Quickshell JSON shape, emit only a dark section with hardcoded ANSI colors, drop existing tmux status/popup styles, replace the prompt layout, or require plugin conventions that do not match this repository's public bundle contract. Those outputs and `ui-theme.json`, `wallpaper.path`, `colors.json`, `colors-ansi.json`, `fish.fish` use minimal declarative templates in `modules/home-manager/matugen-templates/` that only map matugen color roles and never perform color math. All templates are refreshed by `nix flake update`, not manual copying.

### D2 — Runtime bundles preserve the public contract; generation is atomic and migrating old state is automatic

Bundles move from Nix-store paths to `~/.local/share/lkasper-hyprland/themes/<wallpaper-id>/<mode>/`. The public file names and contents shape stay unchanged: `ui-theme.json` keeps schema 1, mode, and nine lowercase `#rrggbb` roles; `wallpaper.path`, `colors.json`, `colors-ansi.json`, `nvim.lua`, `foot.ini`, `ghostty`, `clipse-theme.json`, `fish.fish`, `tmux.conf`, `btop.theme`, `starship.toml`, `hypr.lua`, `hyprlock.conf`, `gtk.css`, `opencode.json`, and `yazi-theme.toml` are all written.

`theme-apply` validates arguments and the runtime image, generates into a staged directory, verifies every expected output is non-empty, validates `ui-theme.json` with jq, verifies `wallpaper.path` matches the selected image, then swaps the bundle with rollback and atomically updates `current` and `state`. Failures remove staging artifacts and leave the previous state, current symlink, and bundle intact. Existing static `<pair> <mode>` state and static `current` are resolved against the matching runtime image on activation or apply; successful generation replaces the static symlink, while failure reports an error and keeps the old selection. The old static generator and committed palettes are removed, so this is a breaking storage change documented in the proposal.

### D3 — Wallpapers are independent mode files

Source and runtime wallpaper libraries live in `light/` and `dark/` directories with `.png`, `.jpg`, and `.jpeg` files. The filename stem is the wallpaper ID. The same ID is allowed independently in each mode, with no sibling, pair manifest, or palette requirement. Duplicate stems within one mode and unsupported extensions fail validation with the offending path named.

`theme-switch <id>` validates the target exists in the active mode and calls `theme-apply`. `theme-toggle` keeps the same ID when that ID exists in the target mode; otherwise it chooses the first sorted target-mode image deterministically. An empty target mode fails with an error and leaves state/current unchanged.

### D4 — Import sync is a locked, commit-only-new-path Git helper

`lkasper-hyprland.wallpaperSync` exposes `repoDir` (nullable, default null), `remote` (default `origin`), and `branch` (default `main`). `wallpaper-add` is a `writeShellApplication` with `runtimeInputs` for coreutils, git, and util-linux (flock). It accepts `<light|dark> <image>` or `--retry`. It validates that the source is readable with a supported extension and no large case-folded collision in the runtime or repository mode directory, acquires `$HOME/.local/share/lkasper-hyprland/wallpaper-sync.lock`, copies via temporary files into both runtime and repo `wallpapers/<mode>/`, stages only that path, commits with `git commit --only`, and pushes `HEAD:<branch>` without force. Unrelated staged and unstaged changes are untouched.

On push failure, the local runtime copy, repo file, and local commit remain usable; `$HOME/.local/share/lkasper-hyprland/wallpaper-sync.status` records `<mode> <filename>` and the helper prints a `PENDING` result. The next add or overlay open calls `--retry`; a successful retry clears the status and prints `RETRIED`. `--retry` with no status prints `OK none` before repo validation. The helper never writes `state`, `current`, theme bundles, or AGS. Test overrides `LKH_WALLPAPER_SYNC_REPO_DIR`, `LKH_WALLPAPER_SYNC_REMOTE`, and `LKH_WALLPAPER_SYNC_BRANCH` exist for isolated temp-repository tests and default to the Nix-configured options.

### D5 — External lkasper-flake auto-update/rebuild contract

The external `lkasper-flake` repository owns the host service/timer. `lib/lkasper-flake-sync.nix` provides the reusable `writeShellApplication` (coreutils, git, jq, nix, util-linux): it compares the configured remote branch head with the `lkasper-hyprland` node revision in `flake.lock`, exits without rebuilding when unchanged, backs up `flake.lock`, runs `nix flake update lkasper-hyprland --flake <dir>`, verifies the locked revision matches the remote head, runs `nixos-rebuild switch --flake <dir>`, and restores the lock and fails when update or rebuild fails. A flock serializes runs, logs go to stderr, and `scripts/tests/lkasper-flake-sync.test.sh` exercises skip, update/rebuild, and rollback with fakes. `docs/lkasper-flake-sync.md` documents the service/timer example and required environment. The external repository is not present in this checkout, so automatic host rebuild cannot be executed here.

### D6 — The picker imports through the helper and selects through theme commands

`quickshell/wallpaper-picker/WallpaperPicker.qml` keeps the full-screen overlay/card style, exclusive keyboard focus, Escape/backdrop close, keyboard navigation, 3-column GridView, current marker, semantic `Theme` tokens, and no polling timers. `Add` launches a zenity `.png/.jpg/.jpeg` file chooser targeting the active mode. Import runs `wallpaper-add <mode> <path>` via `Process` with a duplicate-submit guard, inline status/error text, and a grid refresh on success/pending. Opening the overlay runs `wallpaper-add --retry` in the background and first loads `state`, both mode listings, and sync status via a single snapshot command. Entry selection continues to run `theme-switch <id>` and closes on success while keeping the overlay open with inline error on failure. The picker never writes state/current, calls matugen, or calls git directly; the helper is the only Git path.

## Risks / Trade-offs

- Existing custom palette coverage differed from the official matugen templates; minimal declarative templates are maintained in this repository where official outputs do not preserve public contracts, so those files must be kept in sync with bundle consumers.
- Runtime generation happens on wallpaper/mode changes instead of Nix build; a missing matugen config or template error fails the selection while preserving the previous generation. Validation in `theme-commands.test.sh` covers stderr/cleanup/rollback.
- `matugen-themes` is a plain source input (`flake = false`) and updates through `nix flake update`; there is no upstream flake lock of its own.
- Git push failures leave local commits unpushed until retry; conflicting remote history is intentionally not force-pushed and requires manual conflict resolution.
- `lkasper-flake` is external and absent from this workspace; only its sync script, documentation, and isolated harness are verified here.
- Old consumers that expect Nix-store bundle paths rather than runtime paths must use `~/.config/lkasper-hyprland/current` as the public interface; the file names inside remain unchanged.

## Migration

On the first Home Manager activation or `theme-apply` after upgrading, runtime wallpaper libraries are seeded from the repository images and the existing `<pair> <mode>` state is matched to the runtime image in that mode (including legacy `<pair>-<mode>` image names and old `current/wallpaper.path` fallback). A runtime matugen bundle is generated and `current`/`state` are atomically replaced only on success; if generation fails, the old state/current and static bundle remain intact and an error is reported. User-imported runtime files are preserved. No manual palette regeneration or pairing step is required.

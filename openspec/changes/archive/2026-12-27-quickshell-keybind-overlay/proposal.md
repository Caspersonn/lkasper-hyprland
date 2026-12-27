## Why

The Quickshell shell has overlays for the launcher, monitor editor, notifications, and OSD, but no way to inspect the active Hyprland keybinds. The only existing cheatsheet lives in the legacy AGS shell (`ags/windows/shortcuts/`), which is out of scope, filters out binds without descriptions, and does not reflect the current Quickshell and Hyprland keybind setup. The user needs a Quickshell overlay in the same visual style as the launcher and monitor editor that shows all keybinds configured in Hyprland.

## What Changes

- Add a Quickshell keybind overlay under `quickshell/keybind-overlay/` using the launcher/monitor-editor style: full-screen overlay, centered card, exclusive keyboard focus, backdrop click and Escape close, and scrollable grouped content. It consumes semantic `Theme` tokens directly.
- Read `hyprctl binds -j` fresh each time the overlay opens, with no polling. Display every bind returned, including binds without descriptions and mouse or media keys.
- Parse `[Group] Label` descriptions into grouped sections, put undeclared/undescribed binds in a visible fallback group with humanized labels, render readable modifier and key chips, and present repeated digit key sequences as ranges.
- Label the default quick-app binds with their application names (`Ghostty`, `Thunar`, `Firefox`, `Aonsoku`, `Btop`, `Lazydocker`, `Signal`, `Bitwarden`) and describe the remaining default mouse, media, and power binds so the overlay shows names instead of fallback dispatcher labels.
- Instantiate the overlay in `quickshell/shell.qml`, expose `qs ipc call shortcuts toggle`, bind `SUPER + slash` in `modules/home-manager/quickshell.nix`, and move the default password-manager quick-app bind to `SUPER + SHIFT + slash` so `SUPER + slash` opens the overlay.
- Keep the overlay read-only: it does not dispatch actions, change binds, write theme state, or alter the `(pair, mode)` bundle contract. AGS remains untouched.

## Capabilities

### New Capabilities
- `quickshell-keybind-overlay`: a Quickshell overlay that reads and displays all active Hyprland keybinds.

### Modified Capabilities
None.

## Impact

- **Quickshell**: new `quickshell/keybind-overlay/` QML and parser/model files; `quickshell/shell.qml` instantiates the popup.
- **Nix**: `modules/home-manager/quickshell.nix` gains the `SUPER + slash` bind; `config.nix` default quick-app descriptions use application names and the password-manager default moves to `SUPER + SHIFT + slash`; `modules/home-manager/_hyprland/bindings.nix` describes its remaining mouse, media, and power binds.
- **Runtime data**: reads `hyprctl binds -j` on open; no persistent files, no changes to `~/.config/lkasper-hyprland/state`, `current`, or theme bundles.
- **Out of scope and untouched**: `ags/` including the legacy shortcuts overlay; `openspec/changes/light-dark-mode-switch/`; existing `quickshell-poc-testing` behavior.
- **Beans**: no feature epic bean was requested for this feature (OpenSpec-only request). Related existing bean: `lkasper-hyprland-36ce` (previous AGS keybind cheatsheet work).

## Non-goals

- Removing or changing AGS or its shortcuts overlay.
- Redesigning the bar or the launcher/monitor manager beyond reusing their visual style.
- Editing, remapping, or dispatching keybinds from the overlay.
- Adding search/filtering controls or custom user-defined keybind groups.
- Changing theme state, `(pair, mode)` bundles, `ui-theme.json`, or theme commands.
- Updating or completing `openspec/changes/light-dark-mode-switch/`.

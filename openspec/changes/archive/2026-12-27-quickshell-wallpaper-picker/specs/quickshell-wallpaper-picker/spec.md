# quickshell-wallpaper-picker Specification (delta)

## Purpose

Organize wallpapers into light and dark directories and provide a Quickshell overlay that selects wallpapers through the existing theme switch while preserving theme state and bundle contracts.

## ADDED Requirements

### Requirement: Wallpapers are organized into light and dark directories

Source wallpapers SHALL live under `wallpapers/light/` and `wallpapers/dark/`; `wallpapers/pairs.nix` SHALL pair a light member from the light directory with a dark member from the dark directory. Evaluation SHALL reject unpaired, duplicate, missing, or wrong-role images. Runtime deployment SHALL expose both mode directories, keep the `pairs.json` shape, and retain legacy flat copies for the out-of-scope AGS picker.

#### Scenario: Valid directory layout passes evaluation

- **WHEN** every image in `wallpapers/light/` is claimed by exactly one pair's light role and every image in `wallpapers/dark/` is claimed by exactly one pair's dark role
- **THEN** theme bundle generation succeeds for every pair and mode
- **AND** runtime deployment provides `wallpapers/light/<file>`, `wallpapers/dark/<file>`, legacy flat `wallpapers/<file>`, and `pairs.json` with the existing map shape

#### Scenario: Unpaired or wrong-role image fails evaluation

- **WHEN** an image is not claimed by a pair or a pair references an image in the wrong mode directory
- **THEN** evaluation fails and names the offending image or pair role

### Requirement: Wallpaper picker overlay styling and interaction

The Quickshell wallpaper picker SHALL be a full-screen overlay with a centered card styled like the app launcher and monitor manager, with exclusive keyboard focus and closing on Escape or backdrop click. It SHALL consume semantic `Theme` tokens directly, without compatibility aliases, palette indexes, hardcoded colours, or polling timers.

#### Scenario: Picker opens and closes

- **WHEN** the user opens the picker
- **THEN** it appears as a centered card over the full-screen overlay
- **AND** pressing Escape or clicking the backdrop closes it

#### Scenario: Picker follows the live semantic theme

- **WHEN** the active theme changes while the shell is running
- **THEN** the picker uses the active semantic `Theme` tokens
- **AND** no compatibility alias, palette index, or hardcoded colour is used in its files

### Requirement: Picker lists wallpapers for the active mode

The picker SHALL read the active mode from `~/.config/lkasper-hyprland/state`, list one tile per pair using the image from that mode's runtime directory, and mark the active pair from state. It SHALL refresh on open without polling and SHALL show an empty state without crashing when the manifest or directory is missing or malformed.

#### Scenario: Picker follows the active mode directory

- **WHEN** the active state is dark and the picker opens
- **THEN** each tile previews the pair's dark image from `wallpapers/dark/`
- **AND** when the active state is light each tile previews the pair's light image from `wallpapers/light/`

#### Scenario: Current pair is marked

- **WHEN** the active state names pair `beach`
- **THEN** the picker visibly marks the `beach` tile as current

#### Scenario: Malformed or empty manifest is safe

- **WHEN** `pairs.json` is missing, malformed, or resolves no images for the active mode
- **THEN** the picker opens with an empty state and does not crash the shell

### Requirement: Selection switches wallpaper through theme-switch

Selecting a tile by click or Enter SHALL run `theme-switch <pair>`, close the picker on success, and keep it open with an error on failure. The picker SHALL NOT write `state`, relink `current`, or call hyprpaper directly; the theme switch SHALL preserve the active mode and update wallpaper and palette through the existing theme commands.

#### Scenario: Select a wallpaper

- **WHEN** the user selects pair `ghibli` in either mode
- **THEN** the picker runs `theme-switch ghibli` and closes
- **AND** the pair changes while the mode is preserved
- **AND** `state`, `current`, and the wallpaper are updated by `theme-switch`

#### Scenario: Selection failure keeps the picker open

- **WHEN** `theme-switch <pair>` exits with a non-zero status
- **THEN** the picker remains open and shows an error
- **AND** `state`, `current`, and bundle outputs are unchanged

#### Scenario: Picker does not write theme state directly

- **WHEN** the picker is opened or closed without a selection
- **THEN** `~/.config/lkasper-hyprland/state` and `current` are unchanged

### Requirement: Picker IPC and keybind integration

The popup SHALL be instantiated in `quickshell/shell.qml`, expose `qs ipc call wallpapers toggle`, and be bound to `SUPER + W` in `modules/home-manager/quickshell.nix`. Toggling SHALL open or close the popup without restarting the shell, and `ags/` files SHALL remain untouched.

#### Scenario: Toggle through IPC

- **WHEN** `qs ipc call wallpapers toggle` runs while the shell is running
- **THEN** the picker opens if closed or closes if open
- **AND** the shell process does not restart

#### Scenario: Keybind toggles the picker

- **WHEN** the user presses `SUPER + W`
- **THEN** the same picker toggle action runs

#### Scenario: AGS remains untouched

- **WHEN** the change is reviewed
- **THEN** no file under `ags/` is modified
- **AND** the legacy flat wallpaper paths and `pairs.json` shape remain compatible

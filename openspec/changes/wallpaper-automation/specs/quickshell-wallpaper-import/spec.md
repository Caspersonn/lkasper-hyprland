# quickshell-wallpaper-import Specification (delta)

## Purpose

Extend the Quickshell wallpaper overlay opened with `SUPER + W` with an automatic wallpaper import flow so users can add wallpapers from the picker while preserving the existing overlay interaction, theme switching, and semantic theming contracts.

## ADDED Requirements

### Requirement: Overlay provides an Add wallpaper action

`quickshell/wallpaper-picker/` SHALL include an Add wallpaper action that opens an image file chooser for `.png`, `.jpg`, and `.jpeg` files, targets the active mode directory, shows import errors inline, and keeps the overlay styling, keyboard focus, dismiss behavior, and semantic `Theme` tokens.

#### Scenario: Add action opens an image chooser

- **WHEN** the user activates Add wallpaper in the overlay
- **THEN** a file chooser opens for supported image files
- **AND** the active mode directory is shown as the import target

#### Scenario: Unsupported or unreadable file is rejected

- **WHEN** the selected file is missing, unreadable, or has an unsupported extension
- **THEN** the import does not start
- **AND** an error is shown inline in the overlay

#### Scenario: Overlay styling and resources follow contracts

- **WHEN** the import UI is rendered
- **THEN** it uses semantic `Theme` tokens directly with no compatibility alias, palette index, or hardcoded colour
- **AND** no new polling timer is introduced

### Requirement: Import flow updates the picker library

Confirming an import SHALL invoke the configured Nix-managed sync helper, display an in-progress state that prevents duplicate submissions, and on success refresh the active-mode wallpaper grid so the new tile is selectable. Import failure SHALL keep the overlay open with an error, preserve existing entries, and allow retry.

#### Scenario: Successful import refreshes the grid

- **WHEN** a supported image import succeeds
- **THEN** the in-progress state ends
- **AND** the active-mode grid refreshes and shows the new wallpaper tile
- **AND** the new tile can be selected

#### Scenario: Import failure keeps picker usable

- **WHEN** the sync helper rejects or fails an import
- **THEN** the overlay remains open with the error visible
- **AND** existing wallpaper entries remain usable and retry is possible

#### Scenario: Duplicate submission is blocked

- **WHEN** an import is in progress and the user activates Add again
- **THEN** no second import process starts until the first completes

### Requirement: Selection uses existing theme commands

Selecting an imported wallpaper SHALL invoke the existing theme selection command (`theme-switch <wallpaper-id>`) through `Process`. The picker SHALL NOT write `state`, relink `current`, call matugen directly, invoke Git directly, or modify `ags/`.

#### Scenario: Selecting an imported wallpaper switches through theme commands

- **WHEN** the user selects an imported wallpaper tile
- **THEN** the picker runs `theme-switch <wallpaper-id>` and closes on success
- **AND** failure keeps the picker open with an error

#### Scenario: Picker opening and closing does not modify theme state

- **WHEN** the overlay is opened or closed without selecting a wallpaper
- **THEN** `state`, `current`, and runtime theme bundle outputs remain unchanged

### Requirement: Overlay IPC and keybind integration remain intact

The overlay SHALL remain instantiated in `quickshell/shell.qml`, expose `qs ipc call wallpapers toggle`, and be bound to `SUPER + W` in `modules/home-manager/quickshell.nix`. Toggling SHALL open or close the overlay without restarting the shell, and AGS files SHALL remain untouched.

#### Scenario: Toggle through IPC

- **WHEN** `qs ipc call wallpapers toggle` runs while the shell is running
- **THEN** the overlay opens if closed or closes if open
- **AND** the shell process does not restart

#### Scenario: Keybind toggles the overlay

- **WHEN** the user presses `SUPER + W`
- **THEN** the same overlay toggle action runs

#### Scenario: AGS remains untouched

- **WHEN** the change is reviewed
- **THEN** no file under `ags/` is modified

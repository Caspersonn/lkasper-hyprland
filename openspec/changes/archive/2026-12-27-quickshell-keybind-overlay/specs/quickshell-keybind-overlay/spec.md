# quickshell-keybind-overlay Specification (delta)

## Purpose

Provide a Quickshell overlay that shows every active Hyprland keybind in the launcher and monitor-editor visual style without changing compositor or theme state.

## ADDED Requirements

### Requirement: Keybind overlay presentation

The Quickshell keybind overlay SHALL be a full-screen overlay with a centered, scrollable card styled like the app launcher and monitor manager. It SHALL use exclusive keyboard focus, close on Escape or backdrop click, and consume semantic `Theme` tokens directly without compatibility aliases, palette indexes, hardcoded colours, or polling timers.

#### Scenario: Overlay opens and closes

- **WHEN** the user opens the keybind overlay
- **THEN** it appears as a centered card over the full-screen overlay
- **AND** pressing Escape or clicking the backdrop closes it

#### Scenario: Overlay follows the live semantic theme

- **WHEN** the active theme changes while the overlay is open or between opens
- **THEN** its surfaces, text, borders, and accents use the active semantic `Theme` tokens
- **AND** its QML files contain no compatibility alias, palette index, or hardcoded colour

### Requirement: Overlay shows every active Hyprland bind

The overlay SHALL run `hyprctl binds -j` when opened and display every returned bind, including binds without descriptions and mouse or media keys. It SHALL NOT poll on a timer and SHALL show an empty or error state without crashing when the command fails or returns invalid data.

#### Scenario: All binds are listed

- **WHEN** `hyprctl binds -j` returns binds
- **THEN** the overlay represents every returned bind
- **AND** the number of represented binds matches the command result count

#### Scenario: Undescribed binds remain visible

- **WHEN** a bind has no description or `has_description` is false
- **THEN** it appears in the overlay in a fallback group with a readable label derived from its dispatcher and argument

#### Scenario: Command failure opens safely

- **WHEN** `hyprctl binds -j` fails or returns invalid JSON
- **THEN** the overlay still opens and shows an empty or error state
- **AND** the shell does not crash or emit QML errors

#### Scenario: Reopening refreshes the data

- **WHEN** the overlay is closed and reopened after keybinds changed
- **THEN** the reopened overlay reads the current `hyprctl binds -j` output

### Requirement: Bind grouping and readable labels

The overlay SHALL group described binds by the `[Group]` prefix of descriptions matching `[Group] Label`, default undescribed or malformed descriptions to a visible fallback group, and render modifiers, keys, mouse buttons, and labels in readable form. Consecutive digit binds with identical modifiers and label SHALL be shown as an endpoint range.

#### Scenario: Grouped bind is displayed

- **WHEN** a bind has description `[Windows] Close window`
- **THEN** it appears under the `Windows` group with the label `Close window`

#### Scenario: Quick-app binds show application names

- **WHEN** a quick-app bind has description `[Apps] Ghostty` or `[Apps] Bitwarden`
- **THEN** it appears under the `Apps` group with the label `Ghostty` or `Bitwarden`

#### Scenario: Modifiers and keys are readable

- **WHEN** a bind uses modifier bits `Super=64`, `Ctrl=4`, `Alt=8`, and `Shift=1`
- **THEN** the overlay renders readable modifier chips and normalized key labels such as `/`, `⏎`, `Esc`, arrows, `Space`, and mouse button names

#### Scenario: Consecutive digits are collapsed

- **WHEN** consecutive digit binds share the same modifiers and label
- **THEN** the overlay shows a single endpoint range representing all of those digits

### Requirement: Overlay is read-only and does not alter theme or compositor state

Opening, scrolling, or closing the overlay SHALL NOT dispatch any Hyprland action, modify keybind configuration, write `~/.config/lkasper-hyprland/state`, relink `current`, or alter any `(pair, mode)` bundle output.

#### Scenario: Overlay leaves state untouched

- **WHEN** the overlay is opened and closed without selecting an action
- **THEN** no Hyprland bind is dispatched
- **AND** the theme state file and active `current` symlink are unchanged
- **AND** no theme bundle output is changed

### Requirement: Overlay toggle integration

The overlay SHALL be instantiated in `quickshell/shell.qml`, expose `qs ipc call shortcuts toggle`, and be bound to `SUPER + slash` in `modules/home-manager/quickshell.nix`. Toggling SHALL open or close the overlay without restarting the shell, and `ags/` files SHALL remain untouched.

#### Scenario: Toggle through IPC

- **WHEN** `qs ipc call shortcuts toggle` runs while the shell is running
- **THEN** the overlay opens if closed or closes if open
- **AND** the shell process does not restart

#### Scenario: Keybind toggles the overlay

- **WHEN** the user presses `SUPER + slash`
- **THEN** the same overlay toggle action runs
- **AND** no default quick-app bind also handles `SUPER + slash`

#### Scenario: AGS remains untouched

- **WHEN** the change is reviewed
- **THEN** no file under `ags/` is modified

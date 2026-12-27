# quickshell-monitor-workspaces Specification (delta)

## Purpose

Allow users to assign Hyprland workspaces to monitors from the Quickshell monitor manager and remember those assignments across reloads, restarts, and monitor hotplug.

## ADDED Requirements

### Requirement: Workspace assignments are persisted per monitor

The monitor manager SHALL store workspace assignments in `~/.config/lkasper-hyprland/workspaces.json` as a workspace-to-monitor map and SHALL write the file atomically when assignments are applied. Each workspace SHALL map to at most one monitor. Mappings for disconnected or disabled monitors SHALL remain stored and inactive until the monitor returns.

#### Scenario: Assign a workspace to a monitor

- **WHEN** the user assigns workspace 3 to `DP-1` and applies
- **THEN** `workspaces.json` records workspace 3 as assigned to `DP-1`
- **AND** Hyprland applies a workspace rule sending workspace 3 to `DP-1`

#### Scenario: Move a workspace between monitors

- **WHEN** workspace 3 is assigned to `eDP-1` and the user assigns it to `DP-1`
- **THEN** workspace 3 is removed from `eDP-1` and recorded as assigned to `DP-1`
- **AND** Hyprland applies the updated rule

#### Scenario: Retain assignments for an absent monitor

- **WHEN** `DP-1` has saved workspace assignments and is then disconnected
- **THEN** its mappings remain in `workspaces.json`
- **AND** when `DP-1` reconnects its assignments are applied again

#### Scenario: Remember assignments across restart

- **WHEN** Quickshell or Hyprland restarts with `workspaces.json` present
- **THEN** the saved assignments are loaded and applied without being replaced by the automatic heuristic

#### Scenario: Derive defaults when no state exists

- **WHEN** `workspaces.json` does not exist on startup
- **THEN** the monitor manager and Hyprland use the existing rank heuristic as the effective default assignments
- **AND** the state file is not created until the user applies workspace changes

#### Scenario: Failed workspace apply leaves state unchanged

- **WHEN** a persisted workspace apply fails in Hyprland
- **THEN** the monitor manager shows an error and remains open
- **AND** `workspaces.json` keeps its previous contents
- **AND** the failed apply does not leave backup or temporary files behind

### Requirement: Workspace assignments drive Hyprland rules

The system SHALL apply workspace rules from the remembered assignments on Hyprland start, config reload, monitor add, and monitor remove, as well as immediately when assignments are applied. Rules SHALL be emitted only for connected monitors that are enabled; a workspace assigned to a disabled monitor SHALL take effect when that monitor is enabled.

#### Scenario: Apply assignments on Hyprland reload

- **WHEN** `hyprctl reload` runs after assignments are saved
- **THEN** the workspace rules match the remembered assignments

#### Scenario: Apply assignments after monitor hotplug

- **WHEN** a monitor is added or removed
- **THEN** rules are recomputed for the connected enabled monitors without discarding saved mappings

#### Scenario: Keep disabled monitor assignments inactive

- **WHEN** a monitor has saved assignments and is disabled
- **THEN** its workspace rules are not applied while it is disabled
- **AND** the assignments become active again when the monitor is enabled

### Requirement: Monitor manager exposes workspace assignment

The monitor manager SHALL provide a Workspaces section in `MonitorPanel.qml` for the selected monitor with workspace toggles for 1-10. Workspace edits SHALL be staged in the monitor manager edit state, committed by Apply, and discarded by Cancel. The section SHALL consume semantic `Theme` tokens directly and SHALL NOT use palette indexes or compatibility aliases.

#### Scenario: Edit workspaces in the monitor panel

- **WHEN** the user opens the monitor manager and selects a monitor
- **THEN** the Workspaces section shows which of workspaces 1-10 are assigned to that monitor
- **AND** clicking a workspace toggles its assignment for that monitor

#### Scenario: Apply stages workspace edits

- **WHEN** the user changes workspace assignments and clicks Apply
- **THEN** the assignments are persisted and applied with the monitor edits

#### Scenario: Cancel discards workspace edits

- **WHEN** the user changes workspace assignments and cancels the monitor manager
- **THEN** the persisted assignments and live Hyprland rules remain unchanged

#### Scenario: New UI uses semantic theme tokens

- **WHEN** the Workspaces section is rendered
- **THEN** its colours come from semantic `Theme` tokens
- **AND** it contains no hardcoded colour, compatibility alias, or palette index

### Requirement: Workspace state is independent of theme state

Workspace assignments SHALL NOT modify `~/.config/lkasper-hyprland/state`, the `current` symlink, or any `(pair, mode)` bundle output. Theme commands and switches SHALL NOT modify `~/.config/lkasper-hyprland/workspaces.json` or workspace rules.

#### Scenario: Theme switch preserves workspace state

- **WHEN** the user runs `theme-toggle` or `theme-switch` after saving workspace assignments
- **THEN** `workspaces.json` is unchanged
- **AND** the active workspace rules remain tied to the saved monitors

#### Scenario: Workspace edit does not write theme state

- **WHEN** the user applies workspace assignment changes
- **THEN** the theme state file and active `current` symlink are unchanged
- **AND** the theme bundle contract remains unchanged

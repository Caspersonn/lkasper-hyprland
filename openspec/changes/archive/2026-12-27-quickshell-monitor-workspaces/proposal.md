## Why

Workspace-to-monitor assignment is currently a hard-coded inline Lua heuristic in `modules/home-manager/_hyprland/configuration.nix`. Monitors are ranked by output kind, the main monitor receives workspaces 1-6, the secondary receives 7-10, the travel monitor is skipped when another monitor exists, and the workspace rules are reapplied on Hyprland events. The Quickshell monitor manager has no workspace controls, and any custom split is lost when the rules are rebuilt. The user needs to assign workspaces to monitors in the monitor manager and have that assignment remembered across reloads, restarts, and monitor hotplug.

## What Changes

- Persist per-workspace monitor assignments in `~/.config/lkasper-hyprland/workspaces.json`, separate from the theme state file, with atomic writes; a failed Hyprland apply restores the previous file contents.
- Add a Workspaces section to `quickshell/monitor-manager/MonitorPanel.qml` with workspace toggles 1-10 for the selected monitor, staged with the existing edit state and committed by Apply.
- Replace the inline rank heuristic as the authoritative runtime source with the remembered assignments; when no state file exists, derive the same defaults as the current heuristic.
- Apply workspace rules live and on `hyprland.start`, `config.reloaded`, `monitor.added`, and `monitor.removed`. Keep mappings for disconnected or disabled monitors and reapply them when the monitor returns; move a workspace to its assigned monitor when the assignment changes.
- Use semantic `Theme` tokens directly in the new UI. Do not change theme state, `(pair, mode)` bundles, `ui-theme.json`, or the theme commands.

## Capabilities

### New Capabilities
- `quickshell-monitor-workspaces`: remembered per-monitor workspace assignments edited in the Quickshell monitor manager and applied by Hyprland.

### Modified Capabilities
None.

## Impact

- **Nix**: `modules/home-manager/_hyprland/configuration.nix` replaces the inline workspace assignment heuristic with remembered-state loading, default fallback, and a Lua workspace-rule cache; no theme bundle output changes.
- **Quickshell**: `quickshell/monitor-manager/MonitorService.qml`, `quickshell/monitor-manager/MonitorManager.qml`, `quickshell/monitor-manager/MonitorPanel.qml`, `quickshell/monitor-manager/WorkspaceState.js`, and `quickshell/monitor-manager/tests/workspace-state.test.js` add assignment state, staging, persistence, and UI.
- **Runtime state**: new `~/.config/lkasper-hyprland/workspaces.json`; `~/.config/lkasper-hyprland/state` and `current` remain theme-owned and untouched.
- **Beans**: no feature epic bean was requested for this feature (OpenSpec-only request). Related existing bean `lkasper-hyprland-eag6` documents the earlier workspace fix and Hyprland rule caveat; the monitor enable-state bug is tracked in `lkasper-hyprland-48rq` and is out of scope here.

## Non-goals

- Removing or changing AGS; AGS is permanently out of scope.
- Redesigning the bar or the monitor manager beyond adding the Workspaces section.
- Changing theme state, `(pair, mode)` bundle generation, `ui-theme.json`, or theme commands.
- Fixing the monitor enable-state apply bug (bean `lkasper-hyprland-48rq`).
- Workspace counts beyond 1-10, workspace naming, or per-workspace layouts.

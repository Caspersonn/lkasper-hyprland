## Context

`modules/home-manager/_hyprland/configuration.nix` currently owns workspace assignment as inline Lua in `extraConfig`. It ranks connected monitors (`eDP` before `DP` before `HDMI`, other last), chooses a main and secondary monitor while skipping the travel monitor unless it is the only one, assigns workspaces 1-6 to the main monitor and 7-10 to the secondary (only 1-6 on a single display), moves workspaces when applying, and re-registers handlers for `hyprland.start`, `monitor.added`, `monitor.removed`, and `config.reloaded`. Runtime workspace rules are managed through the Hyprland Lua rule API, and the configuration reapplies remembered assignments on each event. Bean `lkasper-hyprland-eag6` records the caveat that Hyprland consults a workspace rule's monitor only when the workspace is created.

The Quickshell monitor manager (`quickshell/monitor-manager/`) already edits resolution, scale, rotation, mirroring, and enabled state through `MonitorService.qml`, stages changes in `MonitorManager.qml`, and persists monitor settings to `~/.config/hypr/monitors.lua` or `monitors.conf`. It has no workspace controls and no assignment state.

Theme state is `<pair> <mode>` in `~/.config/lkasper-hyprland/state`, with `current` pointing at the active `(pair, mode)` bundle; only `theme-apply`, `theme-state`, `theme-toggle`, and `theme-switch` write theme state. Workspace assignments are independent runtime state and must not enter the theme bundle contract.

## Goals / Non-Goals

**Goals:**
- Assign workspaces 1-10 to monitors from the existing monitor editor.
- Remember assignments across Hyprland reloads, restarts, monitor hotplug, and Quickshell restarts.
- Keep the existing automatic split as the default when no custom state exists.
- Keep workspace state independent of theme state and keep new UI on semantic `Theme` tokens.

**Non-Goals:**
- AGS changes or removal; AGS is permanently out of scope.
- Redesigning the bar or the rest of the monitor manager.
- Changing `(pair, mode)` bundle outputs, `ui-theme.json`, `wallpaper.path`, `current`, or `state`.
- Fixing monitor enable-state verification (bean `lkasper-hyprland-48rq`).
- Workspace counts beyond 1-10 or named workspaces.

## Decisions

### D1 — Remembered state is a workspace-to-monitor map in `~/.config/lkasper-hyprland/workspaces.json`
The canonical state is a JSON object mapping a decimal workspace ID string to an output name (for example `{"1": "eDP-1", "7": "DP-1"}`). The file is written atomically by the monitor manager when Apply commits; if the Hyprland workspace apply fails, the previous file is restored so failed applies leave persisted state unchanged. Malformed or out-of-range entries fall back to the default heuristic with the file left untouched until the next successful Apply.

This directory already holds runtime state (`state`, `current`), but workspace state is a separate file and never read or written by the theme commands. Alternatives rejected: storing assignments in `state` (would make theme commands write unrelated state and conflate two sources of truth); storing them in a generated `(pair, mode)` bundle (would make workspace edits require a theme switch and would break the bundle's meaning); storing them only in the Hyprland config file (hard to edit atomically from QML and would mix geometry and workspace ownership).

### D2 — One workspace has exactly one monitor; assignments are keyed by output name
A workspace can be assigned to at most one monitor. Assigning it to a monitor moves it from any previous owner; removing it leaves it unassigned. Mappings to disconnected or disabled monitors stay in the state file and are inactive until that monitor returns, so hotplug does not erase choices.

The key is the Hyprland output name (`eDP-1`, `DP-1`, ...), matching how `MonitorService.qml` and the monitor manager already identify monitors and how `monitors.lua` persists settings. Rejected alternative: keying by EDID description to survive cable changes. Description matching is less visible in the UI, can collide between identical monitors, and differs from the existing monitor persistence model; if a monitor's output name changes, the user can reassign it.

### D3 — Remembered assignments replace the heuristic; the heuristic is only the default
When `workspaces.json` is absent, the existing rank heuristic produces the effective assignments shown in the UI and applied at runtime. It is not written to disk until the user clicks Apply with workspace changes. When the state file exists, it is authoritative: connected monitors without entries receive no remembered workspaces, mappings to absent monitors remain reserved, and no automatic re-ranking overwrites them. This preserves current first-run behaviour while making custom choices stable.

### D4 — Workspace edits use the monitor editor's Apply/Cancel flow and the Hyprland Lua event path
Workspace toggles are staged in `MonitorManager.qml` alongside geometry/enable edits, and Apply persists the workspace map and applies the assignments after the monitor edit succeeds; Cancel discards staging. Live apply updates Hyprland workspace rules and moves affected workspaces with the Lua API already used by `configuration.nix`. On startup, config reload, and monitor add/remove, the same assignment state is loaded and reapplied; rules are emitted only for connected, enabled monitors, while absent or disabled mappings remain reserved. QML does not poll: it refreshes on Apply and on monitor events.

Rejected alternative: dispatching `hyprctl keyword workspace` from QML without updating the Hyprland config/bootstrap. That would lose rules on `hyprctl reload`, which is a common path during theme changes. The implementation keeps Hyprland configuration and UI state behind one remembered file so both startup and runtime events use the same source.

Implementation uses `WorkspaceState.js` for assignment resolution, toggling, deterministic serialization, and active monitor moves. `MonitorService.applyWorkspaces()` writes the file atomically with a temporary file and backup, runs `hyprctl eval '_lkh_apply_workspaces(true)'`, and restores the backup on failure. Hyprland Lua caches the returned `HL.WorkspaceRule` objects per workspace, creates rules with `hl.workspace_rule`, enables or disables them with `set_enabled`, and updates the monitor target on changes. Because Hyprland exposes no rule removal or clearing call, inactive rules are disabled rather than removed; `hyprctl reload` clears runtime rules and the reload handler reapplies them from `workspaces.json`.

### D5 — Workspace state does not touch the theme bundle contract
This change adds no output to any `(pair, mode)` bundle, does not alter `ui-theme.json` or `wallpaper.path`, and does not change `current` or `state` semantics. `theme-apply`, `theme-switch`, and `theme-toggle` remain the only theme state writers; switching theme never rewrites `workspaces.json` and changing workspaces never relinks `current` or writes `state`. New UI components consume semantic tokens such as `Theme.surfaceHover`, `Theme.accent`, `Theme.text`, and `Theme.border` directly; they must not use palette indexes or compatibility aliases.

## Risks / Trade-offs

- Output names can change when a monitor is moved to another port; the assignment remains stored under the old name and the new monitor appears unassigned until edited. This is visible in the UI and documented above.
- The existing monitor enable-state bug (`lkasper-hyprland-48rq`) can cause Apply to fail; until it is fixed, workspace persistence waits for a successful Apply. The two fixes are separate changes.
- Keeping mappings for disconnected monitors means a workspace can have no active rule while its monitor is away; this is intentional so reconnecting restores the remembered layout.
- The Hyprland Lua API has no rule removal or clearing call. Rules are cached per workspace, inactive mappings are disabled with `set_enabled(false)`, target changes update the cached rule instead of creating duplicates, and `hyprctl reload` clears runtime rules before the reload handler reapplies them from `workspaces.json`.

## Migration

No on-disk migration is required. Existing installations have no `workspaces.json`, so they receive the same automatic partition as before until the user saves a custom assignment. Theme bundles and runtime theme files are untouched.

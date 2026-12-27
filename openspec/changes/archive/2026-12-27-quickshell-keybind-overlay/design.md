## Context

`AppLauncher.qml` and `MonitorManager.qml` establish the Quickshell overlay pattern: a full-screen `PanelWindow` on the overlay layer with exclusive keyboard focus, backdrop click and Escape close, and a centered card using semantic `Theme` tokens. `MonitorManager` is opened through an `IpcHandler` target bound in `modules/home-manager/quickshell.nix`. The Quickshell bindings live mostly in `modules/home-manager/quickshell.nix` and `modules/home-manager/_hyprland/bindings.nix`; many binds have `[Group] Label` descriptions, while newer mouse, media, and power-profile binds have no description.

The legacy AGS shortcuts overlay (`ags/windows/shortcuts/index.tsx`) runs `hyprctl binds -j`, filters to binds with `has_description`, groups by `[Group] Label`, maps modifier bits `Super=64`, `Ctrl=4`, `Alt=8`, `Shift=1`, prettifies key names, and collapses consecutive digit binds with the same modifiers and label into a range. AGS is permanently out of scope and must not be touched. Quickshell has no equivalent overlay.

## Goals / Non-Goals

**Goals:**
- Show every active Hyprland bind in a Quickshell overlay styled like the launcher and monitor editor.
- Read live bind data from `hyprctl binds -j` on open so the overlay reflects the actual running setup.
- Handle binds with and without descriptions, mouse/media keys, long lists, and command failures.
- Use semantic `Theme` tokens directly and leave theme state and bundle contracts untouched.

**Non-Goals:**
- AGS changes or removal.
- Editing, executing, or remapping bindings from the overlay.
- Changing bar/layout or theme behavior.
- Adding search, filtering, or user-defined groups unless separately specified later.

## Decisions

### D1 — Read `hyprctl binds -j` on each open instead of generating a static list in Nix
The overlay runs `sh -c "hyprctl binds -j"` when toggled open. This reflects all active binds, including binds added by the Quickshell module, Lua-generated binds, runtime changes, and the out-of-scope AGS binds if present. A static Nix-generated manifest was rejected because it would omit dynamic/runtime binds, duplicate bind definitions, and become stale across reloads. No polling timer or file watcher is used: the overlay refreshes exclusively when opened.

### D2 — Display every bind, including undescribed entries
`hyprctl binds -j` returns `modmask`, `key`, `dispatcher`, `arg`, `description`, and `has_description`. The overlay includes every returned entry rather than filtering on `has_description` as the legacy AGS overlay did. Descriptions matching `[Group] Label` are split into a group heading and label; entries with no description use a visible fallback group and a human-readable label derived from the dispatcher and argument. Because Lua `exec_cmd` binds expose an internal numeric callback id as `arg` rather than the command text, the default quick-app and mouse/media/power binds carry explicit `[Group] Label` descriptions in `config.nix` and `modules/home-manager/_hyprland/bindings.nix`; the quick-app descriptions use the actual application names (`Ghostty`, `Thunar`, `Firefox`, `Aonsoku`, `Btop`, `Lazydocker`, `Signal`, `Bitwarden`) rather than generic categories. The dispatcher fallback remains for external or custom undescribed binds. Modifier chips come from the modmask bits (`Super=64`, `Ctrl=4`, `Alt=8`, `Shift=1`). Key labels normalize special keys (`slash` → `/`, `Return` → `⏎`, `Escape` → `Esc`, `Backspace` → `⌫`, arrows → `←/→/↑/↓`, `minus` → `-`, `equal` → `=`, `comma` → `,`, `period` → `.`, `space` → `Space`, `PRINT` → `Print`, mouse buttons → readable mouse labels), and single-character keys are uppercased. Consecutive digit binds sharing modifiers and label are collapsed into an endpoint range (`1 – 10`) so all represented bindings remain visible without repetition.

### D3 — Same overlay style and semantic theme contract
`quickshell/keybind-overlay/` uses the same full-screen overlay/card structure as `AppLauncher.qml` and `MonitorManager.qml`, with a centered scrollable card, backdrop click/Escape close, and grouped content in a balanced two-column layout. New QML consumes semantic `Theme` tokens directly (`Theme.background`, `Theme.surface`, `Theme.surfaceHover`, `Theme.text`, `Theme.border`, `Theme.overlay`, `Theme.accent`), never compatibility aliases, palette indexes, or literal colours. The overlay follows live theme changes because those tokens are reactive. No `(pair, mode)` bundle outputs are added or changed, `ui-theme.json` is untouched, and the overlay never writes `~/.config/lkasper-hyprland/state` or relinks `current`.

### D4 — IPC target and keybind
The popup is instantiated in `quickshell/shell.qml` and exposes `qs ipc call shortcuts toggle`. `modules/home-manager/quickshell.nix` adds a `SUPER + slash` bind with description `[System] Keyboard shortcuts` that invokes the IPC target. The default quick-app password-manager bind in `config.nix` moves from `SUPER + slash` to `SUPER + SHIFT + slash` with description `[Apps] Bitwarden`, so the active default configuration has one handling of `SUPER + slash` and pressing it opens the shortcuts overlay instead of the password manager. Legacy `ags.nix` is left untouched; any AGS bind overlap is governed by the ongoing shell transition, not by this feature. No bind is added or removed in `ags.nix`.

### D5 — Failure and empty states
If `hyprctl binds -j` fails, returns invalid JSON, or returns no binds, the overlay still opens and closes normally and shows an empty/error state instead of crashing or throwing QML errors. The command is launched through `sh -c` because Quickshell's `Process` has no QML spawn-error signal; a missing `hyprctl` still exits with status 127 and produces the error state instead of leaving the overlay loading indefinitely. Errors are retried on the next open. The overlay is read-only: it never dispatches any bind or modifies Hyprland configuration.

## Risks / Trade-offs

- `hyprctl binds -j` is a runtime command, so opening the popup requires a running Hyprland instance; outside Hyprland it shows the empty/error state.
- Description parsing relies on the `[Group] Label` convention; malformed descriptions fall back to a readable label in the default group rather than disappearing.
- Collapsing consecutive digit binds represents a range instead of individual rows; the range displays both endpoints and all digits in between are represented.
- The overlay is read-only and does not show the current bind for a key pressed elsewhere; that is outside this feature.

## Migration

No persistent data migration is required. The popup reads Hyprland's live bind list at open time. Adding `SUPER + slash` in `modules/home-manager/quickshell.nix` is additive; no existing AGS bind or file is modified.

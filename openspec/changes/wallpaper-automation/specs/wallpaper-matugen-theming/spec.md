# wallpaper-matugen-theming Specification (delta)

## Purpose

Generate complete runtime application themes from the selected wallpaper and mode with matugen and official templates, replacing the manual custom palette-generation pipeline while preserving the semantic theming contracts.

## ADDED Requirements

### Requirement: Matugen is the only theme color generator

The system SHALL generate theme colors at runtime with matugen from the selected wallpaper and mode. Official `InioX/matugen-themes` templates SHALL be consumed through a Nix flake input or Nix-store path rather than copied manually, and no custom color-generation script, committed palette file, or manual palette regeneration command SHALL remain.

#### Scenario: Runtime generation uses official templates through Nix

- **WHEN** a theme is generated for a wallpaper
- **THEN** matugen reads the selected wallpaper and mode
- **AND** template inputs resolve from the pinned matugen-themes flake input in the Nix store

#### Scenario: No custom palette pipeline remains

- **WHEN** the repository and runtime theme commands are inspected
- **THEN** no custom wallust/Python palette-generation script or committed palette registry is required
- **AND** users do not run a manual palette regeneration command

### Requirement: Runtime themes cover all themed applications

The generated runtime bundle SHALL provide theme outputs for Quickshell, Hyprland, Hyprlock, foot, Ghostty, tmux, fish, btop, Clipse, Neovim, Yazi, GTK, Starship, opencode, and `wallpaper.path` from the same matugen palette. Quickshell SHALL preserve the `ui-theme.json` schema and semantic `Theme` tokens, and hardcoded retrobox palettes SHALL NOT override the generated wallpaper colors.

#### Scenario: All themed outputs share one matugen palette

- **WHEN** a wallpaper is applied
- **THEN** every configured themed application output is regenerated from the same matugen palette
- **AND** the affected applications reload without manual theme generation

#### Scenario: Quickshell contract is preserved

- **WHEN** Quickshell reads the generated `ui-theme.json`
- **THEN** it contains `schema: 1`, the active mode, and nine lowercase `#rrggbb` semantic roles
- **AND** Quickshell components continue consuming semantic `Theme` tokens

#### Scenario: Uncovered application uses declarative template only

- **WHEN** a required output has no official matugen template
- **THEN** a minimal declarative matugen template may provide that output
- **AND** no custom color-calculation script is introduced

### Requirement: Runtime bundles replace static Nix bundles

Applying a theme SHALL materialize its bundle under `~/.local/share/lkasper-hyprland/themes/<wallpaper>/<mode>`, write `wallpaper.path`, atomically relink `~/.config/lkasper-hyprland/current`, and update `~/.config/lkasper-hyprland/state` through the theme commands only. Existing bundle filenames and `ui-theme.json` semantics SHALL be preserved, and static Nix-store theme bundles SHALL no longer be required.

#### Scenario: Applying a wallpaper materializes runtime files

- **WHEN** the user applies a wallpaper in a mode
- **THEN** the runtime bundle is generated in the writable themes directory
- **AND** `current` is atomically relinked and `state` records `<wallpaper> <mode>`
- **AND** Set `wallpaper.path` points at the active runtime wallpaper image

#### Scenario: Mode toggle resolves the target image

- **WHEN** `theme-toggle` switches mode after a wallpaper is selected
- **THEN** the same wallpaper ID is used when its image exists in the target mode directory
- **AND** otherwise a deterministic available image in the target mode is used
- **AND** an empty target mode fails without changing `state` or `current`

#### Scenario: Generation failure preserves the active theme

- **WHEN** matugen fails or an expected template output is missing
- **THEN** the previous `current` symlink and `state` remain active
- **AND** the failure is reported without corrupting the existing runtime bundle

### Requirement: Automatic theme generation replaces manual steps

Selecting, switching mode, or adding a wallpaper SHALL trigger matugen automatically through the theme commands; users SHALL NOT need to run manual palette regeneration commands or commit generated palette files. The runtime bundle SHALL be regenerated whenever the active wallpaper or mode changes.

#### Scenario: Selecting a newly added wallpaper generates its theme

- **WHEN** the user selects a newly added wallpaper
- **THEN** matugen runs automatically for that image and active mode
- **AND** the generated runtime bundle is applied without manual theme generation

### Requirement: Existing installations migrate automatically

On first activation or theme apply after the change, an existing `<pair> <mode>` state and static `current` bundle SHALL migrate to the runtime bundle for the corresponding wallpaper image in that mode without user action. Migration failure SHALL preserve the old state/current and report an error rather than deleting the previous theme.

#### Scenario: Existing state migrates to runtime bundle

- **WHEN** an installation has existing state and static bundles from the previous pipeline
- **THEN** activation resolves the active mode image and generates the runtime bundle
- **AND** the active mode and wallpaper selection are preserved without manual palette regeneration

#### Scenario: Migration failure leaves old theme usable

- **WHEN** migration cannot generate a bundle for the old state
- **THEN** the previous `current` symlink and `state` remain unchanged
- **AND** the error is reported while the old theme stays usable

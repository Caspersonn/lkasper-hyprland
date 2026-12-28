# wallpaper-library-sync Specification (delta)

## Purpose

Store wallpapers as independent light/dark images in the `lkasper-hyprland` repository, automatically commit and push popup-added images to Git, and define automatic flake update and rebuild behavior for the external `lkasper-flake` host configuration.

## ADDED Requirements

### Requirement: Wallpaper library uses independent mode directories

The wallpaper library SHALL store each wallpaper as an image file under `wallpapers/light/` or `wallpapers/dark/` according to its mode, with the filename stem as its wallpaper ID. Adding one wallpaper SHALL NOT require an opposite-mode sibling image, a `pairs.nix` entry, or a committed palette.

#### Scenario: Add an image to the active mode directory

- **WHEN** the user adds a light-mode wallpaper
- **THEN** the image is stored in `wallpapers/light/` with a unique filename stem
- **AND** the dark directory does not need a matching image

#### Scenario: Duplicate filename in the same mode is rejected

- **WHEN** the user adds an image whose filename already exists in the target mode directory
- **THEN** the import fails with an error and does not overwrite the existing file

### Requirement: Added wallpapers sync automatically to Git

When a wallpaper is added, the sync helper SHALL copy it into the configured `lkasper-hyprland` repository, commit only that wallpaper path, and push it automatically to the configured remote and branch. Concurrent adds SHALL be serialized, unrelated working-tree changes SHALL remain untouched, and the local runtime copy SHALL remain usable while push fails or retries.

#### Scenario: Successful add commits and pushes only the new wallpaper

- **WHEN** a wallpaper is added to a configured repository
- **THEN** the helper commits the new `wallpapers/<mode>/<file>` path and pushes it to the configured remote and branch
- **AND** unrelated modified or untracked files are not staged or committed

#### Scenario: Push failure keeps local wallpaper and reports status

- **WHEN** the remote is unreachable, authentication fails, or a push conflict occurs
- **THEN** the local runtime wallpaper and repository file remain saved and usable
- **AND** the failure is recorded for the popup and retried on the next add or popup open
- **AND** no force push is performed

#### Scenario: Concurrent imports are serialized

- **WHEN** two wallpaper imports start close together
- **THEN** sync operations are serialized by a lock
- **AND** both files are committed without corrupting the Git repository

### Requirement: Sync configuration and validation are explicit

Home Manager SHALL expose configuration for the repository directory, remote, and branch. The helper SHALL validate the configured directory is a Git repository, validate supported image extensions, and report errors without corrupting the wallpaper library.

#### Scenario: Repository is configured through Home Manager

- **WHEN** the user configures the wallpaper sync repository path, remote, and branch
- **THEN** the popup helper uses those values without hardcoding a personal checkout path

#### Scenario: Missing or invalid repository is reported safely

- **WHEN** the configured path is missing or not a Git repository
- **THEN** the add action fails with a visible error
- **AND** no repository files or unrelated working-tree paths are modified

### Requirement: Automatic flake update and rebuild on lkasper-flake

The external `lkasper-flake` configuration SHALL automatically detect new commits on the configured `lkasper-hyprland` remote, update the `lkasper-hyprland` flake input, and rebuild/switch the active system or home configuration when the input revision changes. Rebuild failures SHALL keep the previous generation active and log the failure; unchanged remote revisions SHALL skip rebuilding.

#### Scenario: New wallpaper push triggers device rebuild

- **WHEN** a new wallpaper commit is pushed to the `lkasper-hyprland` remote
- **THEN** the `lkasper-flake` auto-update service detects the new revision
- **AND** it updates only the `lkasper-hyprland` flake input and rebuilds the active configuration

#### Scenario: Failed rebuild leaves previous generation active

- **WHEN** flake update, evaluation, build, or switch fails on a device
- **THEN** the previously active generation remains in use
- **AND** the failure is logged without retrying in a tight loop

#### Scenario: Unchanged remote skips rebuild

- **WHEN** the remote `lkasper-hyprland` revision matches the locked flake input
- **THEN** `lkasper-flake` does not update the lock file or rebuild

### Requirement: Sync and import do not modify theme state or AGS

Wallpaper import and Git sync SHALL NOT write `~/.config/lkasper-hyprland/state`, relink `current`, modify runtime theme bundle outputs, or touch `ags/`. Theme application remains owned by the theme commands.

#### Scenario: Import leaves active theme unchanged

- **WHEN** a wallpaper is imported without being selected
- **THEN** `state`, `current`, and runtime theme bundle outputs remain unchanged
- **AND** selection is still performed through the theme selection command

#### Scenario: AGS remains untouched

- **WHEN** the change is reviewed
- **THEN** no file under `ags/` is modified

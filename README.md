# lkasper-hyprland

Personal NixOS + Hyprland desktop configuration with a custom AGS v2 (Astal) shell.

## Overview

A NixOS flake providing a complete Hyprland desktop environment with:

- **AGS v2 shell** — custom GTK4 status bar with split-pill design (workspaces, clock, media, system modules)
- **Hyprland** — tiling Wayland compositor with keybindings, window rules, and workspace management
- **Ghostty** — terminal emulator
- **Hyprlock / Hypridle** — screen locker and idle daemon
- **Btop** — system monitor with themed colors
- **Starship** — shell prompt
- **Zsh + Zoxide + Direnv** — shell environment

## Usage

Add this flake to your system configuration with [home-manager](https://github.com/nix-community/home-manager):

```nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    lkasper-hyprland = {
      url = "github:caspersonn/lkasper-hyprland";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, lkasper-hyprland, home-manager, ... }: {
    nixosConfigurations.your-hostname = nixpkgs.lib.nixosSystem {
      modules = [
        lkasper-hyprland.nixosModules.lkh-system
        lkasper-hyprland.nixosModules.lkh-hyprland
        home-manager.nixosModules.home-manager
        {
          "lkasper-hyprland" = {
            full_name = "Your Name";
            email_address = "your.email@example.com";
          };

          home-manager.users.your-username = {
            imports = with lkasper-hyprland.homeManagerModules; [
              lkh-themes
              lkh-ags
              lkh-hyprland
              lkh-ghostty
              lkh-hyprlock
              lkh-hyprpaper
              lkh-hypridle
              lkh-btop
              lkh-zsh
              lkh-starship
              lkh-direnv
              lkh-fonts
              lkh-zoxide
              lkh-yazi
              lkh-hyprshot
            ];
          };
        }
      ];
    };
  };
}
```

`lkh-themes` must be imported — it provides the `lkasper-hyprland.*` options and color scheme used by other modules.

## Configuration Options

Refer to [config.nix](config.nix) for available options (`full_name`, `email_address`,
`primary_font`, `monitors`, `scale`, `quick_app_bindings`, `exclude_packages`, and
`wallpaperSync`).

`wallpaperSync` configures where the popup's add-wallpaper helper pushes new repository images:

```nix
lkasper-hyprland.wallpaperSync = {
  repoDir = "/path/to/lkasper-hyprland";
  remote = "origin";
  branch = "main";
};
```

`repoDir` is required to enable popup imports. `remote` defaults to `origin` and `branch` defaults to `main`.

## Themes

Wallpapers live independently in `wallpapers/light/` and `wallpapers/dark/`. Supported files
are `.png`, `.jpg`, and `.jpeg`; the filename stem is the wallpaper ID. The same ID can exist in
both mode directories, and duplicate stems in one mode fail evaluation. No paired sibling,
palette file, or manual palette generation is required.

Theme colors are generated at runtime with [matugen](https://github.com/InioX/matugen) from the
selected wallpaper and mode. The official [matugen-themes](https://github.com/InioX/matugen-themes)
templates are consumed through the `matugen-themes` flake input and linked from the Nix store;
minimal declarative templates only cover outputs without a compatible upstream template.

### Switching

| Command | Effect |
| --- | --- |
| `theme-toggle` | flip light <-> dark, keeping the wallpaper when the target mode has it, otherwise the first sorted target-mode image (bound to `SUPER SHIFT, W`) |
| `theme-switch <wallpaper-id>` | change wallpaper, keeping the mode (used by the picker, `SUPER, W`) |
| `theme-apply <wallpaper-id> <light\|dark>` | generate the runtime bundle and apply both explicitly |
| `theme-state` | print the active `<wallpaper-id> <mode>` |

`theme-apply` invokes matugen into a staging directory and validates all generated files before
atomically replacing the runtime bundle. A failure leaves the previous state, `current` symlink,
and bundle untouched. Existing `<pair> <mode>` state and static bundles are migrated on the next
activation or `theme-apply`.

### The `current/` contract

`~/.config/lkasper-hyprland/current` is a symlink to the active runtime bundle under
`~/.local/share/lkasper-hyprland/themes/<wallpaper-id>/<mode>/` and is a **public interface** for
other repositories. `~/.config/lkasper-hyprland/state` holds the active
`<wallpaper-id> <mode>`.

| File | Contents |
| --- | --- |
| `ui-theme.json` | Quickshell semantic palette: schema 1, mode, and nine lowercase `#rrggbb` roles |
| `colors.json` | shell palette + `mode`, `accent`, `hairline`, `shade` |
| `colors-ansi.json` | ANSI base16 palette + `mode` |
| `nvim.lua` | `mode`, `background`, `colorscheme`, wallpaper background, and palette table |
| `foot.ini`, `ghostty`, `tmux.conf`, `fish.fish` | terminal, multiplexer, and fish colors from matugen |
| `btop.theme`, `clipse-theme.json` | btop and Clipse colors from matugen |
| `starship.toml`, `opencode.json` | Starship and opencode colors from matugen |
| `yazi-theme.toml` | Yazi colors from matugen |
| `hypr.lua`, `hyprlock.conf`, `gtk.css` | compositor, lock screen, and GTK colors |
| `wallpaper.path` | absolute path to the active runtime image |

All themed applications now use the matugen palette; the tmux popup background remains
transparent (`bg=default`) so Ghostty's background opacity shows through. A consumer that finds
the path missing should fall back to its own default colourscheme.

### Wallpaper library and sync

Repo images are copied into the runtime library at
`~/.local/share/lkasper-hyprland/wallpapers/<mode>/` during activation. Adding an image through
the Quickshell wallpaper popup (`SUPER + W`, Add button) opens a file chooser and calls the
Nix-managed `wallpaper-add` helper. The helper validates the `.png`/`.jpg`/`.jpeg` file, rejects
duplicate stems in the mode, copies it to the runtime library and repo `wallpapers/<mode>/`,
commits only that new path, and pushes to the configured remote/branch without force. If the
push fails, the local runtime copy remains usable and the sync is retried on the next add or
popup open.

Devices configured with `lkasper-flake` can automatically follow new wallpaper commits. See
[docs/lkasper-flake-sync.md](docs/lkasper-flake-sync.md) for the external service/timer contract
and update script.

## License

This project is released under the MIT License.

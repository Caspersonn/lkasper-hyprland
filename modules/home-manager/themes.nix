{ inputs, ... }:
{
  flake.homeManagerModules.lkh-themes =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      lkh = import ../../lib/themes.nix { inherit lib; };

      inherit (lkh)
        dataRoot
        themeRoot
        stateDir
        wallpaperRoot
        modes
        modeImages
        defaultMode
        defaultWallpaperId
        ;
      inherit (lkh.validation) invalidImages duplicateImages;

      cfg = config."lkasper-hyprland";
      templateRoot = ./matugen-templates;
      matugenThemes = inputs.matugen-themes;

      templateBlock = name: input: output: ''
        [templates.${name}]
        input_path = "${input}"
        output_path = "${output}"
      '';

      matugenConfig = ''
        [config]
        version_check = false
        prefer = "saturation"
      ''
      + lib.concatStringsSep "\n" [
        (templateBlock "ui_theme" "${templateRoot}/ui-theme.json" "/ui-theme.json")
        (templateBlock "wallpaper_path" "${templateRoot}/wallpaper.path" "/wallpaper.path")
        (templateBlock "colors" "${templateRoot}/colors.json" "/colors.json")
        (templateBlock "colors_ansi" "${templateRoot}/colors-ansi.json" "/colors-ansi.json")
        (templateBlock "nvim" "${templateRoot}/nvim.lua" "/nvim.lua")
        (templateBlock "foot" "${templateRoot}/foot.ini" "/foot.ini")
        (templateBlock "fish" "${templateRoot}/fish.fish" "/fish.fish")
        (templateBlock "tmux" "${templateRoot}/tmux.conf" "/tmux.conf")
        (templateBlock "starship" "${templateRoot}/starship.toml" "/starship.toml")
        (templateBlock "hyprlock" "${templateRoot}/hyprlock.conf" "/hyprlock.conf")
        (templateBlock "ghostty" "${matugenThemes}/templates/ghostty" "/ghostty")
        (templateBlock "btop" "${matugenThemes}/templates/btop.theme" "/btop.theme")
        (templateBlock "clipse" "${matugenThemes}/templates/clipse_theme.json" "/clipse-theme.json")
        (templateBlock "gtk" "${matugenThemes}/templates/gtk-colors.css" "/gtk.css")
        (templateBlock "opencode" "${matugenThemes}/templates/opencode-colors.json" "/opencode.json")
        (templateBlock "yazi" "${matugenThemes}/templates/yazi-theme.toml" "/yazi-theme.toml")
        (templateBlock "hyprland" "${matugenThemes}/templates/hyprland-colors.lua" "/hypr.lua")
      ];

      wallpapersStore = "${wallpaperRoot}";

      seedWallpapers = lib.concatStringsSep "\n" (
        lib.concatMap (
          mode:
          map (image: ''
            run install -D -m 0644 ${lib.escapeShellArg "${wallpapersStore}/${mode}/${image}"} "$HOME/${dataRoot}/wallpapers/${mode}/${image}"
          '') modeImages.${mode}
        ) modes
      );

      pruneWallpapers = lib.concatMapStringsSep "\n" (
        mode:
        let
          keepChecks = lib.concatMapStringsSep "\n" (image: ''
            if [ "$runtime_name" = ${lib.escapeShellArg image} ]; then
              keep=1
            fi
          '') modeImages.${mode};
        in
        ''
          for runtime_path in "$HOME/${dataRoot}/wallpapers/${mode}"/*; do
            [ -e "$runtime_path" ] || continue
            runtime_name="''${runtime_path##*/}"
            keep=0
            ${keepChecks}
            if [ "$keep" = 0 ]; then
              rm -f -- "$runtime_path"
            fi
          done
        ''
      ) modes;

      themeCommands = import ../../lib/theme-commands.nix {
        inherit pkgs lib lkh;
        wallpaperSync = cfg.wallpaperSync;
      };

      inherit (themeCommands)
        migrateCurrent
        theme-apply
        theme-state
        theme-toggle
        theme-switch
        wallpaper-add
        wallpaper-remove
        ;
    in
    {
      options."lkasper-hyprland" = (import ../../config.nix lib).lkasperHyprlandOptions;

      config = {
        assertions = [
          {
            assertion = invalidImages == [ ];
            message = "lkh-themes: unsupported wallpaper images (use .png, .jpg, or .jpeg): ${toString invalidImages}";
          }
          {
            assertion = duplicateImages == [ ];
            message = "lkh-themes: duplicate wallpaper IDs in the same mode: ${toString duplicateImages}";
          }
        ];

        gtk = {
          enable = true;
          iconTheme = {
            name = "Gruvbox-Plus-Dark";
            package = pkgs.gruvbox-plus-icons;
          };
        };

        home.packages = [
          pkgs.libadwaita
          pkgs.matugen
          theme-apply
          theme-state
          theme-toggle
          theme-switch
          wallpaper-add
          wallpaper-remove
        ];

        xdg.configFile."matugen/config.toml".text = matugenConfig;

        home.activation.lkhThemeCurrent = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          run mkdir -p "${stateDir}"
          run mkdir -p "$HOME/.config/btop/themes"
          run mkdir -p "$HOME/.config/ghostty/themes"
          run mkdir -p "$HOME/.config/gtk-3.0"
          run mkdir -p "$HOME/.config/gtk-4.0"
          run mkdir -p "$HOME/.config/opencode/themes"
          run mkdir -p "$HOME/.config/clipse"
          run mkdir -p "$HOME/.config/yazi"
          run mkdir -p "$HOME/${dataRoot}/wallpapers/light"
          run mkdir -p "$HOME/${dataRoot}/wallpapers/dark"
          ${seedWallpapers}
          if [ ! -f "$HOME/${dataRoot}/wallpaper-sync.status" ]; then
            ${pruneWallpapers}
          fi
          run rm -f "$HOME/.config/hypr/theme.conf"

          if command -v systemctl >/dev/null 2>&1; then
            run systemctl --user unset-environment GTK_THEME ADW_DISABLE_PORTAL || true
          fi

          ${migrateCurrent}

          state_file="${stateDir}/state"
          target_id="${defaultWallpaperId}"
          target_mode="${defaultMode}"
          if [ -f "$state_file" ]; then
            saved_line=""
            IFS= read -r saved_line < "$state_file" || true
            saved_mode="''${saved_line##* }"
            saved_id="''${saved_line% *}"
            if [ -n "''${saved_id:-}" ] && [ "$saved_id" != "$saved_line" ]; then
              target_id="$saved_id"
            fi
            if [ "$saved_mode" = "light" ] || [ "$saved_mode" = "dark" ]; then
              target_mode="$saved_mode"
            fi
          fi
          if [ -n "$target_id" ]; then
            if ! LKH_THEME_SKIP_RELOAD=1 ${lib.getExe theme-apply} "$target_id" "$target_mode"; then
              echo "lkh-themes: failed to generate runtime theme bundle for '$target_id' ($target_mode)" >&2
            fi
          fi

          run ln -sfn "${stateDir}/current/btop.theme" "$HOME/.config/btop/themes/lkh-runtime.theme"
          run ln -sfn "${stateDir}/current/ghostty" "$HOME/.config/ghostty/themes/lkh-runtime"
          run ln -sfn "${stateDir}/current/starship.toml" "$HOME/.config/starship.toml"
          run ln -sfn "${stateDir}/current/gtk.css" "$HOME/.config/gtk-3.0/gtk.css"
          run ln -sfn "${stateDir}/current/gtk.css" "$HOME/.config/gtk-4.0/gtk.css"
          run ln -sfn "${stateDir}/current/opencode.json" "$HOME/.config/opencode/themes/opencode.json"
          run ln -sfn "${stateDir}/current/clipse-theme.json" "$HOME/.config/clipse/custom_theme.json"
          run ln -sfn "${stateDir}/current/yazi-theme.toml" "$HOME/.config/yazi/theme.toml"
        '';
      };
    };
}

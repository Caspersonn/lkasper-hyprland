{ ... }:
{
  flake.homeManagerModules.lkh-hyprpaper =
    { config, lib, ... }:
    let
      lkh = import ../../lib/themes.nix { inherit lib; };

      inherit (lkh)
        modes
        modeImages
        defaultMode
        defaultWallpaperFile
        ;

      runtimeWallpaperRoot = "${config.home.homeDirectory}/${lkh.dataRoot}/wallpapers";

      wallpapers = lib.concatMap (
        mode: map (image: "${runtimeWallpaperRoot}/${mode}/${image}") modeImages.${mode}
      ) modes;

      defaultWallpaper =
        if defaultWallpaperFile == null then
          ""
        else
          "${runtimeWallpaperRoot}/${defaultMode}/${defaultWallpaperFile}";
    in
    {
      services.hyprpaper = {
        enable = true;
        settings = {
          preload = wallpapers;
          wallpaper = [
            {
              monitor = "";
              path = defaultWallpaper;
              fit_mode = "cover";
            }
          ];
        };
      };
    };
}

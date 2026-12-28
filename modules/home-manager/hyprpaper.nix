{ ... }:
{
  flake.homeManagerModules.lkh-hyprpaper =
    { lib, ... }:
    let
      lkh = import ../../lib/themes.nix { inherit lib; };

      inherit (lkh)
        modes
        modeImages
        wallpaperPath
        defaultWallpaperPath
        ;

      wallpapers = lib.concatMap (
        mode: map (image: toString (wallpaperPath mode image)) modeImages.${mode}
      ) modes;
    in
    {
      services.hyprpaper = {
        enable = true;
        settings = {
          preload = wallpapers;
          wallpaper = [
            {
              monitor = "";
              path = if defaultWallpaperPath == null then "" else toString defaultWallpaperPath;
              fit_mode = "cover";
            }
          ];
        };
      };
    };
}

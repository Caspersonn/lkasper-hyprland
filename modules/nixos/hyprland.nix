{ inputs, ... }:
{
  flake.nixosModules.lkh-hyprland =
    { pkgs, ... }:
    {

      nix.settings = {
        substituters = [ "https://hyprland.cachix.org" ];
        trusted-substituters = [ "https://hyprland.cachix.org" ];
        trusted-public-keys = [ "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc=" ];
      };

      programs.hyprland =
        #let
        #  hyprpkgs = inputs.hyprland.packages."${pkgs.system}";
        #in
        {
          enable = true;
          package = pkgs.hyprland;
          portalPackage = pkgs.xdg-desktop-portal-hyprland;
        };

      boot.kernelModules = [ "i2c-dev" ];

      services.udev.packages = [ pkgs.ddcutil ];

      programs.dconf.enable = true;

      security.pam.services.hyprlock = { };

      services.fprintd.enable = true;

      xdg.portal = {
        enable = true;
        extraPortals = [
          pkgs.xdg-desktop-portal-gtk
        ];
        config = {
          common = {
            default = [ "gtk" ];
          };
          hyprland = {
            default = [
              "hyprland"
              "gtk"
            ];
          };
        };
      };
    };
}

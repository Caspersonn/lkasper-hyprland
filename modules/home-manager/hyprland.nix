{ inputs, ... }:
{
  flake.homeManagerModules.lkh-hyprland =
    { config, pkgs, ... }:
    {
      imports = [
        ./_hyprland/configuration.nix
        inputs.self.homeManagerModules.lkh-brightness
      ];
      wayland.windowManager.hyprland = {
        enable = true;
        configType = "lua";
        package = pkgs.hyprland;
      };
      services.hyprpolkitagent.enable = true;

      xdg.portal = {
        enable = true;
        extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
      };
    };
}

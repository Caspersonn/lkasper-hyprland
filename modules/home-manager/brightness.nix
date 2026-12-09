{ ... }:
{
  flake.homeManagerModules.lkh-brightness =
    { pkgs, ... }:
    let
      brightness = pkgs.writeShellApplication {
        name = "brightness";
        runtimeInputs = with pkgs; [
          hyprland
          jq
          brightnessctl
          ddcutil
          systemd
          util-linux
          coreutils
          gawk
        ];
        text = builtins.readFile ./_brightness/brightness.sh;
      };

      brightness-hotplug = pkgs.writeShellApplication {
        name = "brightness-hotplug";
        runtimeInputs = with pkgs; [
          socat
          coreutils
        ];
        text = builtins.readFile ./_brightness/brightness-hotplug.sh;
      };
    in
    {
      home.packages = [
        brightness
        pkgs.ddcutil
      ];

      systemd.user.tmpfiles.rules = [
        "d %t/brightness 0700 - - -"
        "f %t/brightness/last 0600 - - -"
      ];

      systemd.user.services.wl-gammarelay-rs = {
        Unit = {
          Description = "Per-output software brightness over D-Bus";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Service = {
          Type = "dbus";
          BusName = "rs.wl-gammarelay";
          ExecStart = "${pkgs.wl-gammarelay-rs}/bin/wl-gammarelay-rs run";
          Restart = "on-failure";
          RestartSec = 2;
        };
        Install.WantedBy = [ "hyprland-session.target" ];
      };

      systemd.user.services.brightness-hotplug = {
        Unit = {
          Description = "Invalidate the DDC brightness map on monitor hotplug";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = "${brightness-hotplug}/bin/brightness-hotplug";
          Restart = "always";
          RestartSec = 2;
        };
        Install.WantedBy = [ "hyprland-session.target" ];
      };
    };
}

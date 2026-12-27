{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config."lkasper-hyprland";
in
{
  imports = [
    ./autostart.nix
    ./bindings.nix
    ./envs.nix
    ./input.nix
    ./looknfeel.nix
    ./windows.nix
  ];
  wayland.windowManager.hyprland.settings = {
    terminal = lib.mkDefault { _var = "ghostty"; };
    fileManager = lib.mkDefault { _var = "thunar"; };
    browser = lib.mkDefault { _var = "firefox"; };
    music = lib.mkDefault { _var = "Aonsoku"; };
    passwordManager = lib.mkDefault { _var = "bitwarden"; };
    messenger = lib.mkDefault { _var = "signal-desktop"; };

    monitor =
      if cfg.monitors != [ ] then
        cfg.monitors
      else
        [
          {
            output = "";
            mode = "preferred";
            position = "auto";
            scale = "auto";
          }
        ];

    config.misc.disable_watchdog_warning = true;
  };

  wayland.windowManager.hyprland.plugins = [
  ];

  wayland.windowManager.hyprland.extraConfig = ''
    pcall(require, "monitors")

    local themeConfig = os.getenv("HOME") .. "/.config/lkasper-hyprland/current/hypr.lua"
    local themeChunk = loadfile(themeConfig)
    if themeChunk then
      pcall(themeChunk)
    end

    local TRAVEL_MONITOR_DESC = "Invalid Vendor Codename - RTK 0x2555 0x20231128"
    local MAIN_WORKSPACES = 6
    local LAST_WORKSPACE = 10

    local function is_travel_monitor(monitor)
      return monitor.description == TRAVEL_MONITOR_DESC
    end

    local function monitor_rank(monitor)
      if monitor.name:match("^eDP") then
        return 3
      end
      if monitor.name:match("^DP") then
        return 1
      end
      if monitor.name:match("^HDMI") then
        return 2
      end
      return 4
    end

    local function connected_monitors()
      local monitors = {}
      for _, monitor in ipairs(hl.get_monitors()) do
        table.insert(monitors, monitor)
      end
      table.sort(monitors, function(a, b)
        local rank_a, rank_b = monitor_rank(a), monitor_rank(b)
        if rank_a ~= rank_b then
          return rank_a < rank_b
        end
        return a.id < b.id
      end)
      return monitors
    end

    local function select_monitor(monitors, skip_name, allow_travel)
      for _, monitor in ipairs(monitors) do
        if monitor.name ~= skip_name and (allow_travel or not is_travel_monitor(monitor)) then
          return monitor
        end
      end
      return nil
    end

    local function pick_displays()
      local monitors = connected_monitors()
      local main = select_monitor(monitors, nil, false) or select_monitor(monitors, nil, true)
      if main == nil then
        return nil, nil
      end
      local secondary = select_monitor(monitors, main.name, false) or select_monitor(monitors, main.name, true)
      return main, secondary
    end

    local function target_for(index, main, secondary)
      if secondary ~= nil and index > MAIN_WORKSPACES then
        return secondary
      end
      return main
    end

    local function apply_workspace_rules(main, secondary)
      for index = 1, LAST_WORKSPACE do
        if secondary ~= nil or index <= MAIN_WORKSPACES then
          hl.workspace_rule({ workspace = tostring(index), monitor = target_for(index, main, secondary).name })
        end
      end

      hl.workspace_rule({ workspace = "1", monitor = main.name, default = true })

      if secondary ~= nil then
        hl.workspace_rule({ workspace = tostring(MAIN_WORKSPACES + 1), monitor = secondary.name, default = true })
      end
    end

    local function move_workspaces(main, secondary)
      for _, workspace in ipairs(hl.get_workspaces()) do
        local index = workspace.id
        if index ~= nil and index >= 1 and index <= LAST_WORKSPACE then
          local target = target_for(index, main, secondary)
          local current = workspace.monitor
          if current == nil or current.name ~= target.name then
            hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(index), monitor = target.name }))
          end
        end
      end
    end

    local function apply(reposition)
      local main, secondary = pick_displays()
      if main == nil then
        return
      end
      apply_workspace_rules(main, secondary)
      if reposition then
        move_workspaces(main, secondary)
      end
    end

    apply(false)

    hl.on("hyprland.start", function()
      apply(true)
    end)

    hl.on("monitor.added", function()
      apply(true)
    end)

    hl.on("monitor.removed", function()
      apply(false)
    end)

    hl.on("config.reloaded", function()
      apply(false)
    end)
  '';
}

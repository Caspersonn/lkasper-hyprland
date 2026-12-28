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
      local ok, colors = pcall(themeChunk)
      if ok and type(colors) == "table" then
        hl.config({
          general = {
            col = {
              active_border = colors.primary,
              inactive_border = colors.outline_variant,
            },
          },
          group = {
            col = {
              border_active = colors.primary,
              border_inactive = colors.outline_variant,
            },
          },
        })
      end
    end

    local TRAVEL_MONITOR_DESC = "Invalid Vendor Codename - RTK 0x2555 0x20231128"
    local MAIN_WORKSPACES = 6
    local LAST_WORKSPACE = 10
    local workspace_rules = {}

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

    local function heuristic_workspaces()
      local monitors = connected_monitors()
      local main = select_monitor(monitors, nil, false) or select_monitor(monitors, nil, true)
      if main == nil then
        return {}
      end
      local secondary = select_monitor(monitors, main.name, false) or select_monitor(monitors, main.name, true)
      local assignments = {}
      for index = 1, LAST_WORKSPACE do
        if secondary ~= nil or index <= MAIN_WORKSPACES then
          if secondary ~= nil and index > MAIN_WORKSPACES then
            assignments[index] = secondary.name
          else
            assignments[index] = main.name
          end
        end
      end
      return assignments
    end

    local function parse_json_string(text, position)
      if text:sub(position, position) ~= '"' then
        error("expected string")
      end
      local index = position + 1
      local chars = {}
      while index <= #text do
        local ch = text:sub(index, index)
        if ch == '"' then
          return table.concat(chars), index + 1
        end
        if ch == "\\" then
          local escaped = text:sub(index + 1, index + 1)
          if escaped == '"' or escaped == "\\" or escaped == "/" then
            chars[#chars + 1] = escaped
          elseif escaped == "b" then
            chars[#chars + 1] = "\b"
          elseif escaped == "f" then
            chars[#chars + 1] = "\f"
          elseif escaped == "n" then
            chars[#chars + 1] = "\n"
          elseif escaped == "r" then
            chars[#chars + 1] = "\r"
          elseif escaped == "t" then
            chars[#chars + 1] = "\t"
          else
            error("invalid escape")
          end
          index = index + 2
        else
          if string.byte(ch) < 32 then
            error("invalid character")
          end
          chars[#chars + 1] = ch
          index = index + 1
        end
      end
      error("unterminated string")
    end

    local function skip_whitespace(text, position)
      while position <= #text and text:sub(position, position):match("%s") do
        position = position + 1
      end
      return position
    end

    local function parse_workspace_object(text)
      local position = skip_whitespace(text, 1)
      if text:sub(position, position) ~= "{" then
        error("expected object")
      end
      position = skip_whitespace(text, position + 1)
      local result = {}
      if text:sub(position, position) == "}" then
        position = skip_whitespace(text, position + 1)
        if position <= #text then
          error("trailing data")
        end
        return result
      end
      while true do
        if text:sub(position, position) ~= '"' then
          error("expected key")
        end
        local key
        key, position = parse_json_string(text, position)
        position = skip_whitespace(text, position)
        if text:sub(position, position) ~= ":" then
          error("expected colon")
        end
        position = skip_whitespace(text, position + 1)
        if text:sub(position, position) ~= '"' then
          error("expected value")
        end
        local value
        value, position = parse_json_string(text, position)
        result[key] = value
        position = skip_whitespace(text, position)
        local ch = text:sub(position, position)
        if ch == "," then
          position = skip_whitespace(text, position + 1)
        elseif ch == "}" then
          position = skip_whitespace(text, position + 1)
          break
        else
          error("expected separator")
        end
      end
      if position <= #text then
        error("trailing data")
      end
      return result
    end

    local function read_workspace_state()
      local home = os.getenv("HOME") or ""
      local handle = io.open(home .. "/.config/lkasper-hyprland/workspaces.json", "r")
      if handle == nil then
        return nil
      end
      local content = handle:read("*a")
      handle:close()
      local ok, decoded = pcall(parse_workspace_object, content)
      if not ok or type(decoded) ~= "table" then
        return nil
      end
      local assignments = {}
      for key, value in pairs(decoded) do
        local index = tonumber(key)
        if
          index == nil
          or index < 1
          or index > LAST_WORKSPACE
          or math.floor(index) ~= index
          or tostring(index) ~= key
          or type(value) ~= "string"
          or value == ""
        then
          return nil
        end
        assignments[index] = value
      end
      return assignments
    end

    local function load_workspaces()
      local saved = read_workspace_state()
      if saved ~= nil then
        return saved
      end
      return heuristic_workspaces()
    end

    local function apply_workspace_rules(assignments)
      local active = {}
      for _, monitor in ipairs(hl.get_monitors()) do
        active[monitor.name] = true
      end
      for index = 1, LAST_WORKSPACE do
        local target = assignments[index]
        local entry = workspace_rules[index]
        if target ~= nil and active[target] then
          if entry == nil then
            local spec = { workspace = tostring(index), monitor = target }
            if index == 1 or index == MAIN_WORKSPACES + 1 then
              spec.default = true
            end
            local rule = hl.workspace_rule(spec)
            if rule ~= nil then
              workspace_rules[index] = { rule = rule, monitor = target }
            end
          else
            if not entry.rule:is_enabled() then
              entry.rule:set_enabled(true)
            end
            if entry.monitor ~= target then
              local spec = { workspace = tostring(index), monitor = target }
              if index == 1 or index == MAIN_WORKSPACES + 1 then
                spec.default = true
              end
              local rule = hl.workspace_rule(spec)
              if rule ~= nil then
                workspace_rules[index] = { rule = rule, monitor = target }
              end
            end
          end
        elseif entry ~= nil and entry.rule:is_enabled() then
          entry.rule:set_enabled(false)
        end
      end
    end

    local function move_workspaces(assignments)
      local active = {}
      for _, monitor in ipairs(hl.get_monitors()) do
        active[monitor.name] = true
      end
      for _, workspace in ipairs(hl.get_workspaces()) do
        local index = workspace.id
        if index ~= nil and index >= 1 and index <= LAST_WORKSPACE then
          local target = assignments[index]
          if target ~= nil and active[target] then
            local current = workspace.monitor
            if current == nil or current.name ~= target then
              hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(index), monitor = target }))
            end
          end
        end
      end
    end

    local function apply_workspaces(reposition)
      local assignments = load_workspaces()
      apply_workspace_rules(assignments)
      if reposition then
        move_workspaces(assignments)
      end
    end

    _lkh_apply_workspaces = function(reposition)
      apply_workspaces(reposition)
    end

    apply_workspaces(false)

    hl.on("hyprland.start", function()
      apply_workspaces(true)
    end)

    hl.on("monitor.added", function()
      apply_workspaces(true)
    end)

    hl.on("monitor.removed", function()
      apply_workspaces(false)
    end)

    hl.on("config.reloaded", function()
      apply_workspaces(false)
    end)
  '';
}

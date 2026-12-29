{
  pkgs,
  lib,
  lkh,
  wallpaperSync ? {
    repoDir = null;
    remote = "origin";
    branch = "main";
  },
}:
let
  inherit (lkh)
    dataRoot
    themeRoot
    stateDir
    defaultWallpaperId
    defaultMode
    ;

  repoDir = if wallpaperSync.repoDir == null then "" else toString wallpaperSync.repoDir;
  syncRemote = wallpaperSync.remote;
  syncBranch = wallpaperSync.branch;

  expectedThemeFiles = [
    "ui-theme.json"
    "wallpaper.path"
    "colors.json"
    "colors-ansi.json"
    "nvim.lua"
    "foot.ini"
    "ghostty"
    "tmux.conf"
    "fish.fish"
    "btop.theme"
    "clipse-theme.json"
    "starship.toml"
    "hypr.lua"
    "hyprlock.conf"
    "gtk.css"
    "opencode.json"
    "yazi-theme.toml"
  ];

  migrateCurrent = ''
    if [ -e "${stateDir}/current" ] && [ ! -L "${stateDir}/current" ]; then
      rm -f "${stateDir}/current/theme.name"
      rmdir "${stateDir}/current" 2>/dev/null || rm -rf "${stateDir}/current"
    fi
    rm -f "${stateDir}/current.new"
  '';

  theme-apply = pkgs.writeShellApplication {
    name = "theme-apply";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.glib
      pkgs.procps
      pkgs.tmux
      pkgs.fish
      pkgs.jq
      pkgs.matugen
    ];
    text = ''
      pair="''${1:-}"
      mode="''${2:-}"
      if [ -z "$pair" ] || [ -z "$mode" ]; then
        echo "usage: theme-apply <wallpaper-id> <light|dark>" >&2
        exit 1
      fi
      if [ "$mode" != "light" ] && [ "$mode" != "dark" ]; then
        echo "theme-apply: mode must be light or dark, got '$mode'" >&2
        exit 1
      fi

      wallpaper_dir="$HOME/${dataRoot}/wallpapers/$mode"
      image=""
      for ext in png jpg jpeg; do
        if [ -f "$wallpaper_dir/$pair.$ext" ]; then
          image="$wallpaper_dir/$pair.$ext"
          break
        fi
        if [ -f "$wallpaper_dir/$pair-$mode.$ext" ]; then
          image="$wallpaper_dir/$pair-$mode.$ext"
          break
        fi
      done
      if [ -z "$image" ]; then
        echo "theme-apply: no $mode wallpaper named '$pair' at $wallpaper_dir" >&2
        exit 1
      fi

      state_root="${stateDir}"
      bundle_dir="$HOME/${themeRoot}/$pair"
      bundle="$bundle_dir/$mode"
      stage="$bundle_dir/.stage.$$"
      old="$bundle_dir/.old.$$"

      mkdir -p "$bundle_dir" "$state_root"
      rm -rf "$stage" "$old"
      mkdir -p "$stage"
      trap 'rm -rf "$stage" "$old"' EXIT

      if ! matugen --config "$HOME/.config/matugen/config.toml" --prefer saturation --prefix "$stage/" --mode "$mode" image "$image" >/dev/null; then
        echo "theme-apply: matugen failed for $pair ($mode)" >&2
        exit 1
      fi

      for file in ${lib.concatStringsSep " " expectedThemeFiles}; do
        if [ ! -s "$stage/$file" ]; then
          echo "theme-apply: matugen did not generate $file" >&2
          exit 1
        fi
      done

      if ! jq -e --arg mode "$mode" '
        (.schema == 1) and
        (.mode == $mode) and
        ([.background, .surface, .foreground, .muted, .accent, .red, .yellow, .green, .blue]
          | all(.[]; (type == "string") and test("^#[0-9a-f]{6}$")))
      ' "$stage/ui-theme.json" >/dev/null 2>&1; then
        echo "theme-apply: generated ui-theme.json is invalid" >&2
        exit 1
      fi

      generated_wallpaper="$(cat "$stage/wallpaper.path")"
      if [ "$generated_wallpaper" != "$image" ]; then
        echo "theme-apply: wallpaper.path does not match active image" >&2
        exit 1
      fi

      if [ -d "$bundle" ]; then
        mv "$bundle" "$old"
        if ! mv "$stage" "$bundle"; then
          mv "$old" "$bundle"
          echo "theme-apply: could not replace theme bundle" >&2
          exit 1
        fi
        rm -rf "$old"
      else
        mv "$stage" "$bundle"
      fi

      if [ -e "$state_root/current" ] && [ ! -L "$state_root/current" ]; then
        ${migrateCurrent}
      fi
      ln -sfn "$bundle" "$state_root/current.new"
      mv -Tf "$state_root/current.new" "$state_root/current"
      printf '%s %s\n' "$pair" "$mode" > "$state_root/state.new.$$"
      mv -f "$state_root/state.new.$$" "$state_root/state"

      if [ "''${LKH_THEME_SKIP_RELOAD:-0}" != "1" ]; then
        wallpaper="$(cat "$bundle/wallpaper.path")"
        hyprctl hyprpaper preload "$wallpaper" >/dev/null 2>&1 || true
        hyprctl hyprpaper wallpaper ",$wallpaper" >/dev/null 2>&1 || true
        hyprctl reload >/dev/null 2>&1 || true

        pkill -USR1 -x foot >/dev/null 2>&1 || true
        pkill -USR2 -f '^opencode *$' >/dev/null 2>&1 || true

        claude_settings="$HOME/.claude/settings.json"
        if [ -f "$claude_settings" ]; then
          if jq --arg t "$mode-ansi" '.theme = $t' "$claude_settings" > "$claude_settings.lkh-new" 2>/dev/null; then
            mv -f "$claude_settings.lkh-new" "$claude_settings"
          else
            rm -f "$claude_settings.lkh-new"
          fi
        fi

        if command -v fish >/dev/null 2>&1; then
          fish -c 'source "'"$state_root"'/current/fish.fish"' >/dev/null 2>&1 || true
        fi

        for tmux_dir in "''${TMUX_TMPDIR:-}" "/run/user/$(id -u)" /tmp; do
          [ -n "$tmux_dir" ] || continue
          tmux_sockets="$tmux_dir/tmux-$(id -u)"
          [ -d "$tmux_sockets" ] || continue
          for tmux_socket in "$tmux_sockets"/*; do
            [ -S "$tmux_socket" ] || continue
            tmux -S "$tmux_socket" source-file "$state_root/current/tmux.conf" >/dev/null 2>&1 || true
            tmux -S "$tmux_socket" refresh-client -S >/dev/null 2>&1 || true
          done
        done

        if gdbus call --session --dest org.freedesktop.DBus \
            --object-path /org/freedesktop/DBus \
            --method org.freedesktop.DBus.ListNames 2>/dev/null |
            grep -q com.mitchellh.ghostty; then
          gdbus call --session --dest com.mitchellh.ghostty \
            --object-path /com/mitchellh/ghostty \
            --method org.gtk.Actions.Activate reload-config "[]" "{}" >/dev/null 2>&1 || true
        fi

        export XDG_DATA_DIRS="${pkgs.gsettings-desktop-schemas}/share/gsettings-schemas/${pkgs.gsettings-desktop-schemas.name}:''${XDG_DATA_DIRS:-}"
        if [ "$mode" = "light" ]; then
          gsettings set org.gnome.desktop.interface color-scheme prefer-light >/dev/null 2>&1 || true
          gsettings set org.gnome.desktop.interface gtk-theme Adwaita >/dev/null 2>&1 || true
        else
          gsettings set org.gnome.desktop.interface color-scheme prefer-dark >/dev/null 2>&1 || true
          gsettings set org.gnome.desktop.interface gtk-theme Adwaita-dark >/dev/null 2>&1 || true
        fi

        ags request theme-reload >/dev/null 2>&1 || true
      fi
    '';
  };

  theme-state = pkgs.writeShellApplication {
    name = "theme-state";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      pair="${defaultWallpaperId}"
      mode="${defaultMode}"
      state_root="${stateDir}"
      if [ -f "$state_root/state" ]; then
        state_line=""
        IFS= read -r state_line < "$state_root/state" || true
        state_line="''${state_line%$'\r'}"
        saved_mode="''${state_line##* }"
        saved_pair="''${state_line% *}"
        if [ -n "''${saved_pair:-}" ] && [ "$saved_pair" != "$state_line" ]; then
          if [ "$saved_mode" = "light" ] || [ "$saved_mode" = "dark" ]; then
            for ext in png jpg jpeg; do
              if [ -f "$HOME/${dataRoot}/wallpapers/$saved_mode/$saved_pair.$ext" ]; then
                pair="$saved_pair"
                mode="$saved_mode"
                break
              fi
            done
          fi
        fi
      fi
      printf '%s %s\n' "$pair" "$mode"
    '';
  };

  theme-toggle = pkgs.writeShellApplication {
    name = "theme-toggle";
    runtimeInputs = [
      pkgs.coreutils
      theme-state
      theme-apply
    ];
    text = ''
      state_line="$(theme-state)"
      pair="''${state_line% *}"
      mode="''${state_line##* }"
      if [ "$mode" = "light" ]; then
        next_mode="dark"
      else
        next_mode="light"
      fi
      target_dir="$HOME/${dataRoot}/wallpapers/$next_mode"
      target_pair=""
      for ext in png jpg jpeg; do
        if [ -f "$target_dir/$pair.$ext" ]; then
          target_pair="$pair"
          break
        fi
      done
      if [ -z "$target_pair" ] && [ -d "$target_dir" ]; then
        while IFS= read -r candidate; do
          [ -n "$candidate" ] || continue
          target_pair="$(basename "$candidate")"
          target_pair="''${target_pair%.*}"
          break
        done < <(for ext in png jpg jpeg; do for candidate in "$target_dir"/*."$ext"; do if [ -f "$candidate" ]; then printf '%s\n' "$candidate"; fi; done; done | sort)
      fi
      if [ -z "$target_pair" ]; then
        echo "theme-toggle: no wallpapers available in $next_mode mode" >&2
        exit 1
      fi
      theme-apply "$target_pair" "$next_mode"
    '';
  };

  theme-switch = pkgs.writeShellApplication {
    name = "theme-switch";
    runtimeInputs = [
      pkgs.coreutils
      theme-state
      theme-apply
    ];
    text = ''
      target="''${1:-}"
      if [ -z "$target" ]; then
        echo "usage: theme-switch <wallpaper-id>" >&2
        exit 1
      fi
      state_line="$(theme-state)"
      mode="''${state_line##* }"
      theme-apply "$target" "$mode"
    '';
  };

  wallpaper-add = pkgs.writeShellApplication {
    name = "wallpaper-add";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.git
      pkgs.util-linux
    ];
    text = ''
      repo_dir_default=${lib.escapeShellArg repoDir}
      remote_default=${lib.escapeShellArg syncRemote}
      branch_default=${lib.escapeShellArg syncBranch}
      repo_dir="''${LKH_WALLPAPER_SYNC_REPO_DIR:-$repo_dir_default}"
      remote="''${LKH_WALLPAPER_SYNC_REMOTE:-$remote_default}"
      branch="''${LKH_WALLPAPER_SYNC_BRANCH:-$branch_default}"
      data_dir="$HOME/${dataRoot}"
      status_file="$data_dir/wallpaper-sync.status"

      fail() {
        echo "ERROR: $*" >&2
        exit 1
      }

      mkdir -p "$data_dir"
      exec 9>"$data_dir/wallpaper-sync.lock"
      flock -w 30 9 || fail "another wallpaper import is running"

      if [ "''${1:-}" = "--retry" ] && [ ! -f "$status_file" ]; then
        printf 'OK\tnone\n'
        exit 0
      fi

      [ -n "$repo_dir" ] || fail "wallpaperSync.repoDir is not configured"
      [ -d "$repo_dir" ] || fail "wallpaper sync directory does not exist: $repo_dir"
      git -C "$repo_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1 || fail "wallpaper sync directory is not a Git repository: $repo_dir"

      retry_pending() {
        [ -f "$status_file" ] || return 0
        local pending_mode pending_name
        read -r pending_mode pending_name < "$status_file" || true
        if [ -z "''${pending_mode:-}" ] || [ -z "''${pending_name:-}" ]; then
          rm -f "$status_file"
          return 0
        fi
        if git -C "$repo_dir" push "$remote" "HEAD:$branch" >/dev/null 2>&1; then
          rm -f "$status_file"
          printf 'RETRIED\t%s/%s\n' "$pending_mode" "$pending_name"
          return 0
        fi
        printf 'PENDING\t%s/%s\tpush retry failed\n' "$pending_mode" "$pending_name"
        return 1
      }

      if [ "''${1:-}" = "--retry" ]; then
        if [ ! -f "$status_file" ]; then
          printf 'OK\tnone\n'
          exit 0
        fi
        retry_pending || exit 0
        exit 0
      fi

      [ "$#" -eq 2 ] || fail "usage: wallpaper-add <light|dark> <image>"
      mode="$1"
      source="$2"
      if [ "$mode" != "light" ] && [ "$mode" != "dark" ]; then
        fail "mode must be light or dark"
      fi
      [ -f "$source" ] || fail "source image does not exist: $source"
      [ -r "$source" ] || fail "source image is not readable: $source"

      basename="$(basename "$source")"
      stem="''${basename%.*}"
      ext="''${basename##*.}"
      ext="''${ext,,}"
      case "$ext" in
        png|jpg|jpeg) ;;
        *) fail "unsupported image extension: $basename" ;;
      esac
      [ -n "$stem" ] || fail "image filename has no stem: $basename"
      if [ "$stem" = "." ] || [ "$stem" = ".." ]; then
        fail "invalid image filename: $basename"
      fi
      filename="$stem.$ext"

      retry_pending >/dev/null || true

      runtime_dir="$data_dir/wallpapers/$mode"
      repo_wallpaper_dir="$repo_dir/wallpapers/$mode"
      for dir in "$runtime_dir" "$repo_wallpaper_dir"; do
        for image_ext in png jpg jpeg; do
          if [ -e "$dir/$stem.$image_ext" ]; then
            fail "wallpaper '$stem' already exists in $mode"
          fi
        done
      done

      mkdir -p "$runtime_dir" "$repo_wallpaper_dir"
      tmp_runtime="$runtime_dir/.$filename.tmp.$$"
      tmp_repo="$repo_wallpaper_dir/.$filename.tmp.$$"
      cp "$source" "$tmp_runtime"
      mv -f "$tmp_runtime" "$runtime_dir/$filename"
      if ! cp "$source" "$tmp_repo" || ! mv -f "$tmp_repo" "$repo_wallpaper_dir/$filename"; then
        rm -f "$tmp_repo" "$runtime_dir/$filename"
        fail "unable to copy wallpaper into sync repository"
      fi

      repo_relative="wallpapers/$mode/$filename"
      git -C "$repo_dir" add -- "$repo_relative" || {
        rm -f "$repo_wallpaper_dir/$filename" "$runtime_dir/$filename"
        fail "unable to stage wallpaper in sync repository"
      }
      if ! git -C "$repo_dir" commit --only -m "Add wallpaper $mode/$filename" -- "$repo_relative" >/dev/null 2>&1; then
        git -C "$repo_dir" restore --staged -- "$repo_relative" >/dev/null 2>&1 || true
        rm -f "$repo_wallpaper_dir/$filename" "$runtime_dir/$filename"
        fail "unable to commit wallpaper to sync repository"
      fi

      if git -C "$repo_dir" push "$remote" "HEAD:$branch" >/dev/null 2>&1; then
        rm -f "$status_file"
        printf 'OK\t%s/%s\n' "$mode" "$filename"
      else
        printf '%s %s\n' "$mode" "$filename" > "$status_file"
        printf 'PENDING\t%s/%s\tpush failed\n' "$mode" "$filename"
      fi
    '';
  };

  wallpaper-remove = pkgs.writeShellApplication {
    name = "wallpaper-remove";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.git
      pkgs.util-linux
    ];
    text = ''
      repo_dir_default=${lib.escapeShellArg repoDir}
      remote_default=${lib.escapeShellArg syncRemote}
      branch_default=${lib.escapeShellArg syncBranch}
      repo_dir="''${LKH_WALLPAPER_SYNC_REPO_DIR:-$repo_dir_default}"
      remote="''${LKH_WALLPAPER_SYNC_REMOTE:-$remote_default}"
      branch="''${LKH_WALLPAPER_SYNC_BRANCH:-$branch_default}"
      data_dir="$HOME/${dataRoot}"
      status_file="$data_dir/wallpaper-sync.status"
      state_file="${stateDir}/state"

      fail() {
        echo "ERROR: $*" >&2
        exit 1
      }

      mkdir -p "$data_dir"
      exec 9>"$data_dir/wallpaper-sync.lock"
      flock -w 30 9 || fail "another wallpaper sync operation is running"

      if [ "''${1:-}" = "--retry" ] && [ ! -f "$status_file" ]; then
        printf 'OK\tnone\n'
        exit 0
      fi

      if [ "''${1:-}" = "--retry" ]; then
        [ -n "$repo_dir" ] || fail "wallpaperSync.repoDir is not configured"
        [ -d "$repo_dir" ] || fail "wallpaper sync directory does not exist: $repo_dir"
        git -C "$repo_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1 || fail "wallpaper sync directory is not a Git repository: $repo_dir"
        read -r pending_mode pending_name < "$status_file" || true
        if [ -z "''${pending_mode:-}" ] || [ -z "''${pending_name:-}" ]; then
          rm -f "$status_file"
          printf 'OK\tnone\n'
          exit 0
        fi
        if git -C "$repo_dir" push "$remote" "HEAD:$branch" >/dev/null 2>&1; then
          rm -f "$status_file"
          printf 'RETRIED\t%s/%s\n' "$pending_mode" "$pending_name"
        else
          printf 'PENDING\t%s/%s\tpush retry failed\n' "$pending_mode" "$pending_name"
        fi
        exit 0
      fi

      [ "$#" -eq 2 ] || fail "usage: wallpaper-remove <light|dark> <filename>"
      mode="$1"
      filename="$2"
      if [ "$mode" != "light" ] && [ "$mode" != "dark" ]; then
        fail "mode must be light or dark"
      fi
      [ -n "$filename" ] || fail "missing wallpaper filename"
      case "$filename" in
        */*|*\\*|.*) fail "invalid wallpaper filename: $filename" ;;
      esac
      stem="''${filename%.*}"
      ext="''${filename##*.}"
      ext="''${ext,,}"
      case "$ext" in
        png|jpg|jpeg) ;;
        *) fail "unsupported image extension: $filename" ;;
      esac
      [ -n "$stem" ] || fail "image filename has no stem: $filename"
      if [ "$stem" = "." ] || [ "$stem" = ".." ]; then
        fail "invalid image filename: $filename"
      fi

      [ -n "$repo_dir" ] || fail "wallpaperSync.repoDir is not configured"
      [ -d "$repo_dir" ] || fail "wallpaper sync directory does not exist: $repo_dir"
      git -C "$repo_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1 || fail "wallpaper sync directory is not a Git repository: $repo_dir"

      state_line=""
      if [ -f "$state_file" ]; then
        IFS= read -r state_line < "$state_file" || true
        state_line="''${state_line%$'\r'}"
      fi
      active_mode="''${state_line##* }"
      active_id="''${state_line% *}"
      if [ "$active_mode" = "$mode" ] && [ "$active_id" = "$stem" ]; then
        fail "cannot remove active wallpaper '$stem' ($mode); switch to another wallpaper first"
      fi

      if [ -f "$status_file" ]; then
        read -r pending_mode pending_name < "$status_file" || true
        if [ -n "''${pending_mode:-}" ] && [ -n "''${pending_name:-}" ]; then
          if git -C "$repo_dir" push "$remote" "HEAD:$branch" >/dev/null 2>&1; then
            rm -f "$status_file"
          fi
        else
          rm -f "$status_file"
        fi
      fi

      runtime_file="$data_dir/wallpapers/$mode/$filename"
      repo_relative="wallpapers/$mode/$filename"
      repo_file="$repo_dir/$repo_relative"
      tracked=0
      if git -C "$repo_dir" ls-files --error-unmatch -- "$repo_relative" >/dev/null 2>&1; then
        tracked=1
      fi
      if [ ! -e "$runtime_file" ] && [ ! -e "$repo_file" ] && [ "$tracked" = 0 ]; then
        fail "wallpaper '$filename' not found in $mode"
      fi

      if [ "$tracked" = 1 ]; then
        git -C "$repo_dir" rm --quiet -- "$repo_relative" || fail "unable to stage wallpaper removal in sync repository"
        if ! git -C "$repo_dir" commit --only -m "Remove wallpaper $mode/$filename" -- "$repo_relative" >/dev/null 2>&1; then
          git -C "$repo_dir" restore --staged -- "$repo_relative" >/dev/null 2>&1 || true
          git -C "$repo_dir" restore --source=HEAD --worktree -- "$repo_relative" >/dev/null 2>&1 || true
          fail "unable to commit wallpaper removal to sync repository"
        fi
      elif [ -e "$repo_file" ]; then
        rm -f -- "$repo_file"
      fi

      rm -f -- "$runtime_file"
      bundle_dir="$HOME/${themeRoot}/$stem/$mode"
      if [ -d "$bundle_dir" ]; then
        rm -rf -- "$bundle_dir"
        rmdir --ignore-fail-on-non-empty "$HOME/${themeRoot}/$stem" 2>/dev/null || true
      fi

      if git -C "$repo_dir" push "$remote" "HEAD:$branch" >/dev/null 2>&1; then
        rm -f "$status_file"
        printf 'OK\t%s/%s\n' "$mode" "$filename"
      else
        printf '%s %s\n' "$mode" "$filename" > "$status_file"
        printf 'PENDING\t%s/%s\tpush failed\n' "$mode" "$filename"
      fi
    '';
  };
in
{
  inherit
    migrateCurrent
    theme-apply
    theme-state
    theme-toggle
    theme-switch
    wallpaper-add
    wallpaper-remove
    ;

  all = [
    theme-apply
    theme-state
    theme-toggle
    theme-switch
    wallpaper-add
    wallpaper-remove
  ];
}

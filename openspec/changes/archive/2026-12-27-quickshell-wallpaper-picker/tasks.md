## 1. Wallpaper source layout and validation

- [x] 1.1 Moved existing images into `wallpapers/light/` and `wallpapers/dark/`, kept `wallpapers/pairs.nix` role filenames unchanged, and updated `wallpapers/regenerate-palettes.sh`, `lib/themes.nix`, and `modules/home-manager/hyprpaper.nix` to mode-directory paths; verified with `find wallpapers/light wallpapers/dark -maxdepth 1 -type f` and `bash -n wallpapers/regenerate-palettes.sh`.
- [x] 1.2 Updated `lib/themes.nix` to validate images per mode directory and reject unpaired, duplicate, missing, malformed, and wrong-role images with the offending filename and pair role named; verified with `nix eval --impure --json --expr 'let f = builtins.getFlake (toString ./.); lib = f.inputs.nixpkgs.lib; lkh = import ./lib/themes.nix { inherit lib; inputs = f.inputs; }; in lkh.validation'` returning all validation arrays empty.
- [x] 1.3 Added `wallpapers/tests/validation.test.js` covering a valid paired layout, unpaired image, duplicate claim, wrong-role image, missing referenced image, and malformed pair role; ran `node --test wallpapers/tests/validation.test.js` and observed 6/6 passing with deliberate failures naming the offenders.
- [x] 1.4 Updated `modules/home-manager/themes.nix` to deploy `wallpapers/light/<file>`, `wallpapers/dark/<file>`, and flat `wallpapers/<file>` compatibility copies plus unchanged-shape `pairs.json`; verified by evaluating `lkh-themes` `config.home.file` names and observing `.local/share/lkasper-hyprland/pairs.json`, all four flat files, and all four mode-directory files.

## 2. Quickshell wallpaper picker

- [x] 2.1 Added `quickshell/wallpaper-picker/WallpaperModel.js` reading state, manifest, and runtime listing markers, resolving the active mode directory, sorting pairs deterministically, and returning empty/error results for missing or malformed input; ran `node --test quickshell/wallpaper-picker/tests/model.test.js` and observed 9/9 passing.
- [x] 2.2 Implemented `quickshell/wallpaper-picker/WallpaperPicker.qml` matching `AppLauncher.qml`/`MonitorManager.qml`: full-screen overlay, exclusive keyboard focus, backdrop/Escape close, centered 900x620 card, 3-column `GridView` with arrow/Enter/click navigation, current-pair marker, loading/error/empty/switch-error states, and semantic `Theme` tokens directly; isolated `qs -p` load showed no QML errors and grep confirmed no compatibility aliases, palette indexes, hardcoded colours, or polling timers.
- [x] 2.3 Wired tile selection to run `theme-switch <pair>` through `sh -c 'theme-switch "$1"' theme-switch <pair>`, close on exit 0, and stay open with `Unable to switch wallpaper` on failure; sandbox mock selection logged `ghibli` and closed, forced exit 1 stayed open with the error, and the picker contains no writes to `state`, `current`, or `hyprpaper`.
- [x] 2.4 Added model/state tests for manifest parsing, active-mode selection, and malformed input; ran `node --test quickshell/wallpaper-picker/tests/model.test.js wallpapers/tests/validation.test.js quickshell/keybind-overlay/tests/parser.test.js` and observed 26/26 passing; no flake checks harness exists in this checkout, so QML composition was verified through isolated `qs -p` loading and grep checks for forbidden tokens.

## 3. Shell integration and verification

- [x] 3.1 Instantiated the picker in `quickshell/shell.qml`, added IPC `qs ipc call wallpapers toggle`, and added the `SUPER + W` bind in `modules/home-manager/quickshell.nix`; isolated `qs -p /tmp/opencode/wallpaper-picker-test ipc call wallpapers toggle` toggled open and closed without restarting the shell, and `nixfmt --check` passes on touched Nix files.
- [x] 3.2 Verified picker behavior in a sandbox HOME with mock `theme-switch`: dark open showed beach/ghibli dark paths with current beach selected; Right arrow selected ghibli and Return logged `theme-switch ghibli` and closed; light state reopen showed light paths with current beach; forced switch failure stayed open with error; Escape closed; real user state remained `beach dark` with mtime 1789934210 and `current -> /home/casper/.local/share/lkasper-hyprland/themes/beach/dark`.
- [x] 3.3 Confirmed `pairs.json` keeps its object shape and flat runtime paths resolve; inspected paths include `pairs.json`, `wallpapers/{beach,ghibli}-{light,dark}.png`, `wallpapers/light/*`, and `wallpapers/dark/*`; `ags/` files remained unchanged (`md5sum` shortcuts `b38b3783610cbfe885cae8cf362ec754`, wallpaper-picker `6c14c28fa3de3daefc34f885f4810b`); repo has no jj repository, so `git diff --name-only` showed only the expected tracked path changes (new untracked files are expected too) and no unexpected paths.
- [x] 3.4 Ran `openspec validate quickshell-wallpaper-picker --type change` and confirmed the change validates without errors.

## Notes

- No feature epic bean was requested; this feature is tracked by this OpenSpec change. Related beans: `lkasper-hyprland-2m3q` and `lkasper-hyprland-o51v`.
- Do not modify `ags/` or `openspec/changes/light-dark-mode-switch/`.
- Follow repository conventions: no comments in code, remove existing comments from touched files, format Nix with nixfmt-style formatting, and keep theme state writes inside the existing theme commands.
- Live popup selection was verified with a sandbox HOME and mock `theme-switch` so the user's active wallpaper and state were not changed.

{
  lib,
  ...
}:
let
  wallpaperRoot = ../wallpapers;
  dataRoot = ".local/share/lkasper-hyprland";
  themeRoot = "${dataRoot}/themes";
  stateDir = "$HOME/.config/lkasper-hyprland";
  modes = [
    "light"
    "dark"
  ];

  isImage =
    name: lib.hasSuffix ".png" name || lib.hasSuffix ".jpg" name || lib.hasSuffix ".jpeg" name;

  imageStem = name: lib.removeSuffix ".jpeg" (lib.removeSuffix ".jpg" (lib.removeSuffix ".png" name));

  imagesInDir =
    mode:
    let
      dir = wallpaperRoot + "/${mode}";
    in
    if builtins.pathExists dir then
      builtins.filter (name: builtins.substring 0 1 name != ".") (
        builtins.attrNames (builtins.readDir dir)
      )
    else
      [ ];

  modeImages = lib.genAttrs modes (mode: imagesInDir mode);

  imageIds = mode: lib.unique (map imageStem (builtins.filter isImage modeImages.${mode}));

  sortedIds = mode: builtins.sort builtins.lessThan (imageIds mode);

  allIds = lib.unique (lib.concatMap sortedIds modes);

  defaultMode = "dark";

  defaultWallpaperId =
    let
      darkIds = sortedIds "dark";
    in
    if builtins.elem "beach" darkIds then
      "beach"
    else if darkIds != [ ] then
      builtins.head darkIds
    else if allIds != [ ] then
      builtins.head allIds
    else
      "";

  fileForId =
    mode: id:
    let
      matches = builtins.filter (name: isImage name && imageStem name == id) modeImages.${mode};
    in
    if matches == [ ] then null else builtins.head (builtins.sort builtins.lessThan matches);

  wallpaperPath = mode: image: wallpaperRoot + "/${mode}/${image}";

  defaultWallpaperFile =
    if defaultWallpaperId == "" then null else fileForId defaultMode defaultWallpaperId;

  defaultWallpaperPath =
    if defaultWallpaperFile == null then null else wallpaperPath defaultMode defaultWallpaperFile;

  invalidImages = lib.concatMap (
    mode: map (name: "${mode}/${name}") (builtins.filter (name: !isImage name) modeImages.${mode})
  ) modes;

  duplicateImages = lib.concatMap (
    mode:
    map (stem: "${mode}/${stem}") (
      builtins.filter (
        stem: lib.count (name: isImage name && imageStem name == stem) modeImages.${mode} > 1
      ) (lib.unique (map imageStem (builtins.filter isImage modeImages.${mode})))
    )
  ) modes;
in
{
  inherit
    wallpaperRoot
    dataRoot
    themeRoot
    stateDir
    modes
    modeImages
    imageStem
    isImage
    sortedIds
    allIds
    defaultMode
    defaultWallpaperId
    defaultWallpaperFile
    defaultWallpaperPath
    fileForId
    wallpaperPath
    ;

  validation = {
    inherit invalidImages duplicateImages;
  };
}

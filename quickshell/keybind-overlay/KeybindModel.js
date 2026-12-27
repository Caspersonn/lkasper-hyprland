function asText(value) {
  return value === null || value === undefined ? "" : String(value);
}

function hasOwn(object, key) {
  return Object.prototype.hasOwnProperty.call(object, key);
}

function humanizeToken(value) {
  var text = asText(value).trim();
  if (text === "") return "";
  text = text
    .replace(/([a-z0-9])([A-Z])/g, "$1 $2")
    .replace(/[_-]+/g, " ")
    .replace(/\s+/g, " ")
    .trim()
    .toLowerCase();
  if (text === "") return "";
  return text.charAt(0).toUpperCase() + text.slice(1);
}

var DISPATCHER_LABELS = {
  alterzorder: "Change window order",
  bringactivetotop: "Bring window to top",
  centerwindow: "Center window",
  changegroupactive: "Change group window",
  closewindow: "Close window",
  cyclenext: "Cycle windows",
  cycleprev: "Cycle windows",
  drag: "Drag window",
  exec: "Run command",
  exec_cmd: "Run command",
  execr: "Run command",
  exit: "Exit Hyprland",
  focus: "Focus",
  focusmonitor: "Focus monitor",
  forcekillactive: "Force close window",
  fullscreen: "Toggle fullscreen",
  killactive: "Close window",
  layout: "Change layout",
  layoutmsg: "Layout action",
  move: "Move window",
  moveintogroup: "Move into group",
  moveoutofgroup: "Move out of group",
  moverel: "Move window",
  movetoworkspace: "Move to workspace",
  movetoworkspacesilent: "Move to workspace silently",
  movewindow: "Move window",
  movewindowmonitor: "Move window to monitor",
  pass: "Send key to window",
  pin: "Pin window",
  pseudo: "Toggle pseudotile",
  resize: "Resize",
  resizeactive: "Resize window",
  resizewindow: "Resize window",
  sendshortcut: "Send shortcut",
  setprop: "Set window property",
  splitratio: "Change split ratio",
  submap: "Change submap",
  swapmonitor: "Swap monitors",
  swapsplit: "Swap split",
  swapwindow: "Swap window",
  toggle_special: "Toggle special workspace",
  togglefloating: "Toggle floating",
  togglefullscreen: "Toggle fullscreen",
  togglegroup: "Toggle window group",
  togglespecialworkspace: "Toggle special workspace",
  togglesplit: "Toggle split",
  workspace: "Switch workspace"
};

var KEY_LABELS = {
  apostrophe: "'",
  backslash: "\\",
  backspace: "⌫",
  bracketleft: "[",
  bracketright: "]",
  capslock: "Caps",
  comma: ",",
  delete: "Del",
  del: "Del",
  down: "↓",
  end: "End",
  enter: "⏎",
  equal: "=",
  escape: "Esc",
  esc: "Esc",
  grave: "`",
  home: "Home",
  insert: "Ins",
  left: "←",
  menu: "Menu",
  minus: "-",
  mouse: "Mouse",
  mouse_down: "Wheel Down",
  mouse_up: "Wheel Up",
  mouse_left: "Left Mouse",
  mouse_right: "Right Mouse",
  mouse_middle: "Middle Mouse",
  "mouse:272": "Left Mouse",
  "mouse:273": "Right Mouse",
  "mouse:274": "Middle Mouse",
  "mouse:275": "Back Mouse",
  "mouse:276": "Forward Mouse",
  "mouse:277": "Wheel Up",
  "mouse:278": "Wheel Down",
  next: "PgDn",
  numlock: "Num",
  page_down: "PgDn",
  page_up: "PgUp",
  pagedown: "PgDn",
  pageup: "PgUp",
  period: ".",
  print: "Print",
  prior: "PgUp",
  return: "⏎",
  right: "→",
  scrolllock: "Scroll",
  semicolon: ";",
  slash: "/",
  space: "Space",
  tab: "Tab",
  up: "↑",
  xf86audiomicmute: "Mic Mute",
  xf86audiomute: "Mute",
  xf86audionext: "Next Track",
  xf86audiopause: "Pause",
  xf86audioplay: "Play",
  xf86audioprev: "Prev Track",
  xf86audioraisevolume: "Volume Up",
  xf86audiostop: "Stop",
  xf86audiosuspend: "Suspend",
  xf86audiolowervolume: "Volume Down",
  xf86monbrightnessdown: "Brightness Down",
  xf86monbrightnessup: "Brightness Up",
  xf86poweroff: "Power Off"
};

var MODIFIERS = [
  [64, "Super"],
  [4, "Ctrl"],
  [8, "Alt"],
  [1, "Shift"]
];

function humanizeDispatcher(dispatcher, arg) {
  var raw = asText(dispatcher).trim();
  var argText = asText(arg).trim();
  var name = raw;
  var isLua = false;
  var wrapper = /^HL\.Dispatcher\(([A-Za-z0-9_.]+)\)$/i.exec(raw);
  if (wrapper) {
    name = wrapper[1];
    isLua = true;
  } else if (/^hl\.dsp\./i.test(raw)) {
    name = raw.replace(/^hl\.dsp\./i, "");
    isLua = true;
  }
  name = name.replace(/^hl\.dsp\./i, "");
  var lower = name.toLowerCase();
  var base = hasOwn(DISPATCHER_LABELS, lower)
    ? DISPATCHER_LABELS[lower]
    : humanizeToken(name);
  if (base === "") base = "Unbound action";
  var suffix = "";
  if (argText !== "" && !(isLua && /^-?\d+$/.test(argText))) {
    suffix = ": " + argText;
  }
  return base + suffix;
}

function parseDescription(description, dispatcher, arg) {
  var text = asText(description).trim();
  var match = /^\[([^\[\]]+)\]\s*(.+)$/.exec(text);
  if (match) {
    var group = match[1].trim();
    var label = match[2].trim();
    if (group !== "" && label !== "") {
      return { group: group, label: label };
    }
  }
  if (text !== "" && text.charAt(0) !== "[") {
    return { group: "Other", label: text };
  }
  return { group: "Other", label: humanizeDispatcher(dispatcher, arg) };
}

function prettifyKey(key, mouse) {
  var raw = asText(key).trim();
  if (raw === "") return "?";
  var lower = raw.toLowerCase();
  if (hasOwn(KEY_LABELS, lower)) return KEY_LABELS[lower];
  if (mouse && /^\d+$/.test(raw)) {
    var mouseKey = "mouse:" + raw;
    if (hasOwn(KEY_LABELS, mouseKey)) return KEY_LABELS[mouseKey];
    return "Mouse " + raw;
  }
  if (/^mouse:\d+$/i.test(raw)) {
    return "Mouse " + raw.split(":")[1];
  }
  if (/^f\d{1,2}$/i.test(raw)) return raw.toUpperCase();
  if (raw.length === 1) return raw.toUpperCase();
  if (/^xf86/i.test(raw)) {
    var xf86 = humanizeToken(raw.replace(/^xf86/i, ""));
    if (xf86 !== "") return xf86;
  }
  return humanizeToken(raw) || raw;
}

function modChips(modmask) {
  var mask = Number(modmask);
  if (!isFinite(mask)) mask = 0;
  mask = mask | 0;
  var chips = [];
  for (var i = 0; i < MODIFIERS.length; i++) {
    if ((mask & MODIFIERS[i][0]) !== 0) chips.push(MODIFIERS[i][1]);
  }
  return chips;
}

function normalizeBind(raw, index) {
  var source = raw && typeof raw === "object" ? raw : {};
  var modmask = Number(source.modmask);
  if (!isFinite(modmask)) modmask = 0;
  modmask = modmask | 0;
  var key = asText(source.key);
  var mouse = source.mouse === true;
  var dispatcher = asText(source.dispatcher).trim();
  var arg = asText(source.arg);
  var description = asText(source.description).trim();
  var usesDescription = source.has_description !== false && description !== "";
  var parsed = usesDescription
    ? parseDescription(description, dispatcher, arg)
    : { group: "Other", label: humanizeDispatcher(dispatcher, arg) };
  return {
    index: index,
    modmask: modmask,
    key: key,
    mouse: mouse,
    keyLabel: prettifyKey(key, mouse),
    chips: modChips(modmask),
    dispatcher: dispatcher,
    arg: arg,
    description: description,
    hasDescription: usesDescription,
    group: parsed.group,
    label: parsed.label
  };
}

function digitValue(key) {
  var text = asText(key).trim();
  if (!/^[0-9]$/.test(text)) return null;
  return text === "0" ? 10 : Number(text);
}

function groupBinds(binds) {
  var groupList = [];
  var groupMap = {};
  for (var i = 0; i < binds.length; i++) {
    var bind = binds[i];
    var name = bind.group;
    if (!hasOwn(groupMap, name)) {
      var created = { name: name, bindList: [] };
      groupMap[name] = created;
      groupList.push(created);
    }
    groupMap[name].bindList.push(bind);
  }
  var groups = [];
  for (var g = 0; g < groupList.length; g++) {
    var group = groupList[g];
    var bindList = group.bindList;
    var consumed = [];
    for (var c = 0; c < bindList.length; c++) consumed.push(false);
    var rows = [];
    var groupBindCount = 0;
    for (var idx = 0; idx < bindList.length; idx++) {
      if (consumed[idx]) continue;
      var current = bindList[idx];
      var firstDigit = digitValue(current.key);
      if (firstDigit !== null) {
        var candidates = [];
        for (var j = idx; j < bindList.length; j++) {
          if (consumed[j]) continue;
          var possible = bindList[j];
          var value = digitValue(possible.key);
          if (value !== null && possible.modmask === current.modmask && possible.label === current.label) {
            candidates.push({ index: j, value: value });
          }
        }
        var run = [];
        for (var k = 0; k < candidates.length; k++) {
          if (k === 0 || candidates[k].value === candidates[k - 1].value + 1) {
            run.push(candidates[k]);
          } else {
            break;
          }
        }
        if (run.length > 1) {
          for (var r = 0; r < run.length; r++) consumed[run[r].index] = true;
          rows.push({
            rowId: group.name + ":" + current.modmask + ":" + firstDigit + ":" + current.label + ":" + current.index,
            key: run[0].value + " – " + run[run.length - 1].value,
            label: current.label,
            chips: current.chips,
            bindCount: run.length
          });
          groupBindCount += run.length;
          continue;
        }
      }
      consumed[idx] = true;
      rows.push({
        rowId: group.name + ":" + current.modmask + ":" + current.key + ":" + current.label + ":" + current.index,
        key: current.keyLabel,
        label: current.label,
        chips: current.chips,
        bindCount: 1
      });
      groupBindCount += 1;
    }
    groups.push({ name: group.name, rows: rows, bindCount: groupBindCount });
  }
  return groups;
}

function buildColumns(groups, columnCount) {
  var count = columnCount === undefined ? 2 : Number(columnCount);
  if (!isFinite(count) || count < 1) count = 1;
  count = Math.floor(count);
  if (groups.length === 0) return [];
  var columns = [];
  for (var i = 0; i < count; i++) columns.push({ groups: [], weight: 0 });
  for (var g = 0; g < groups.length; g++) {
    var group = groups[g];
    var weight = group.rows.length + 1;
    var target = columns[0];
    for (var c = 1; c < columns.length; c++) {
      if (columns[c].weight < target.weight) target = columns[c];
    }
    target.groups.push(group);
    target.weight += weight;
  }
  var result = [];
  for (var j = 0; j < columns.length; j++) {
    if (columns[j].groups.length > 0) result.push({ groups: columns[j].groups });
  }
  return result;
}

function failureResult() {
  return {
    ok: false,
    error: "Unable to read Hyprland keybinds",
    binds: [],
    groups: [],
    columns: [],
    bindCount: 0,
    rowCount: 0
  };
}

function parseHyprctlBinds(text) {
  var parsed;
  try {
    parsed = JSON.parse(asText(text));
  } catch (error) {
    return failureResult();
  }
  if (!Array.isArray(parsed)) return failureResult();
  var binds = [];
  for (var i = 0; i < parsed.length; i++) {
    binds.push(normalizeBind(parsed[i], i));
  }
  var groups = groupBinds(binds);
  var columns = buildColumns(groups, 2);
  var rowCount = 0;
  for (var g = 0; g < groups.length; g++) rowCount += groups[g].rows.length;
  return {
    ok: true,
    error: "",
    binds: binds,
    groups: groups,
    columns: columns,
    bindCount: binds.length,
    rowCount: rowCount
  };
}

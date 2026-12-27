const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const sourcePath = path.join(__dirname, "..", "KeybindModel.js");
const source = fs.readFileSync(sourcePath, "utf8");
const moduleShim = { exports: {} };
new Function(
  "module",
  source +
    "\nmodule.exports = { parseHyprctlBinds: parseHyprctlBinds, parseDescription: parseDescription, prettifyKey: prettifyKey, modChips: modChips, humanizeDispatcher: humanizeDispatcher, buildColumns: buildColumns };"
)(moduleShim);
const model = moduleShim.exports;

const bind = (overrides) =>
  Object.assign(
    {
      modmask: 64,
      key: "A",
      dispatcher: "HL.Dispatcher(exec_cmd)",
      arg: 1,
      description: "",
      has_description: false,
      mouse: false
    },
    overrides
  );

test("described binds are grouped and labeled", () => {
  const result = model.parseHyprctlBinds(
    JSON.stringify([
      bind({ key: "Q", description: "[Windows] Close window", has_description: true }),
      bind({ key: "D", description: "[System] Show monitors", has_description: true }),
      bind({ key: "S", description: "[Windows] Toggle split", has_description: true })
    ])
  );
  assert.equal(result.ok, true);
  assert.equal(result.error, "");
  assert.equal(result.bindCount, 3);
  assert.deepEqual(
    result.groups.map((group) => group.name),
    ["Windows", "System"]
  );
  assert.deepEqual(
    result.groups[0].rows.map((row) => row.label),
    ["Close window", "Toggle split"]
  );
  assert.equal(result.groups[1].rows[0].label, "Show monitors");
});

test("undescribed, mouse, and media binds stay visible with readable labels", () => {
  const result = model.parseHyprctlBinds(
    JSON.stringify([
      bind({ modmask: 64, key: "mouse:272", mouse: true, dispatcher: "HL.Dispatcher(drag)", arg: 151 }),
      bind({ modmask: 0, key: "XF86AudioMute", dispatcher: "HL.Dispatcher(exec_cmd)", arg: 163 }),
      bind({ modmask: 69, key: "W", dispatcher: "HL.Dispatcher(exec_cmd)", arg: 181 }),
      bind({ modmask: 0, key: "Return", dispatcher: "HL.Dispatcher(exec_cmd)", arg: 12 })
    ])
  );
  assert.equal(result.ok, true);
  assert.equal(result.bindCount, 4);
  assert.equal(result.groups.length, 1);
  assert.equal(result.groups[0].name, "Other");
  const rows = result.groups[0].rows;
  assert.equal(rows[0].label, "Drag window");
  assert.deepEqual(rows[0].chips, ["Super"]);
  assert.equal(rows[0].key, "Left Mouse");
  assert.equal(rows[1].label, "Run command");
  assert.deepEqual(rows[1].chips, []);
  assert.equal(rows[1].key, "Mute");
  assert.deepEqual(rows[2].chips, ["Super", "Ctrl", "Shift"]);
  assert.equal(rows[3].key, "⏎");
});

test("malformed, plain, and disabled descriptions fall back safely", () => {
  assert.deepEqual(model.parseDescription("[Broken", "HL.Dispatcher(exec_cmd)", 27), {
    group: "Other",
    label: "Run command"
  });
  assert.deepEqual(model.parseDescription("[] Missing group", "HL.Dispatcher(focus)", 3), {
    group: "Other",
    label: "Focus"
  });
  assert.deepEqual(model.parseDescription("Plain description", "HL.Dispatcher(focus)", 3), {
    group: "Other",
    label: "Plain description"
  });
  assert.deepEqual(model.parseDescription("  [Launcher]  Walker fallback  ", "", ""), {
    group: "Launcher",
    label: "Walker fallback"
  });
  const result = model.parseHyprctlBinds(
    JSON.stringify([
      bind({ key: "P", description: "[Ignored] Label", has_description: false, dispatcher: "HL.Dispatcher(exec_cmd)", arg: 27 }),
      bind({ key: "O", description: "[Broken", has_description: true, dispatcher: "HL.Dispatcher(move)", arg: 5 }),
      bind({ key: "M", description: "Plain label", has_description: true, dispatcher: "HL.Dispatcher(focus)", arg: 9 })
    ])
  );
  assert.equal(result.bindCount, 3);
  assert.equal(result.groups.length, 1);
  assert.equal(result.groups[0].name, "Other");
  assert.deepEqual(
    result.groups[0].rows.map((row) => row.label),
    ["Run command", "Move window", "Plain label"]
  );
});

test("modifier bits map to ordered chips", () => {
  assert.deepEqual(model.modChips(0), []);
  assert.deepEqual(model.modChips(64), ["Super"]);
  assert.deepEqual(model.modChips(4), ["Ctrl"]);
  assert.deepEqual(model.modChips(8), ["Alt"]);
  assert.deepEqual(model.modChips(1), ["Shift"]);
  assert.deepEqual(model.modChips(64 | 4 | 8 | 1), ["Super", "Ctrl", "Alt", "Shift"]);
  assert.deepEqual(model.modChips(69), ["Super", "Ctrl", "Shift"]);
});

test("keys are normalized for special keys, letters, and mouse buttons", () => {
  assert.equal(model.prettifyKey("slash"), "/");
  assert.equal(model.prettifyKey("Return"), "⏎");
  assert.equal(model.prettifyKey("Escape"), "Esc");
  assert.equal(model.prettifyKey("Backspace"), "⌫");
  assert.equal(model.prettifyKey("left"), "←");
  assert.equal(model.prettifyKey("right"), "→");
  assert.equal(model.prettifyKey("up"), "↑");
  assert.equal(model.prettifyKey("down"), "↓");
  assert.equal(model.prettifyKey("minus"), "-");
  assert.equal(model.prettifyKey("equal"), "=");
  assert.equal(model.prettifyKey("comma"), ",");
  assert.equal(model.prettifyKey("period"), ".");
  assert.equal(model.prettifyKey("space"), "Space");
  assert.equal(model.prettifyKey("PRINT"), "Print");
  assert.equal(model.prettifyKey("a"), "A");
  assert.equal(model.prettifyKey("mouse:272"), "Left Mouse");
  assert.equal(model.prettifyKey("mouse:273"), "Right Mouse");
  assert.equal(model.prettifyKey("XF86MonBrightnessUp"), "Brightness Up");
  assert.equal(model.prettifyKey(""), "?");
});

test("dispatcher labels omit internal Lua numeric arguments", () => {
  assert.equal(model.humanizeDispatcher("HL.Dispatcher(exec_cmd)", 27), "Run command");
  assert.equal(model.humanizeDispatcher("HL.Dispatcher(focus)", "left"), "Focus: left");
  assert.equal(model.humanizeDispatcher("exec", "kitty"), "Run command: kitty");
  assert.equal(model.humanizeDispatcher("unknown_action", ""), "Unknown action");
  assert.equal(model.humanizeDispatcher("", ""), "Unbound action");
});

test("consecutive digits collapse across interleaved labels and preserve bind counts", () => {
  const binds = [];
  const digits = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"];
  for (let i = 0; i < digits.length; i++) {
    binds.push(bind({ key: digits[i], description: "[Workspaces] Switch workspace", has_description: true }));
    binds.push(bind({ modmask: 65, key: digits[i], description: "[Workspaces] Move to workspace", has_description: true }));
  }
  binds.push(bind({ modmask: 64, key: "comma", description: "[Workspaces] Previous workspace", has_description: true }));
  binds.push(bind({ modmask: 64, key: "mouse:272", mouse: true, description: "", has_description: false, dispatcher: "HL.Dispatcher(drag)", arg: 151 }));
  const result = model.parseHyprctlBinds(JSON.stringify(binds));
  assert.equal(result.ok, true);
  assert.equal(result.bindCount, 22);
  assert.equal(result.groups.length, 2);
  assert.equal(result.groups[0].name, "Workspaces");
  assert.equal(result.groups[0].rows.length, 3);
  assert.equal(result.groups[0].rows[0].key, "1 – 10");
  assert.equal(result.groups[0].rows[0].bindCount, 10);
  assert.equal(result.groups[0].rows[1].key, "1 – 10");
  assert.equal(result.groups[0].rows[1].bindCount, 10);
  assert.deepEqual(result.groups[0].rows[1].chips, ["Super", "Shift"]);
  assert.equal(result.groups[0].rows[2].key, ",");
  assert.equal(result.groups[1].name, "Other");
  const total = result.groups.reduce(
    (sum, group) => sum + group.rows.reduce((groupSum, row) => groupSum + row.bindCount, 0),
    0
  );
  assert.equal(total, result.bindCount);
});

test("non-consecutive digits are not collapsed", () => {
  const result = model.parseHyprctlBinds(
    JSON.stringify([
      bind({ key: "1", description: "[Workspaces] Switch workspace", has_description: true }),
      bind({ key: "3", description: "[Workspaces] Switch workspace", has_description: true }),
      bind({ key: "4", description: "[Workspaces] Switch workspace", has_description: true })
    ])
  );
  const rows = result.groups[0].rows;
  assert.equal(rows.length, 2);
  assert.equal(rows[0].key, "1");
  assert.equal(rows[0].bindCount, 1);
  assert.equal(rows[1].key, "3 – 4");
  assert.equal(rows[1].bindCount, 2);
});

test("empty input, invalid JSON, and non-arrays produce safe results", () => {
  for (const input of ["", "{", "null", "{}", "42", undefined]) {
    const result = model.parseHyprctlBinds(input);
    assert.equal(result.ok, false);
    assert.notEqual(result.error, "");
    assert.deepEqual(result.groups, []);
    assert.deepEqual(result.columns, []);
    assert.equal(result.bindCount, 0);
    assert.equal(result.rowCount, 0);
  }
  const empty = model.parseHyprctlBinds("[]");
  assert.equal(empty.ok, true);
  assert.equal(empty.error, "");
  assert.equal(empty.bindCount, 0);
  assert.equal(empty.rowCount, 0);
  assert.deepEqual(empty.columns, []);
});

test("malformed entries inside an array remain represented", () => {
  const result = model.parseHyprctlBinds(JSON.stringify([null, {}, bind({ key: "A" })]));
  assert.equal(result.ok, true);
  assert.equal(result.bindCount, 3);
  assert.equal(result.groups.length, 1);
  assert.equal(result.groups[0].rows.length, 3);
  assert.equal(result.groups[0].rows[0].label, "Unbound action");
});

test("columns are balanced across groups", () => {
  const rows = (count) => Array.from({ length: count }, (_, index) => ({ key: String(index), label: "x", chips: [], bindCount: 1 }));
  const groups = [
    { name: "A", rows: rows(5) },
    { name: "B", rows: rows(1) },
    { name: "C", rows: rows(1) },
    { name: "D", rows: rows(1) }
  ];
  const columns = model.buildColumns(groups, 2);
  assert.equal(columns.length, 2);
  const totalRows = (column) => column.groups.reduce((sum, group) => sum + group.rows.length, 0);
  assert.deepEqual(columns.map(totalRows).sort((a, b) => a - b), [3, 5]);
  const names = columns.flatMap((column) => column.groups.map((group) => group.name)).sort();
  assert.deepEqual(names, ["A", "B", "C", "D"]);
  assert.deepEqual(model.buildColumns([], 2), []);
  assert.equal(model.buildColumns([groups[0]], 2).length, 1);
});

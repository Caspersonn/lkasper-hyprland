pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

Singleton {
  id: root

  property var monitors: []
  property bool loading: false
  property bool persistenceAvailable: false
  property string configFormat: "lua"
  property var _lastEdits: []
  property bool _pendingVerify: false
  property bool workspaceFileExists: false
  property string workspaceFileText: ""
  property bool _workspacePersist: false
  property string _workspaceContent: ""
  property string _workspaceCommandError: ""

  signal monitorsLoaded()
  signal applyDone(bool hasErrors, string errorText)
  signal workspacesApplied(bool hasErrors, string errorText)

  function findCurrentMode(m) {
    const target = `${m.width}x${m.height}`;
    const refresh = Math.round(m.refreshRate);
    const modes = m.availableModes ?? [];
    const match = modes.find(mode => {
      const parsed = /^(\d+x\d+)@([\d.]+)Hz$/.exec(mode);
      return parsed && parsed[1] === target && Math.round(parseFloat(parsed[2])) === refresh;
    });
    return match ?? modes[0] ?? `${target}@${m.refreshRate.toFixed(2)}Hz`;
  }

  function buildMonitorLine(m, prefix) {
    if (m.disabled) return `${prefix}${m.name},disable`;
    const parsed = MonitorUtils.parseMode(m.selectedMode);
    const res = parsed ? `${parsed.w}x${parsed.h}` : m.selectedMode.split("@")[0];
    const rate = parsed ? parsed.rate : m.selectedMode.split("@")[1]?.replace("Hz", "");
    let line = `${prefix}${m.name},${res}@${rate},${m.x}x${m.y},${m.scale}`;
    if (m.transform !== 0) line += `,transform,${m.transform}`;
    if (m.mirrorOf !== "") line += `,mirror,${m.mirrorOf}`;
    return line;
  }

  function buildMonitorArg(m) {
    return buildMonitorLine(m, "keyword monitor ");
  }

  function buildFileContent(edits) {
    return edits.map(m => buildMonitorLine(m, "monitor=")).join("\n") + "\n";
  }

  function buildMonitorLuaLine(m) {
    if (m.disabled) return `hl.monitor({ output = "${m.name}", disabled = true })`;
    const parsed = MonitorUtils.parseMode(m.selectedMode);
    const res = parsed ? `${parsed.w}x${parsed.h}` : m.selectedMode.split("@")[0];
    const rate = parsed ? parsed.rate : m.selectedMode.split("@")[1]?.replace("Hz", "");
    let fields = `output = "${m.name}", mode = "${res}@${rate}", position = "${m.x}x${m.y}", scale = ${m.scale}`;
    if (m.transform !== 0) fields += `, transform = ${m.transform}`;
    if (m.mirrorOf !== "") fields += `, mirror = "${m.mirrorOf}"`;
    return `hl.monitor({ ${fields} })`;
  }

  function buildFileContentLua(edits) {
    return edits.map(buildMonitorLuaLine).join("\n") + "\n";
  }

  function refresh() {
    refreshDebounce.restart();
  }

  function _doRefresh() {
    if (loading) return;
    loading = true;
    queryProc.running = true;
  }

  function apply(edits) {
    if (applyProc.running) return;
    _lastEdits = edits;
    if (configFormat === "lua") {
      applyProc.command = ["hyprctl", "eval", edits.map(buildMonitorLuaLine).join("\n")];
    } else {
      applyProc.command = ["hyprctl", "--batch", edits.map(buildMonitorArg).join(" ; ")];
    }
    applyProc.running = true;
  }

  function persistToFile(edits) {
    const isLua = configFormat === "lua";
    const content = isLua ? buildFileContentLua(edits) : buildFileContent(edits);
    const target = isLua ? "~/.config/hypr/monitors.lua" : "~/.config/hypr/monitors.conf";
    writeProc.command = [
      "python3",
      "-c",
      `import os; open(os.path.expanduser('${target}'), 'w').write(${JSON.stringify(content)})`
    ];
    writeProc.running = true;
  }

  function applyWorkspaces(content, persist) {
    if (workspaceWriteProc.running) return;
    _workspacePersist = persist;
    _workspaceContent = persist ? content : "";
    _workspaceCommandError = "";
    if (persist) {
      workspaceWriteProc.command = [
        "sh",
        "-c",
        "set -e; target=\"$HOME/.config/lkasper-hyprland/workspaces.json\"; mkdir -p \"${target%/*}\"; tmp=\"$target.tmp.$$\"; backup=\"$target.bak.$$\"; had_backup=0; if [ -f \"$target\" ]; then cp -p \"$target\" \"$backup\"; had_backup=1; fi; printf '%s' \"$1\" > \"$tmp\"; mv -f \"$tmp\" \"$target\"; if ! hyprctl eval '_lkh_apply_workspaces(true)' >/dev/null 2>&1; then if [ \"$had_backup\" = 1 ]; then mv -f \"$backup\" \"$target\"; else rm -f \"$target\"; fi; exit 1; fi; if [ \"$had_backup\" = 1 ]; then rm -f \"$backup\"; fi",
        "sh",
        content
      ];
    } else {
      workspaceWriteProc.command = [
        "sh",
        "-c",
        "hyprctl eval '_lkh_apply_workspaces(true)' >/dev/null 2>&1"
      ];
    }
    workspaceWriteProc.running = true;
  }

  function verifyApply() {
    const mismatches = [];
    for (const edit of _lastEdits) {
      const live = monitors.find(m => m.name === edit.name);
      if (!live) {
        mismatches.push(`${edit.name}: not found after apply`);
        continue;
      }
      if (live.disabled !== edit.disabled) {
        mismatches.push(`${edit.name}: enabled state did not apply`);
        continue;
      }
      if (!edit.disabled && live.selectedMode !== edit.selectedMode) {
        mismatches.push(`${edit.name}: mode ${edit.selectedMode} → got ${live.selectedMode}`);
      }
    }
    _pendingVerify = false;
    applyDone(mismatches.length > 0, mismatches.join("; "));
  }

  onMonitorsLoaded: {
    if (_pendingVerify) verifyApply();
  }

  Timer {
    id: refreshDebounce
    interval: 250
    repeat: false
    onTriggered: root._doRefresh()
  }

  Process {
    id: sourceCheck
    command: [
      "sh",
      "-c",
      "if [ -f \"$HOME/.config/hypr/hyprland.lua\" ]; then " +
        "echo lua; " +
        "grep -Eq 'require[(,][[:space:]]*\"monitors\"' \"$HOME/.config/hypr/hyprland.lua\" && echo yes || echo no; " +
      "else " +
        "echo conf; " +
        "grep -q 'source.*monitors\\.conf' \"$HOME/.config/hypr/hyprland.conf\" && echo yes || echo no; " +
      "fi"
    ]
    running: true
    stdout: StdioCollector {
      onStreamFinished: {
        const lines = text.trim().split("\n");
        root.configFormat = lines[0] === "lua" ? "lua" : "conf";
        root.persistenceAvailable = lines[1] === "yes";
      }
    }
    stderr: StdioCollector {
      onStreamFinished: {
        if (text.trim() !== "") console.warn("MonitorService sourceCheck:", text.trim());
      }
    }
  }

  Process {
    id: queryProc
    command: [
      "sh",
      "-c",
      "hyprctl -j monitors all; echo '@@ACTIVE@@'; hyprctl -j monitors; echo '@@WORKSPACES@@'; if [ -f \"$HOME/.config/lkasper-hyprland/workspaces.json\" ]; then echo '@@HAS@@'; cat \"$HOME/.config/lkasper-hyprland/workspaces.json\"; else echo '@@MISSING@@'; fi"
    ]
    running: false
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const sections = text.split("@@WORKSPACES@@");
          const monitorPart = sections[0];
          const workspacePart = sections.slice(1).join("@@WORKSPACES@@");
          const parts = monitorPart.split("@@ACTIVE@@");
          const raw = JSON.parse(parts[0]);
          const activeNames = JSON.parse(parts[1]).map(a => a.name);

          root.monitors = raw.map(m => ({
            id: m.id,
            name: m.name,
            description: m.description,
            width: m.width,
            height: m.height,
            x: m.x,
            y: m.y,
            selectedMode: root.findCurrentMode(m),
            scale: m.scale,
            transform: m.transform,
            disabled: !activeNames.includes(m.name),
            mirrorOf: (() => {
              if (!m.mirrorOf || m.mirrorOf === "none") return "";
              const asId = parseInt(m.mirrorOf, 10);
              if (!isNaN(asId)) return raw.find(x => x.id === asId)?.name ?? "";
              return m.mirrorOf;
            })(),
            availableModes: m.availableModes
          }));

          const workspaceLines = workspacePart.replace(/^\s*\n/, "").split("\n");
          const marker = (workspaceLines[0] ?? "").trim();
          root.workspaceFileExists = marker === "@@HAS@@";
          root.workspaceFileText = root.workspaceFileExists ? workspaceLines.slice(1).join("\n") : "";

          root.loading = false;
          root.monitorsLoaded();
        } catch (e) {
          console.error("MonitorService: JSON parse failed:", e);
          root.loading = false;
        }
      }
    }
    stderr: StdioCollector {
      onStreamFinished: {
        if (text.trim() !== "") console.warn("MonitorService queryProc:", text.trim());
      }
    }
  }

  Process {
    id: applyProc
    running: false
    stdout: StdioCollector {
      onStreamFinished: {
        const lines = text.trim().split("\n");
        const errors = lines.filter(l => l.trim() !== "" && l.trim() !== "ok");

        if (errors.length > 0) {
          root.applyDone(true, errors.join("; "));
        } else {
          root._pendingVerify = true;
          root.loading = true;
          if (!queryProc.running) queryProc.running = true;
        }
      }
    }
    stderr: StdioCollector {
      onStreamFinished: {
        if (text.trim() !== "") {
          root.applyDone(true, text.trim());
        }
      }
    }
  }

  Process {
    id: writeProc
    running: false
    stdout: StdioCollector {}
    stderr: StdioCollector {
      onStreamFinished: {
        if (text.trim() !== "")
          console.error("MonitorService: monitors.conf write failed:", text.trim());
      }
    }
  }

  Process {
    id: workspaceWriteProc
    running: false
    stdout: StdioCollector {
      waitForEnd: true
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root._workspaceCommandError = text.trim();
      }
    }
    onExited: (exitCode, exitStatus) => {
      const failed = exitCode !== 0 || exitStatus !== 0;
      if (!failed && root._workspacePersist) {
        root.workspaceFileExists = true;
        root.workspaceFileText = root._workspaceContent;
      }
      const message = failed
        ? (root._workspaceCommandError !== "" ? root._workspaceCommandError : "Unable to apply workspace assignments")
        : "";
      root.workspacesApplied(failed, message);
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (root._pendingVerify && event.name === "configreloaded") return;

      const triggers = ["monitoradded", "monitorremoved", "configreloaded"];
      if (triggers.includes(event.name)) root.refresh();
    }
  }
}

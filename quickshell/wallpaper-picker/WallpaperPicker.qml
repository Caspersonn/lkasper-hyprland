import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../theme"
import "WallpaperModel.js" as WallpaperModel

Scope {
  id: root
  property string font: "Hack Nerd Font"
  readonly property string wallpaperRoot: Quickshell.env("HOME") + "/.local/share/lkasper-hyprland/wallpapers"
  property bool isOpen: false
  property bool loading: false
  property bool switching: false
  property bool importing: false
  property bool removing: false
  property string errorText: ""
  property string switchError: ""
  property string importError: ""
  property string importStatus: ""
  property string mode: ""
  property string currentId: ""
  property string syncText: ""
  property var entries: []
  property int selectedIndex: -1
  property string pendingId: ""
  property string targetPath: ""
  property string selectedPath: ""
  property string pendingRemoveFile: ""
  property string _stdoutText: ""
  property bool _stdoutDone: false
  property bool _processExited: false
  property int _exitCode: 0
  property int _exitStatus: 0
  property string _importOut: ""
  property bool _importOutDone: false
  property bool _importExited: false
  property int _importExitCode: 0
  property int _importExitStatus: 0
  property string _removeOut: ""
  property bool _removeOutDone: false
  property bool _removeExited: false
  property int _removeExitCode: 0
  property int _removeExitStatus: 0

  readonly property string statusText: importError !== "" ? importError : (importStatus !== "" ? importStatus : syncText)
  readonly property color statusColor: importError !== "" ? Theme.error : (syncText !== "" && importStatus === "" ? Theme.warning : Theme.textMuted)

  function focusCard() {
    overlayCard.forceActiveFocus();
  }

  function resetLoadState() {
    _stdoutText = "";
    _stdoutDone = false;
    _processExited = false;
    _exitCode = 0;
    _exitStatus = 0;
  }

  function openOverlay() {
    isOpen = true;
    loading = true;
    switching = false;
    importing = false;
    removing = false;
    errorText = "";
    switchError = "";
    importError = "";
    importStatus = "";
    mode = "";
    currentId = "";
    syncText = "";
    entries = [];
    selectedIndex = -1;
    targetPath = "";
    selectedPath = "";
    pendingRemoveFile = "";
    _removeOut = "";
    _removeOutDone = false;
    _removeExited = false;
    _removeExitCode = 0;
    _removeExitStatus = 0;
    resetLoadState();
    loadProc.running = true;
    if (!retryProc.running) retryProc.running = true;
    Qt.callLater(root.focusCard);
  }

  function closeOverlay() {
    isOpen = false;
    loading = false;
  }

  function refreshEntries() {
    loading = true;
    errorText = "";
    resetLoadState();
    loadProc.running = true;
  }

  function maybeComplete() {
    if (!loading) return;
    if (_processExited && (_exitCode !== 0 || _exitStatus !== 0)) {
      finishLoad("", true);
      return;
    }
    if (_processExited && _stdoutDone) {
      finishLoad(_stdoutText, false);
    }
  }

  function finishLoad(raw, failed) {
    if (!loading) return;
    loading = false;
    if (failed) {
      errorText = "Unable to read wallpapers";
      entries = [];
      selectedIndex = -1;
      return;
    }
    var result = WallpaperModel.parseSnapshot(raw, wallpaperRoot);
    mode = result.mode || "";
    currentId = result.currentId || "";
    entries = result.entries || [];
    errorText = result.ok ? "" : (result.error || "Unable to read wallpapers");
    syncText = result.syncPending ? ((result.sync && result.sync.text) ? result.sync.text : "Wallpaper sync pending") : "";
    if (entries.length > 0) {
      var activeIndex = 0;
      for (var i = 0; i < entries.length; i++) {
        if (entries[i].isCurrent) {
          activeIndex = i;
          break;
        }
      }
      selectedIndex = activeIndex;
    } else {
      selectedIndex = -1;
    }
  }

  function moveSelection(delta) {
    if (root.switching || root.importing || root.removing || root.entries.length === 0) return;
    if (root.selectedIndex < 0) {
      root.selectedIndex = 0;
      return;
    }
    var next = root.selectedIndex + delta;
    if (next < 0 || next >= root.entries.length) return;
    root.selectedIndex = next;
    grid.positionViewAtIndex(next, GridView.Contain);
  }

  function selectEntry(entry) {
    if (root.switching || root.importing || root.removing || !entry) return;
    root.switchError = "";
    root.pendingId = entry.id;
    root.switching = true;
    switchProc.running = true;
  }

  function selectSelected() {
    if (root.importing || root.removing || root.selectedIndex < 0 || root.selectedIndex >= root.entries.length) return;
    root.selectEntry(root.entries[root.selectedIndex]);
  }

  function openFileChooser() {
    if (root.loading || root.switching || root.importing || root.removing || root.mode === "") return;
    root.importError = "";
    root.selectedPath = "";
    chooserProc.command = [
      "zenity",
      "--file-selection",
      "--title=Add wallpaper (" + root.mode + ")",
      "--file-filter=Images | *.png *.jpg *.jpeg",
      "--filename=" + Quickshell.env("HOME") + "/"
    ];
    chooserProc.running = true;
  }

  function startImport(path) {
    if (root.importing || root.switching || root.removing || root.mode === "" || path === "") return;
    root.importError = "";
    root.importStatus = "Adding to " + root.mode + " mode…";
    root.targetPath = path;
    root._importOut = "";
    root._importOutDone = false;
    root._importExited = false;
    root._importExitCode = 0;
    root._importExitStatus = 0;
    root.importing = true;
    importProc.running = true;
  }

  function maybeImportComplete() {
    if (!importing) return;
    if (!_importExited || !_importOutDone) return;
    importing = false;
    var result = WallpaperModel.parseImportResult(_importOut);
    if (_importExitCode !== 0 || _importExitStatus !== 0 || result.status === "error" || !result.ok) {
      importStatus = "";
      importError = result.message !== "" ? result.message : "Unable to add wallpaper";
      return;
    }
    importError = "";
    if (result.pending) {
      importStatus = "Added " + result.target + " (sync pending)";
      syncText = result.message !== "" ? result.message : "Wallpaper sync pending";
    } else {
      importStatus = "Added " + result.target;
      syncText = "";
    }
    refreshEntries();
  }

  function deleteSelected() {
    if (root.loading || root.switching || root.importing || root.removing) return;
    if (root.mode === "" || root.selectedIndex < 0 || root.selectedIndex >= root.entries.length) return;
    var entry = root.entries[root.selectedIndex];
    if (!entry) return;
    if (entry.isCurrent) {
      root.importStatus = "";
      root.importError = "Cannot delete the active wallpaper; select another first";
      return;
    }
    root.importError = "";
    root.importStatus = "Deleting " + entry.filename + "…";
    root.pendingRemoveFile = entry.filename;
    root._removeOut = "";
    root._removeOutDone = false;
    root._removeExited = false;
    root._removeExitCode = 0;
    root._removeExitStatus = 0;
    root.removing = true;
    removeProc.running = true;
  }

  function maybeRemoveComplete() {
    if (!removing) return;
    if (!_removeExited || !_removeOutDone) return;
    removing = false;
    var result = WallpaperModel.parseImportResult(_removeOut);
    if (_removeExitCode !== 0 || _removeExitStatus !== 0 || result.status === "error" || !result.ok) {
      importStatus = "";
      importError = result.message !== "" ? result.message : "Unable to delete wallpaper";
      return;
    }
    importError = "";
    if (result.pending) {
      importStatus = "Deleted " + result.target + " (sync pending)";
      syncText = result.target + " sync pending";
    } else {
      importStatus = "Deleted " + result.target;
      syncText = "";
    }
    refreshEntries();
  }

  function handleRetry(raw) {
    var result = WallpaperModel.parseImportResult(raw);
    if (result.pending) {
      syncText = result.message !== "" ? result.message : "Wallpaper sync pending";
    } else if (result.ok && result.target !== "" && result.target !== "none") {
      importStatus = "Synced " + result.target;
      syncText = "";
    }
  }

  IpcHandler {
    target: "wallpapers"

    function toggle(): void {
      if (root.isOpen) root.closeOverlay();
      else root.openOverlay();
    }
  }

  Process {
    id: loadProc
    command: [
      "sh",
      "-c",
      "printf 'STATE\\n'; cat \"$HOME/.config/lkasper-hyprland/state\" 2>/dev/null || true; printf '\\nFILES\\n'; for mode in light dark; do for path in \"$HOME/.local/share/lkasper-hyprland/wallpapers/$mode\"/*; do [ -f \"$path\" ] || continue; printf '%s/%s\\n' \"$mode\" \"${path##*/}\"; done; done; printf '\\nSTATUS\\n'; cat \"$HOME/.local/share/lkasper-hyprland/wallpaper-sync.status\" 2>/dev/null || true"
    ]
    running: false

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root._stdoutText = text;
        root._stdoutDone = true;
        root.maybeComplete();
      }
    }

    onExited: (exitCode, exitStatus) => {
      root._exitCode = exitCode;
      root._exitStatus = exitStatus;
      root._processExited = true;
      root.maybeComplete();
    }
  }

  Process {
    id: switchProc
    command: ["sh", "-c", "theme-switch \"$1\"", "theme-switch", root.pendingId]
    running: false

    onExited: (exitCode, exitStatus) => {
      root.switching = false;
      if (exitCode === 0 && exitStatus === 0) {
        root.closeOverlay();
      } else {
        root.switchError = "Unable to switch wallpaper";
      }
    }
  }

  Process {
    id: chooserProc
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.selectedPath = text.trim()
    }
    onExited: (exitCode, exitStatus) => {
      if (exitCode === 0 && exitStatus === 0 && root.selectedPath !== "") {
        root.startImport(root.selectedPath);
      }
      root.selectedPath = "";
    }
  }

  Process {
    id: importProc
    command: ["sh", "-c", "exec wallpaper-add \"$1\" \"$2\" 2>&1", "wallpaper-add", root.mode, root.targetPath]
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root._importOut = text;
        root._importOutDone = true;
        root.maybeImportComplete();
      }
    }
    onExited: (exitCode, exitStatus) => {
      root._importExitCode = exitCode;
      root._importExitStatus = exitStatus;
      root._importExited = true;
      root.maybeImportComplete();
    }
  }

  Process {
    id: removeProc
    command: ["sh", "-c", "exec wallpaper-remove \"$1\" \"$2\" 2>&1", "wallpaper-remove", root.mode, root.pendingRemoveFile]
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root._removeOut = text;
        root._removeOutDone = true;
        root.maybeRemoveComplete();
      }
    }
    onExited: (exitCode, exitStatus) => {
      root._removeExitCode = exitCode;
      root._removeExitStatus = exitStatus;
      root._removeExited = true;
      root.maybeRemoveComplete();
    }
  }

  Process {
    id: retryProc
    command: ["sh", "-c", "exec wallpaper-add --retry 2>&1"]
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.handleRetry(text)
    }
  }

  PanelWindow {
    id: overlay
    visible: root.isOpen
    focusable: true
    color: Theme.overlay

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-wallpaper-picker"

    exclusionMode: ExclusionMode.Ignore

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.closeOverlay()
    }

    Rectangle {
      id: overlayCard
      anchors.centerIn: parent
      width: 900
      height: 620
      radius: 16
      color: Theme.background
      border.color: Theme.border
      border.width: 1
      focus: true

      Keys.onEscapePressed: root.closeOverlay()

      Keys.onPressed: event => {
        if (event.key === Qt.Key_Left) {
          event.accepted = true;
          root.moveSelection(-1);
        } else if (event.key === Qt.Key_Right) {
          event.accepted = true;
          root.moveSelection(1);
        } else if (event.key === Qt.Key_Up) {
          event.accepted = true;
          root.moveSelection(-3);
        } else if (event.key === Qt.Key_Down) {
          event.accepted = true;
          root.moveSelection(3);
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          event.accepted = true;
          root.selectSelected();
        }
      }

      onVisibleChanged: if (visible) Qt.callLater(root.focusCard)

      MouseArea {
        anchors.fill: parent
        onClicked: event => event.accepted = true
      }

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        RowLayout {
          Layout.fillWidth: true
          spacing: 10

          Text {
            text: "󰸉  Wallpapers"
            color: Theme.accent
            font.pixelSize: 14
            font.bold: true
            font.family: root.font
          }

          Rectangle {
            id: addButton
            Layout.alignment: Qt.AlignVCenter
            width: addLabel.implicitWidth + 22
            height: 28
            radius: 6
            color: addArea.containsMouse && !root.importing && !root.switching && !root.loading && !root.removing ? Theme.surfaceHover : Theme.surface
            border.color: root.importing || root.removing ? Theme.border : Theme.accentMuted
            border.width: 1
            opacity: root.importing || root.switching || root.loading || root.removing ? 0.5 : 1.0

            Text {
              id: addLabel
              anchors.centerIn: parent
              text: root.importing ? "Adding…" : "+ Add"
              color: Theme.text
              font.pixelSize: 11
              font.family: root.font
            }

            MouseArea {
              id: addArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.openFileChooser()
            }
          }

          Rectangle {
            id: deleteButton
            Layout.alignment: Qt.AlignVCenter
            width: deleteLabel.implicitWidth + 22
            height: 28
            radius: 6
            readonly property bool unavailable: root.loading || root.switching || root.importing || root.removing || root.selectedIndex < 0 || root.entries.length === 0
            color: deleteArea.containsMouse && !deleteButton.unavailable ? Theme.surfaceHover : Theme.surface
            border.color: deleteButton.unavailable ? Theme.border : Theme.error
            border.width: 1
            opacity: deleteButton.unavailable ? 0.5 : 1.0

            Text {
              id: deleteLabel
              anchors.centerIn: parent
              text: root.removing ? "Deleting…" : "Delete"
              color: root.removing || root.importing || root.switching || root.loading ? Theme.textMuted : Theme.text
              font.pixelSize: 11
              font.family: root.font
            }

            MouseArea {
              id: deleteArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.deleteSelected()
            }
          }

          Item {
            Layout.fillWidth: true
          }

          Text {
            visible: !root.loading && root.mode !== ""
            text: root.mode + " mode"
            color: Theme.textMuted
            font.pixelSize: 12
            font.family: root.font
          }

          Text {
            visible: !root.loading && root.errorText === "" && root.entries.length > 0
            text: root.entries.length + " wallpaper" + (root.entries.length !== 1 ? "s" : "")
            color: Theme.textMuted
            font.pixelSize: 12
            font.family: root.font
          }
        }

        Text {
          Layout.fillWidth: true
          visible: root.statusText !== ""
          text: root.statusText
          color: root.statusColor
          font.pixelSize: 11
          font.family: root.font
          elide: Text.ElideRight
        }

        Item {
          Layout.fillWidth: true
          Layout.fillHeight: true

          GridView {
            id: grid
            anchors.fill: parent
            visible: !root.loading && root.errorText === "" && root.entries.length > 0
            clip: true
            model: root.entries
            cellWidth: Math.floor(width / 3)
            cellHeight: 214
            currentIndex: root.selectedIndex
            boundsBehavior: Flickable.StopAtBounds

            ScrollBar.vertical: ScrollBar {
              id: verticalScrollBar
              policy: ScrollBar.AsNeeded
              width: 8

              contentItem: Rectangle {
                implicitWidth: 6
                implicitHeight: 100
                radius: 3
                color: verticalScrollBar.pressed ? Theme.accent : Theme.accentMuted
              }

              background: Rectangle {
                implicitWidth: 8
                radius: 4
                color: Theme.surface
              }
            }

            delegate: Rectangle {
              id: tile
              required property var modelData
              required property int index

              width: grid.cellWidth - 14
              height: grid.cellHeight - 14
              radius: 12
              color: tile.index === root.selectedIndex ? Theme.surfaceSelected : Theme.surface
              border.width: 1
              border.color: tile.modelData.isCurrent ? Theme.accent : (tile.index === root.selectedIndex ? Theme.borderStrong : Theme.border)

              ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6

                Rectangle {
                  Layout.fillWidth: true
                  Layout.preferredHeight: 144
                  radius: 8
                  color: Theme.surfaceRaised
                  clip: true

                  Image {
                    anchors.fill: parent
                    source: "file://" + tile.modelData.path
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 320
                    sourceSize.height: 180
                  }
                }

                RowLayout {
                  Layout.fillWidth: true
                  spacing: 6

                  Text {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    text: tile.modelData.name
                    color: tile.index === root.selectedIndex ? Theme.text : Theme.textSecondary
                    font.pixelSize: 13
                    font.bold: tile.index === root.selectedIndex
                    font.family: root.font
                    elide: Text.ElideRight
                  }

                  Rectangle {
                    visible: tile.modelData.isCurrent
                    Layout.alignment: Qt.AlignVCenter
                    width: currentLabel.implicitWidth + 10
                    height: 18
                    radius: 4
                    color: Theme.accentMuted

                    Text {
                      id: currentLabel
                      anchors.centerIn: parent
                      text: "current"
                      color: Theme.accent
                      font.pixelSize: 9
                      font.bold: true
                      font.family: root.font
                    }
                  }
                }
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                onEntered: {
                  if (!root.switching && !root.importing && !root.removing) root.selectedIndex = tile.index;
                }

                onClicked: {
                  if (root.switching || root.importing || root.removing) return;
                  root.selectedIndex = tile.index;
                  root.selectEntry(tile.modelData);
                }
              }
            }
          }

          Text {
            anchors.centerIn: parent
            width: parent.width - 32
            visible: root.loading || root.errorText !== "" || (!root.loading && root.entries.length === 0)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.loading ? "Loading wallpapers…" : root.errorText !== "" ? root.errorText : ("No " + (root.mode !== "" ? root.mode + " " : "") + "wallpapers found")
            color: root.errorText !== "" ? Theme.error : Theme.textMuted
            font.pixelSize: 13
            font.family: root.font
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: 16

          Row {
            spacing: 4

            Rectangle {
              width: hintArrows.width + 8
              height: 18
              radius: 4
              color: Theme.surface

              Text {
                id: hintArrows
                anchors.centerIn: parent
                text: "←→↑↓"
                color: Theme.textMuted
                font.pixelSize: 10
                font.family: root.font
              }
            }

            Text {
              text: "navigate"
              color: Theme.textMuted
              font.pixelSize: 10
              font.family: root.font
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          Row {
            spacing: 4

            Rectangle {
              width: hintEnter.width + 8
              height: 18
              radius: 4
              color: Theme.surface

              Text {
                id: hintEnter
                anchors.centerIn: parent
                text: "⏎"
                color: Theme.textMuted
                font.pixelSize: 10
                font.family: root.font
              }
            }

            Text {
              text: root.switching ? "switching…" : "select"
              color: Theme.textMuted
              font.pixelSize: 10
              font.family: root.font
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          Row {
            spacing: 4

            Rectangle {
              width: hintEsc.width + 8
              height: 18
              radius: 4
              color: Theme.surface

              Text {
                id: hintEsc
                anchors.centerIn: parent
                text: "esc"
                color: Theme.textMuted
                font.pixelSize: 10
                font.family: root.font
              }
            }

            Text {
              text: "close"
              color: Theme.textMuted
              font.pixelSize: 10
              font.family: root.font
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          Item {
            Layout.fillWidth: true
          }
        }
      }
    }
  }
}

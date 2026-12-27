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
  property string errorText: ""
  property string switchError: ""
  property string mode: ""
  property string currentPair: ""
  property var entries: []
  property int selectedIndex: -1
  property string pendingPair: ""
  property string _stdoutText: ""
  property bool _stdoutDone: false
  property bool _processExited: false
  property int _exitCode: 0
  property int _exitStatus: 0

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
    errorText = "";
    switchError = "";
    mode = "";
    currentPair = "";
    entries = [];
    selectedIndex = -1;
    resetLoadState();
    loadProc.running = true;
    Qt.callLater(root.focusCard);
  }

  function closeOverlay() {
    isOpen = false;
    loading = false;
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
    currentPair = result.currentPair || "";
    entries = result.entries || [];
    errorText = result.ok ? "" : (result.error || "Unable to read wallpapers");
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
    if (root.switching || root.entries.length === 0) return;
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
    if (root.switching || !entry) return;
    root.switchError = "";
    root.pendingPair = entry.slug;
    root.switching = true;
    switchProc.running = true;
  }

  function selectSelected() {
    if (root.selectedIndex < 0 || root.selectedIndex >= root.entries.length) return;
    root.selectEntry(root.entries[root.selectedIndex]);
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
      "printf 'STATE\\n'; cat \"$HOME/.config/lkasper-hyprland/state\" 2>/dev/null || true; printf '\\nPAIRS\\n'; cat \"$HOME/.local/share/lkasper-hyprland/pairs.json\" 2>/dev/null || true; printf '\\nFILES\\n'; for mode in light dark; do for path in \"$HOME/.local/share/lkasper-hyprland/wallpapers/$mode\"/*; do [ -f \"$path\" ] || continue; printf '%s/%s\\n' \"$mode\" \"${path##*/}\"; done; done"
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
    command: ["sh", "-c", "theme-switch \"$1\"", "theme-switch", root.pendingPair]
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
          visible: root.switchError !== ""
          text: root.switchError
          color: Theme.error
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
                  if (!root.switching) root.selectedIndex = tile.index;
                }

                onClicked: {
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

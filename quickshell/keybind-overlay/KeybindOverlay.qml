import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../theme"
import "KeybindModel.js" as KeybindModel

Scope {
  id: root
  property string font: "Hack Nerd Font"
  property bool isOpen: false
  property bool loading: false
  property string errorText: ""
  property var columns: []
  property int bindCount: 0
  property int rowCount: 0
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
    errorText = "";
    columns = [];
    bindCount = 0;
    rowCount = 0;
    resetLoadState();
    bindsProc.running = true;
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

  function finishLoad(text, failed) {
    if (!loading) return;
    loading = false;
    var result = failed ? null : KeybindModel.parseHyprctlBinds(text);
    if (failed || !result || !result.ok) {
      errorText = result && result.error ? result.error : "Unable to read Hyprland keybinds";
      columns = [];
      bindCount = 0;
      rowCount = 0;
      return;
    }
    errorText = "";
    columns = result.columns;
    bindCount = result.bindCount;
    rowCount = result.rowCount;
  }

  IpcHandler {
    target: "shortcuts"

    function toggle(): void {
      if (root.isOpen) root.closeOverlay();
      else root.openOverlay();
    }
  }

  Process {
    id: bindsProc
    command: ["sh", "-c", "hyprctl binds -j"]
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

  PanelWindow {
    id: overlay
    visible: root.isOpen
    focusable: true
    color: Theme.overlay

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "quickshell-keybind-overlay"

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
      width: 960
      height: 640
      radius: 16
      color: Theme.background
      border.color: Theme.border
      border.width: 1
      focus: true

      Keys.onEscapePressed: root.closeOverlay()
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
            text: "󰌌  Keyboard Shortcuts"
            color: Theme.accent
            font.pixelSize: 14
            font.bold: true
            font.family: root.font
          }

          Item {
            Layout.fillWidth: true
          }

          Text {
            visible: !root.loading && root.errorText === "" && root.bindCount > 0
            text: root.bindCount + " binds"
            color: Theme.textMuted
            font.pixelSize: 12
            font.family: root.font
          }
        }

        Item {
          Layout.fillWidth: true
          Layout.fillHeight: true

          Flickable {
            id: scroller
            anchors.fill: parent
            visible: !root.loading && root.errorText === "" && root.columns.length > 0
            clip: true
            contentWidth: width
            contentHeight: Math.max(height, contentRow.implicitHeight)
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

            RowLayout {
              id: contentRow
              width: scroller.width - 14
              spacing: 20

              Repeater {
                id: columnsRepeater
                model: root.columns

                delegate: ColumnLayout {
                  id: columnLayout
                  required property var modelData
                  Layout.fillWidth: true
                  Layout.alignment: Qt.AlignTop
                  spacing: 14

                  Repeater {
                    id: groupsRepeater
                    model: columnLayout.modelData.groups

                    delegate: ColumnLayout {
                      id: groupLayout
                      required property var modelData
                      Layout.fillWidth: true
                      spacing: 4

                      Text {
                        Layout.fillWidth: true
                        text: groupLayout.modelData.name
                        color: Theme.accent
                        font.pixelSize: 12
                        font.bold: true
                        font.family: root.font
                        elide: Text.ElideRight
                      }

                      Repeater {
                        id: rowsRepeater
                        model: groupLayout.modelData.rows

                        delegate: RowLayout {
                          id: bindRow
                          required property var modelData
                          Layout.fillWidth: true
                          spacing: 8

                          Text {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.alignment: Qt.AlignVCenter
                            text: bindRow.modelData.label
                            color: Theme.textSecondary
                            font.pixelSize: 12
                            font.family: root.font
                            elide: Text.ElideRight
                            wrapMode: Text.NoWrap
                          }

                          Row {
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            spacing: 4

                            Repeater {
                              model: bindRow.modelData.chips

                              delegate: Rectangle {
                                id: chipRect
                                required property string modelData
                                width: chipLabel.implicitWidth + 12
                                height: 22
                                radius: 4
                                color: Theme.surface
                                border.color: Theme.border
                                border.width: 1

                                Text {
                                  id: chipLabel
                                  anchors.centerIn: parent
                                  text: chipRect.modelData
                                  color: Theme.text
                                  font.pixelSize: 10
                                  font.bold: true
                                  font.family: root.font
                                }
                              }
                            }

                            Rectangle {
                              width: keyLabel.implicitWidth + 12
                              height: 22
                              radius: 4
                              color: Theme.surfaceSelected
                              border.color: Theme.border
                              border.width: 1

                              Text {
                                id: keyLabel
                                anchors.centerIn: parent
                                text: bindRow.modelData.key
                                color: Theme.text
                                font.pixelSize: 10
                                font.bold: true
                                font.family: root.font
                              }
                            }
                          }
                        }
                      }
                    }
                  }
                }
              }
            }
          }

          Text {
            anchors.centerIn: parent
            width: parent.width - 32
            visible: root.loading || root.errorText !== "" || (!root.loading && root.columns.length === 0)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.loading ? "Loading keybinds…" : root.errorText !== "" ? root.errorText : "No Hyprland keybinds found"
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
              width: hintScroll.width + 8
              height: 18
              radius: 4
              color: Theme.surface

              Text {
                id: hintScroll
                anchors.centerIn: parent
                text: "↕"
                color: Theme.textMuted
                font.pixelSize: 10
                font.family: root.font
              }
            }

            Text {
              text: "scroll"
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

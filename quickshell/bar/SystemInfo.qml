pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import Quickshell.Bluetooth


Singleton {
  id: root

  property string cpuUsage: "0%"
  property string memoryUsage: "0%"
  property string networkInfo: "Disconnected"
  property string networkType: "disconnected"
  property string bluStatus: "Disabled"
  property string bluDevicesAmount: "0"
  property string bluDevices: ""
  property int batteryLevelRaw: 0
  property string batteryLevel: "0%"
  property string batteryIcon: "󰂎"
  property bool batteryCharging: false
  property bool hasBattery: true
  property string temperature: "0°C"

  Process {
    id: cpuProc
    command: ["sh", "-c", "top -bn1 | grep 'Cpu(s)' | sed 's/.*, *\\([0-9.]*\\)%* id.*/\\1/' | awk '{print 100 - $1\"%\"}'"]
    running: true

    stdout: StdioCollector {
      onStreamFinished: {
        root.cpuUsage = text.trim()
      }
    }
  }

  Process {
    id: memProc
    command: ["sh", "-c", "free | grep Mem | awk '{printf \"%.1f%%\", ($3/$2) * 100.0}'"]
    running: true

    stdout: StdioCollector {
      onStreamFinished: {
        root.memoryUsage = text.trim()
      }
    }
  }

  Process {
    id: netProc
    command: ["sh", "-c", "eth=$(nmcli -t -f type,state dev 2>/dev/null | grep '^ethernet:connected'); if [ -n \"$eth\" ]; then echo 'ethernet:Ethernet'; else wifi=$(nmcli -t -f active,ssid dev wifi 2>/dev/null | grep '^yes' | cut -d: -f2); if [ -n \"$wifi\" ]; then echo \"wifi:$wifi\"; else echo 'disconnected:'; fi; fi"]
    running: true

    stdout: StdioCollector {
      onStreamFinished: {
        const result = text.trim()
        const colonIdx = result.indexOf(':')
        const type = result.substring(0, colonIdx)
        const info = result.substring(colonIdx + 1)
        root.networkType = type
        root.networkInfo = info || "Disconnected"
      }
    }
  }

  Process {
    id: bluProc
    command: [ "sh", "-c", "if bluetoothctl show 2>/dev/null | grep -q 'Powered: yes'; then echo Enabled; bluetoothctl devices Connected 2>/dev/null | grep -c '^Device'; bluetoothctl devices Connected 2>/dev/null | grep '^Device' | cut -d' ' -f3-; else echo Disabled; fi" ]
    running: true

    stdout: StdioCollector {
      onStreamFinished: {
        const lines = this.text.trim().split("\n")
        root.bluStatus = lines[0]
        root.bluDevicesAmount = parseInt(lines[1]) || 0
        if (root.bluDevicesAmount > 0)
          root.bluDevices = lines.slice(2).join("\n")
        else
          root.bluDevices = ""
      }
    }
  }

  Process {
    id: batteryProc
    command: ["sh", "-c", "if ls /sys/class/power_supply/BAT* >/dev/null 2>&1; then printf 'BATTERY\\n%s\\n%s' \"$(cat /sys/class/power_supply/BAT*/capacity 2>/dev/null || echo '0')\" \"$(cat /sys/class/power_supply/BAT*/status 2>/dev/null || echo 'Discharging')\"; else printf 'AC\\n'; fi"]
    running: true

    stdout: StdioCollector {
      onStreamFinished: {
        const lines = text.trim().split("\n")
        if (lines[0] === "AC") {
          root.hasBattery = false
          root.batteryLevelRaw = 0
          root.batteryLevel = "AC"
          root.batteryIcon = "󱐥"
          root.batteryCharging = false
          return
        }

        root.hasBattery = true
        const level = parseInt(lines[1]) || 0
        const status = (lines[2] || "Discharging").trim()

        root.batteryLevelRaw = level
        root.batteryLevel = level + "%"
        root.batteryCharging = status === "Charging"

        if (root.batteryCharging) root.batteryIcon = ""
        else if (level >= 90) root.batteryIcon = "󰁹"
        else if (level >= 80) root.batteryIcon = "󰂂"
        else if (level >= 70) root.batteryIcon = "󰂁"
        else if (level >= 60) root.batteryIcon = "󰂀"
        else if (level >= 50) root.batteryIcon = "󰁿"
        else if (level >= 40) root.batteryIcon = "󰁾"
        else if (level >= 30) root.batteryIcon = "󰁽"
        else if (level >= 20) root.batteryIcon = "󰁼"
        else if (level >= 10) root.batteryIcon = "󰁻"
        else root.batteryIcon = "󰁺"
      }
    }
  }

  Process {
    id: tempProc
    command: ["sh", "-c", "sensors 2>/dev/null | grep -E 'Package id 0|Tctl' | head -1 | awk '{print $2}' | sed 's/+//' || echo 'N/A'"]
    running: true

    stdout: StdioCollector {
      onStreamFinished: {
        root.temperature = text.trim() || "N/A"
      }
    }
  }

  Timer {
    interval: 2000
    running: true
    repeat: true
    onTriggered: {
      cpuProc.running = true
      memProc.running = true
      netProc.running = true
      bluProc.running = true
      batteryProc.running = true
      tempProc.running = true
    }
  }
}

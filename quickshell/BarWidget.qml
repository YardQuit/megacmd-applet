// BarWidget.qml: MEGA applet for QuickShell bars.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import "megacmd/qml"

// A cloud icon in the bar showing MEGAcmd's overall state, with a popup to
// pause, resume, add and remove syncs and backups (see MegaPanel). Left click
// opens and closes the popup, right click pauses or resumes all syncing,
// middle click refreshes.
//
// The bar may set `theme` (colours, fonts and sizes; see `style` for the
// names read and their defaults) and `barWindow` (the bar's window), and the
// settings below. Every bar's applet shows the one shared state, MegaState.
// The core is reached through the `megacmd` link beside this file.
Item {
  id: root

  property var theme: null
  property var barWindow: null

  // How often to check MEGAcmd, in seconds, while no popup is open.
  property int refreshIntervalSec: 60
  // The MEGA folders suggested as parents when adding a sync or a backup.
  property string syncFolder: "/"
  property string backupFolder: "/Backups"
  // The command, taking a program and its arguments, that the guided dialogs
  // open in; empty lets the core find a terminal.
  property string terminal: ""
  // The folder holding MEGAcmd's mega-* commands, searched before the PATH;
  // empty uses the PATH alone.
  property string megacmdDir: ""

  property bool open: false

  // The theme's values with a default for each one it leaves out. The state
  // colours red, orange, yellow, green and blue fall back to the urgent and
  // accent colours.
  readonly property var style: {
    var t = theme || ({})
    function pick(name, fallback) {
      var value = t[name]
      return value === undefined || value === null || value === "" ? fallback : value
    }
    var fontSize = pick("fontSize", 13)
    var font = pick("font", "monospace")
    var accent = pick("accent", "#4a90d9")
    var urgent = pick("urgent", "#e05a50")
    return {
      background: pick("background", "#1c1c1c"),
      surface: pick("surface", "#2e2e2e"),
      foreground: pick("foreground", "#dddddd"),
      muted: pick("muted", "#8c8c8c"),
      accent: accent,
      urgent: urgent,
      line: pick("line", "#5a5a5a"),
      red: pick("red", urgent),
      orange: pick("orange", urgent),
      yellow: pick("yellow", accent),
      green: pick("green", accent),
      blue: pick("blue", accent),
      font: font,
      fontSize: fontSize,
      fontSizeSmall: pick("fontSizeSmall", fontSize - 2),
      fontSizeHeading: pick("fontSizeHeading", fontSize + 2),
      fontSizeTitle: pick("fontSizeTitle", fontSize + 7),
      barFont: pick("barFont", font),
      barFontSize: pick("barFontSize", fontSize),
      barHeight: pick("barHeight", 30)
    }
  }

  readonly property var settings: ({
    refreshIntervalSec: refreshIntervalSec,
    syncFolder: syncFolder,
    backupFolder: backupFolder,
    terminal: terminal,
    megacmdDir: megacmdDir
  })

  implicitWidth: icon.implicitWidth + 4
  implicitHeight: Math.min(style.barHeight, icon.implicitHeight + 4)

  onSettingsChanged: MegaState.configure(settings)
  onOpenChanged: MegaState.setPanelOpen(root, open)
  Component.onCompleted: MegaState.configure(settings)
  Component.onDestruction: MegaState.setPanelOpen(root, false)

  MegaIcon {
    id: icon
    anchors.centerIn: parent
    size: root.style.barFontSize + 2
    kind: MegaState.kind
    color: root.open || area.containsMouse ? root.style.accent : root.style.foreground
    badgeColor: root.style[MegaState.badgeColour] || root.style.foreground
    ringColor: root.style.background
    fontFamily: root.style.barFont
  }

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    onClicked: function(mouse) {
      if (mouse.button === Qt.RightButton) MegaState.toggleAll()
      else if (mouse.button === Qt.MiddleButton) MegaState.refresh()
      else root.open = !root.open
    }
  }

  LazyLoader {
    active: root.open

    MegaPopup {
      anchorItem: root
      style: root.style
      maxHeight: root.barWindow && root.barWindow.screen
                 ? root.barWindow.screen.height - root.style.barHeight - 40 : 620
      onDismissed: root.open = false
    }
  }
}

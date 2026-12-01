// MegaPopup.qml: the MEGA panel in a popup under the bar's icon.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell

// A popup holding the MEGA panel in a thin accent frame, below `anchorItem`
// with its right edge under the item's, kept on the screen. It takes the
// keyboard while open; a click outside it, Escape or an action that leaves
// the panel emits dismissed, and its owner closes it. Make it with a
// LazyLoader that is active while it is open.
PopupWindow {
  id: popup

  required property Item anchorItem
  // The bar applet's colours, fonts and sizes (see BarWidget.style).
  required property var style
  // The tallest the popup may be, in pixels.
  property real maxHeight: 620

  signal dismissed

  anchor.item: anchorItem
  anchor.edges: Edges.Bottom | Edges.Right
  anchor.gravity: Edges.Bottom | Edges.Left
  grabFocus: true
  visible: true
  color: style.background
  implicitWidth: panel.implicitWidth + 2
  implicitHeight: Math.min(maxHeight, panel.implicitHeight + 2)

  onVisibleChanged: if (!visible) dismissed()

  Rectangle {
    anchors.fill: parent
    color: "transparent"
    border.width: 1
    border.color: popup.style.accent
    z: 1
  }

  MegaPanel {
    id: panel
    anchors.fill: parent
    anchors.margins: 1
    focus: true
    mega: MegaState
    style: popup.style
    onCloseRequested: popup.dismissed()
    Component.onCompleted: Qt.callLater(forceActiveFocus)
  }
}

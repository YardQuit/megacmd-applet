// IconButton.qml: a glyph that acts as a button, with a tooltip.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls

// Draws `glyph` in `tint`, in `hoverColour` under the mouse, and emits
// clicked when it is clicked; `tip` shows after a moment of hovering.
Text {
  id: button

  // The bar applet's colours, fonts and sizes (see BarWidget.style).
  required property var style
  property string glyph: ""
  property string tip: ""
  property color tint: style.foreground
  property color hoverColour: style.accent

  signal clicked

  textFormat: Text.PlainText
  text: glyph
  color: area.containsMouse ? hoverColour : tint
  font.family: style.font
  font.pixelSize: style.fontSize + 3
  leftPadding: 4
  rightPadding: 4
  verticalAlignment: Text.AlignVCenter

  ToolTip.visible: area.containsMouse && tip !== ""
  ToolTip.text: tip
  ToolTip.delay: 600

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: button.clicked()
  }
}

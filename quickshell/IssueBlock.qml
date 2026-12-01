// IssueBlock.qml: a file that is not syncing, with ways to put it right.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls

// One entry of the core's `issues` list: the file's name, its sync, what is
// wrong and a button for each action the core offers, which runs through
// `mega` (a MegaService) and explains itself in a tooltip.
Column {
  id: block

  required property var issue
  required property var mega
  // The bar applet's colours, fonts and sizes (see BarWidget.style).
  required property var style
  readonly property var details: [String(issue.text || "")].concat(issue.lines || [])
                                 .filter(function(t) { return t !== "" })

  width: parent ? parent.width : 0
  spacing: 2

  Text {
    width: parent.width
    textFormat: Text.PlainText
    text: String(block.issue.title || "")
    color: block.style.foreground
    font.family: block.style.font
    font.pixelSize: block.style.fontSize
    elide: Text.ElideMiddle
  }

  Text {
    width: parent.width
    textFormat: Text.PlainText
    text: String(block.issue.syncTitle || "")
    color: block.style.muted
    font.family: block.style.font
    font.pixelSize: block.style.fontSizeSmall
    elide: Text.ElideMiddle
  }

  Repeater {
    model: block.details

    Text {
      required property string modelData
      width: block.width
      textFormat: Text.PlainText
      text: modelData
      color: block.style.muted
      font.family: block.style.font
      font.pixelSize: block.style.fontSizeSmall
      wrapMode: Text.Wrap
    }
  }

  Flow {
    width: parent.width
    topPadding: 4
    spacing: 6

    Repeater {
      model: block.issue.actions || []

      Rectangle {
        id: button

        required property var modelData

        width: Math.min(label.implicitWidth + 16, parent.width)
        height: label.implicitHeight + 6
        color: area.containsMouse ? block.style.surface : "transparent"
        border.width: 1
        border.color: area.containsMouse ? block.style.accent : block.style.line
        ToolTip.visible: area.containsMouse && ToolTip.text !== ""
        ToolTip.text: String(modelData.hint || "")
        ToolTip.delay: 600

        Text {
          id: label
          anchors.centerIn: parent
          width: Math.min(implicitWidth, parent.width - 16)
          textFormat: Text.PlainText
          text: String(button.modelData.label || "")
          color: block.style.foreground
          font.family: block.style.font
          font.pixelSize: block.style.fontSizeSmall
          elide: Text.ElideRight
        }

        MouseArea {
          id: area
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: block.mega.runIssueAction(button.modelData.args)
        }
      }
    }
  }
}

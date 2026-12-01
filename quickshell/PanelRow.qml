// PanelRow.qml: one row of the MEGA panel, an action or a sync or backup.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import "megacmd/qml"
import "megacmd/qml/Glyphs.js" as Glyphs

// A row of `panel` (a MegaPanel) for the keyboard target `target` (see
// PanelNavigator): an icon, a title and a smaller line below it. A row with
// an `itemKey` is a sync or a backup and has buttons for its actions: the
// toggle while `toggleGlyph` is set, the backup's settings, its folder and
// removal, which asks twice. Any other row runs its action when clicked.
Rectangle {
  id: row

  required property var panel
  required property string target
  // The sync's or backup's key (see the core's view), or "" for an action.
  property string itemKey: ""
  // A sync's state, drawn as a cloud with its badge; when "", `glyph` shows.
  property string iconKind: ""
  // The colour name (see BarWidget.style) of the badge or glyph.
  property string iconColour: ""
  property string glyph: ""
  property string title: ""
  property string meta: ""
  property string toggleGlyph: ""
  property string toggleTip: ""

  readonly property var style: panel.style
  readonly property bool hasCursor: panel.nav.hasCursor(target)
  readonly property bool armed: itemKey !== "" && panel.nav.pendingRemove === itemKey
  readonly property color iconTint: style[iconColour] || style.foreground

  width: parent ? parent.width : 0
  implicitHeight: content.implicitHeight + 10
  color: hasCursor ? style.surface : "transparent"
  border.width: hasCursor ? 1 : 0
  border.color: style.accent

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: row.itemKey === "" ? Qt.PointingHandCursor : Qt.ArrowCursor
    onEntered: row.panel.nav.setCursor(row.target)
    onClicked: if (row.itemKey === "") row.panel.nav.activate(row.target)
  }

  RowLayout {
    id: content
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: 8
    anchors.rightMargin: 4
    spacing: 8

    MegaIcon {
      visible: row.iconKind !== ""
      size: row.style.fontSize + 5
      kind: row.iconKind
      color: row.style.foreground
      badgeColor: row.iconTint
      ringColor: row.hasCursor ? row.style.surface : row.style.background
      fontFamily: row.style.font
      Layout.alignment: Qt.AlignVCenter
    }

    Text {
      visible: row.iconKind === ""
      textFormat: Text.PlainText
      text: row.glyph
      color: row.iconColour !== "" ? row.iconTint : row.style.foreground
      font.family: row.style.font
      font.pixelSize: row.style.fontSize + 5
      Layout.alignment: Qt.AlignVCenter
    }

    ColumnLayout {
      Layout.fillWidth: true
      spacing: 1

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: row.title
        color: row.style.foreground
        font.family: row.style.font
        font.pixelSize: row.style.fontSize
        font.bold: row.hasCursor
        elide: row.itemKey !== "" ? Text.ElideMiddle : Text.ElideRight
      }

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        visible: text !== ""
        text: row.armed ? "Press remove again to stop it (files stay where they are)" : row.meta
        color: row.armed ? row.style.urgent : row.style.muted
        font.family: row.style.font
        font.pixelSize: row.style.fontSizeSmall
        elide: Text.ElideRight
      }
    }

    IconButton {
      visible: row.toggleGlyph !== ""
      style: row.style
      glyph: row.toggleGlyph
      tip: row.toggleTip
      onClicked: row.panel.nav.activate(row.target)
    }

    IconButton {
      visible: row.target.indexOf("backup:") === 0
      style: row.style
      glyph: Glyphs.ICON_SETTINGS
      tip: "Schedule and versions"
      onClicked: row.panel.nav.editTarget(row.target)
    }

    IconButton {
      visible: row.itemKey !== ""
      style: row.style
      glyph: Glyphs.ICON_FOLDER
      tip: "Open folder"
      onClicked: row.panel.nav.openTarget(row.target)
    }

    IconButton {
      visible: row.itemKey !== ""
      style: row.style
      glyph: Glyphs.ICON_REMOVE
      tip: row.armed ? "Click again to remove" : "Remove"
      tint: row.armed ? row.style.urgent : row.style.foreground
      hoverColour: row.style.urgent
      onClicked: row.panel.nav.requestRemove(row.target)
    }
  }
}

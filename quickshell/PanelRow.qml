// PanelRow.qml: one row of the MEGA panel, an action or a sync or backup.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import "megacmd/qml"
import "megacmd/qml/Glyphs.js" as Glyphs

// A row of `panel` (a MegaPanel) for the keyboard target `target` (see
// PanelNavigator): an icon, a title and a smaller line below it. A row with
// `actions` (a sync's or backup's buttons in the core's view) has a button for
// each: pause or resume, the backup's settings, its folder and removal, which
// asks twice. Any other row runs its `button` when clicked, and takes its
// title and line from it unless it is given them.
Rectangle {
  id: row

  required property var panel
  required property string target
  // The sync's or backup's buttons {toggle, edit, open, remove}, or null for
  // a row that runs a single button.
  property var actions: null
  property var button: null
  // True for a paused sync, whose toggle resumes it.
  property bool paused: false
  // A sync's state, drawn as a cloud with its badge; when "", `glyph` shows.
  property string iconKind: ""
  // The colour name (see BarWidget.style) of the badge or glyph.
  property string iconColour: ""
  property string glyph: Glyphs.ACTION[target] || ""
  property string title: button ? String(button.label || "") : ""
  property string meta: button ? String(button.hint || "") : ""

  readonly property var style: panel.style
  readonly property bool hasCursor: panel.nav.hasCursor(target)
  readonly property bool isItem: actions !== null
  readonly property bool armed: isItem && panel.nav.pendingRemove === target
  readonly property color iconTint: style[iconColour] || style.foreground

  width: parent ? parent.width : 0
  implicitHeight: content.implicitHeight + 10
  color: hasCursor ? style.surface : "transparent"
  border.width: hasCursor ? 1 : 0
  border.color: style.accent

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: !row.isItem ? Qt.PointingHandCursor : Qt.ArrowCursor
    onEntered: row.panel.nav.setCursor(row.target)
    onClicked: if (!row.isItem) row.panel.nav.activate(row.target)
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
        elide: row.isItem ? Text.ElideMiddle : Text.ElideRight
      }

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        visible: text !== ""
        text: row.armed ? row.actions.remove.confirm : row.meta
        color: row.armed ? row.style.urgent : row.style.muted
        font.family: row.style.font
        font.pixelSize: row.style.fontSizeSmall
        elide: Text.ElideRight
      }
    }

    IconButton {
      visible: row.actions !== null && !!row.actions.toggle
      style: row.style
      glyph: row.paused ? Glyphs.ICON_RESUME : Glyphs.ICON_PAUSE
      tip: row.actions && row.actions.toggle ? row.actions.toggle.label : ""
      onClicked: row.panel.nav.activate(row.target)
    }

    IconButton {
      visible: row.actions !== null && !!row.actions.edit
      style: row.style
      glyph: Glyphs.ICON_SETTINGS
      tip: row.actions && row.actions.edit ? row.actions.edit.label : ""
      onClicked: row.panel.nav.editTarget(row.target)
    }

    IconButton {
      visible: row.isItem
      style: row.style
      glyph: Glyphs.ICON_FOLDER
      tip: row.actions ? row.actions.open.label : ""
      onClicked: row.panel.nav.openTarget(row.target)
    }

    IconButton {
      visible: row.isItem
      style: row.style
      glyph: Glyphs.ICON_REMOVE
      tip: row.armed ? row.actions.remove.confirm : row.actions ? row.actions.remove.label : ""
      tint: row.armed ? row.style.urgent : row.style.foreground
      hoverColour: row.style.urgent
      onClicked: row.panel.nav.requestRemove(row.target)
    }
  }
}

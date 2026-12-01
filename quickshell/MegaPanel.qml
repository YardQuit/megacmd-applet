// MegaPanel.qml: the MEGA panel: account, storage, syncs and backups.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "megacmd/qml"
import "megacmd/qml/Glyphs.js" as Glyphs

// The state of `mega` (a MegaService) with its actions: the account and its
// state, storage and transfers, files that are not syncing, the sync folders
// and backups with their buttons, and links to add more or open mega.nz.
// When MEGAcmd is not running or not logged in, it offers that instead.
//
// Keys: Up and Down (or k and j, Tab and Shift+Tab) move the cursor; Enter
// or Space runs a row's main action; "o" opens its folder, "s" opens a
// backup's settings, Delete or "x" twice removes it; "p" pauses or resumes
// all syncing, "r" refreshes; Escape emits closeRequested.
FocusScope {
  id: root

  required property var mega
  // The bar applet's colours, fonts and sizes (see BarWidget.style).
  required property var style

  readonly property PanelNavigator nav: PanelNavigator {
    mega: root.mega
    flick: scroller
  }
  readonly property int padding: 12

  signal closeRequested

  implicitWidth: Math.round(style.fontSize * 32)
  implicitHeight: column.implicitHeight + 2 * padding

  Component.onCompleted: nav.reset()

  Keys.onPressed: function(event) {
    if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
    var key = event.key
    var target = nav.cursorTarget
    event.accepted = true
    if (key === Qt.Key_Up || key === Qt.Key_K || key === Qt.Key_Backtab) nav.move(-1)
    else if (key === Qt.Key_Down || key === Qt.Key_J || key === Qt.Key_Tab) nav.move(1)
    else if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) {
      if (nav.cursorActive) nav.activate(target)
    }
    else if (key === Qt.Key_Delete || key === Qt.Key_X) {
      if (nav.cursorActive) nav.requestRemove(target)
    }
    else if (key === Qt.Key_Escape) closeRequested()
    else if (key === Qt.Key_R) mega.refresh()
    else if (key === Qt.Key_O) nav.openTarget(target)
    else if (key === Qt.Key_S) nav.editTarget(target)
    else if (key === Qt.Key_P) mega.toggleAll()
    else event.accepted = false
  }

  Flickable {
    id: scroller
    anchors.fill: parent
    contentWidth: width
    contentHeight: column.implicitHeight + 2 * root.padding
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick
    interactive: contentHeight > height
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    Column {
      id: column
      x: root.padding
      y: root.padding
      width: scroller.width - 2 * root.padding
      spacing: 10

      Item {
        id: header
        readonly property string target: "header"
        width: parent.width
        implicitHeight: Math.max(heroIcon.height, heroTexts.implicitHeight)

        MegaIcon {
          id: heroIcon
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          size: root.style.fontSizeTitle + 8
          kind: root.mega.kind
          color: root.style.foreground
          badgeColor: root.style[root.mega.badgeColour] || root.style.foreground
          ringColor: root.style.background
          fontFamily: root.style.font
        }

        Column {
          id: heroTexts
          anchors.left: heroIcon.right
          anchors.leftMargin: 14
          anchors.right: syncToggle.visible ? syncToggle.left : parent.right
          anchors.rightMargin: 8
          anchors.verticalCenter: parent.verticalCenter
          spacing: 1

          Text {
            textFormat: Text.PlainText
            text: "MEGA"
            color: root.style.foreground
            font.family: root.style.font
            font.pixelSize: root.style.fontSizeHeading
            font.bold: true
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: root.mega.kindText
            color: root.style.foreground
            font.family: root.style.font
            font.pixelSize: root.style.fontSize
            elide: Text.ElideRight
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            visible: text !== ""
            text: root.mega.ready ? root.mega.email : ""
            color: root.style.muted
            font.family: root.style.font
            font.pixelSize: root.style.fontSizeSmall
            elide: Text.ElideMiddle
          }
        }

        // Pauses or resumes all syncing; the keyboard reaches it as "header".
        Rectangle {
          id: syncToggle
          readonly property bool hasCursor: root.nav.hasCursor("header")
          visible: root.mega.ready && root.mega.syncs.length > 0
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          width: toggleLabel.implicitWidth + 16
          height: toggleLabel.implicitHeight + 8
          color: hasCursor || toggleArea.containsMouse ? root.style.surface : "transparent"
          border.width: 1
          border.color: hasCursor || toggleArea.containsMouse ? root.style.accent : root.style.line

          Text {
            id: toggleLabel
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: root.mega.anyRunning ? "Pause all" : "Resume all"
            color: root.mega.busy ? root.style.muted : root.style.foreground
            font.family: root.style.font
            font.pixelSize: root.style.fontSizeSmall
            font.bold: syncToggle.hasCursor
          }

          MouseArea {
            id: toggleArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.nav.setCursor("header")
            onClicked: root.mega.toggleAll()
          }
        }
      }

      // The header cuts the state short, so the reason for a failure, or
      // what became of the last action, is shown here in full.
      Text {
        readonly property string note: root.mega.actionStatus !== "" ? root.mega.actionStatus : root.mega.error
        width: parent.width
        visible: note !== ""
        textFormat: Text.PlainText
        text: note
        color: root.style.urgent
        font.family: root.style.font
        font.pixelSize: root.style.fontSizeSmall
        wrapMode: Text.Wrap
      }

      PanelRow {
        visible: !root.mega.ready && root.mega.offer !== ""
        panel: root
        target: "login"
        glyph: Glyphs.ICON_LOGIN
        title: root.mega.offerText
        meta: root.mega.offerHint
      }

      Column {
        visible: root.mega.ready
        width: parent.width
        spacing: 2

        RowLayout {
          width: parent.width

          Text {
            textFormat: Text.PlainText
            text: "Stored"
            color: root.style.muted
            font.family: root.style.font
            font.pixelSize: root.style.fontSizeSmall
          }

          Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            textFormat: Text.PlainText
            text: root.mega.usageText
            color: root.mega.storageLevel > 0 ? root.style.urgent : root.style.foreground
            font.family: root.style.font
            font.pixelSize: root.style.fontSizeSmall
            elide: Text.ElideLeft
          }
        }

        Text {
          width: parent.width
          visible: text !== ""
          textFormat: Text.PlainText
          text: root.mega.transfersText
          color: root.style.muted
          font.family: root.style.font
          font.pixelSize: root.style.fontSizeSmall
          elide: Text.ElideRight
        }
      }

      Rule { visible: root.mega.ready }

      Column {
        visible: root.mega.ready && root.mega.issues.length > 0
        width: parent.width
        spacing: 6

        Heading { text: "NOT SYNCING" }

        Repeater {
          model: root.mega.issues

          IssueBlock {
            required property var modelData
            issue: modelData
            mega: root.mega
            style: root.style
          }
        }

        Text {
          width: parent.width
          visible: text !== ""
          textFormat: Text.PlainText
          text: root.mega.issuesMoreText
          color: root.style.muted
          font.family: root.style.font
          font.pixelSize: root.style.fontSizeSmall
          wrapMode: Text.Wrap
        }
      }

      Rule { visible: root.mega.ready && root.mega.issues.length > 0 }

      Column {
        visible: root.mega.ready
        width: parent.width
        spacing: 4

        Heading { text: "SYNC FOLDERS" }

        Repeater {
          model: root.mega.syncs

          PanelRow {
            required property var modelData
            required property int index
            panel: root
            target: "sync:" + index
            itemKey: modelData.key
            iconKind: modelData.kind
            iconColour: modelData.badgeColour
            title: modelData.title
            meta: modelData.meta
            toggleGlyph: modelData.paused ? Glyphs.ICON_RESUME : Glyphs.ICON_PAUSE
            toggleTip: modelData.paused ? "Resume" : "Pause"
          }
        }

        PanelRow {
          panel: root
          target: "addSync"
          glyph: Glyphs.ICON_ADD
          title: "Add sync…"
          meta: "Keep a local folder and a MEGA folder the same"
        }
      }

      Rule { visible: root.mega.ready }

      Column {
        visible: root.mega.ready
        width: parent.width
        spacing: 4

        Heading { text: "BACKUPS" }

        Repeater {
          model: root.mega.backups

          PanelRow {
            required property var modelData
            required property int index
            panel: root
            target: "backup:" + index
            itemKey: modelData.key
            glyph: Glyphs.ICON_BACKUP
            iconColour: modelData.badgeColour
            title: modelData.title
            meta: modelData.meta
          }
        }

        PanelRow {
          panel: root
          target: "addBackup"
          glyph: Glyphs.ICON_ADD
          title: "Add backup…"
          meta: "Scheduled, versioned copies of a local folder in MEGA"
        }
      }

      Rule { visible: root.mega.ready }

      PanelRow {
        visible: root.mega.ready
        panel: root
        target: "web"
        glyph: Glyphs.ICON_WEB
        title: "Open mega.nz"
        meta: "Files, shares and account settings in the browser"
      }
    }
  }

  // A thin line between sections.
  component Rule: Rectangle {
    width: parent ? parent.width : 0
    height: 1
    color: root.style.line
  }

  // A section's name.
  component Heading: Text {
    textFormat: Text.PlainText
    color: root.style.muted
    font.family: root.style.font
    font.pixelSize: root.style.fontSizeSmall
    font.bold: true
  }
}

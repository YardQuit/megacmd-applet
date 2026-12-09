// MegaPanel.qml: the MEGA panel: account, storage, syncs and backups.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "megacmd/qml"
import "megacmd/qml/Glyphs.js" as Glyphs

// The state of `mega` (a MegaService) with its actions: the account and its
// state, storage and transfers, the sync log, files that are not syncing, the sync folders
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
    event.accepted = true
    if (event.key === Qt.Key_Escape) closeRequested()
    else event.accepted = nav.handleKey(event.key, event.modifiers, event.text)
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
          visible: root.mega.ready && root.nav.targets.indexOf("header") >= 0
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
            text: root.mega.actions.toggleAll ? root.mega.actions.toggleAll.label : ""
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
            onClicked: root.nav.activate("header")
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
        visible: !root.mega.ready && !!root.mega.actions.offer
        panel: root
        target: "login"
        glyph: Glyphs.ACTION.login
        title: root.mega.offerText
        meta: root.mega.offerHint
        button: root.mega.actions.offer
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

      PanelRow {
        visible: root.mega.ready
        panel: root
        target: "syncLog"
        title: root.mega.syncLogLabel
        meta: root.mega.syncLogHint
      }

      SyncLog {
        visible: root.mega.ready && root.mega.syncLogVisible
        mega: root.mega
        style: root.style
      }

      Rule { visible: root.mega.ready }

      Column {
        visible: root.mega.ready && root.mega.issues.length > 0
        width: parent.width
        spacing: 6

        Heading { text: root.nav.headings.issues }

        Repeater {
          model: root.mega.issues

          IssueBlock {
            required property var modelData
            issue: modelData
            mega: root.mega
            nav: root.nav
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

        Heading { text: root.nav.headings.syncs }

        Repeater {
          model: root.mega.syncs

          PanelRow {
            required property var modelData
            panel: root
            target: modelData.key
            actions: modelData.actions
            iconKind: modelData.kind
            paused: modelData.paused
            iconColour: modelData.badgeColour
            title: modelData.title
            meta: modelData.meta
          }
        }

        PanelRow {
          panel: root
          target: "addSync"
          button: root.mega.actions.addSync
        }
      }

      Rule { visible: root.mega.ready }

      Column {
        visible: root.mega.ready
        width: parent.width
        spacing: 4

        Heading { text: root.nav.headings.backups }

        Repeater {
          model: root.mega.backups

          PanelRow {
            required property var modelData
            panel: root
            target: modelData.key
            actions: modelData.actions
            glyph: Glyphs.ICON_BACKUP
            iconColour: modelData.badgeColour
            title: modelData.title
            meta: modelData.meta
          }
        }

        PanelRow {
          panel: root
          target: "addBackup"
          button: root.mega.actions.addBackup
        }
      }

      Rule { visible: root.mega.ready }

      PanelRow {
        visible: root.mega.ready
        panel: root
        target: "web"
        button: root.mega.actions.openWeb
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

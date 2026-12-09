// SyncLog.qml: the files being synced, as the MEGA panel's sync log.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// The sections of `mega`'s sync log (a MegaService): each with its title, a
// row per file showing its name and what happens to it, and a note when more
// files are left out. Shows the log's note instead when it has no files.
// Plain text only; long names are cut short so the panel keeps its width.
Column {
  id: log

  required property var mega
  // The bar applet's colours, fonts and sizes (see BarWidget.style).
  required property var style

  width: parent ? parent.width : 0
  spacing: 6

  Repeater {
    model: log.mega.syncLogSections

    Column {
      id: section
      required property var modelData
      width: log.width
      spacing: 4

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: String(section.modelData.title || "")
        color: log.style.muted
        font.family: log.style.font
        font.pixelSize: log.style.fontSizeSmall
        font.bold: true
        elide: Text.ElideRight
      }

      Repeater {
        model: section.modelData.rows || []

        Column {
          id: fileRow
          required property var modelData
          width: section.width
          leftPadding: 8
          spacing: 1

          Text {
            width: parent.width - parent.leftPadding
            textFormat: Text.PlainText
            text: String(fileRow.modelData.title || "")
            color: log.style.foreground
            font.family: log.style.font
            font.pixelSize: log.style.fontSize
            elide: Text.ElideMiddle
          }

          Text {
            width: parent.width - parent.leftPadding
            visible: text !== ""
            textFormat: Text.PlainText
            text: String(fileRow.modelData.meta || "")
            color: log.style.muted
            font.family: log.style.font
            font.pixelSize: log.style.fontSizeSmall
            elide: Text.ElideRight
          }
        }
      }

      Text {
        width: parent.width
        visible: text !== ""
        textFormat: Text.PlainText
        text: String(section.modelData.moreText || "")
        color: log.style.muted
        font.family: log.style.font
        font.pixelSize: log.style.fontSizeSmall
        leftPadding: 8
      }
    }
  }

  Text {
    width: parent.width
    visible: text !== ""
    textFormat: Text.PlainText
    text: log.mega.syncLogEmptyText
    color: log.style.muted
    font.family: log.style.font
    font.pixelSize: log.style.fontSizeSmall
    wrapMode: Text.Wrap
  }
}

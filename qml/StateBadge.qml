// StateBadge.qml: round badge showing a MEGA state glyph.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "Glyphs.js" as Glyphs

// Draws the glyph for `kind` (see Glyphs.badgeGlyph) in `badgeColor` on a disc
// of `ringColor` (usually the background behind the icon), which separates it
// from the icon it sits on. Set `width`; the badge is round.
Rectangle {
  id: root

  property string kind: "synced"
  property color badgeColor: "white"
  property color ringColor: "black"
  property string fontFamily: ""

  height: width
  radius: width / 2
  color: ringColor

  Text {
    anchors.centerIn: parent
    textFormat: Text.PlainText
    renderType: Text.NativeRendering
    text: Glyphs.badgeGlyph(root.kind)
    color: root.badgeColor
    font.family: root.fontFamily
    font.pixelSize: Math.round(root.width * 0.8)
    font.bold: true
  }
}

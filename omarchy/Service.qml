// Service.qml: MEGAcmd state and actions for the Omarchy bar widget.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import "../qml"
import "../qml/Glyphs.js" as Glyphs

// The plugin's service: the shared MegaService, which the shell loads once and
// every bar's panel shows, with Omarchy's notifications, browser and floating
// terminal.
MegaService {
  // Omarchy's floating terminal joins its arguments into one line for bash, so
  // bash's printf quotes each argument the core hands over first.
  guidedTerminal: "bash -c 'omarchy-launch-floating-terminal-with-presentation \"$(printf \"%q \" \"$@\")\"' guided"
  browserCommand: ["omarchy-launch-browser"]

  // Shows a notice from the core; clicking it opens the panel. Omarchy shows
  // the title as plain text and the body as markup, so only the body is escaped.
  onNoticeArrived: function(notice) {
    Quickshell.execDetached(["omarchy-notification-send", "--app-name", "MEGA", "-u", String(notice.urgency || "normal"),
                             "-g", Glyphs.NOTICE[notice.icon] || Glyphs.ICON_CLOUD, String(notice.title || ""),
                             Glyphs.escapeMarkup(notice.body), "--exec", "omarchy-shell", "yardquit.mega", "open"])
  }
}

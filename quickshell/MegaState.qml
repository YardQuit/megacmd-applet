// MegaState.qml: the one MEGA state every bar's MEGA applet shows.
// SPDX-License-Identifier: GPL-3.0-or-later
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "megacmd/qml"
import "megacmd/qml/Glyphs.js" as Glyphs

// The shared MegaService, made once however many bars show the applet, so
// MEGAcmd is polled once and each notice shows once. Notices go out through
// notify-send (libnotify), web pages open with xdg-open.
//
// IPC target "mega" (qs ipc call mega COMMAND): refresh, status, and preview
// NAME / live to show a saved state from the core's fixtures/ folder.
MegaService {
  id: root

  // The icon (from the icon theme) of each notice icon the core names.
  readonly property var noticeIcons: ({
    error: "dialog-error-symbolic",
    off: "network-offline-symbolic",
    cloud: "weather-overcast-symbolic"
  })

  // Notification servers render the body as markup, so it is escaped.
  onNoticeArrived: function(notice) {
    Quickshell.execDetached(["notify-send", "--app-name=MEGA", "--urgency=" + String(notice.urgency || "normal"),
                             "--icon=" + (noticeIcons[notice.icon] || noticeIcons.error), "--",
                             String(notice.title || ""), Glyphs.escapeMarkup(notice.body)])
  }

  IpcHandler {
    target: "mega"
    function refresh(): string { root.refresh(); return "ok" }
    function status(): string { return root.kindText }
    function preview(name: string): string { root.preview(name); return "preview " + name }
    function live(): string { root.preview(""); return "live" }
  }
}

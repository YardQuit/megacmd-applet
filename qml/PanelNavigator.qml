// PanelNavigator.qml: keyboard cursor and row actions of a MEGA panel.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// The rows of a MEGA panel as keyboard targets, the cursor that moves over
// them and what each row does, for the MegaService `mega`. Targets, in
// display order: "header" (while there are syncs to pause), "sync:N",
// "addSync", "backup:N", "addBackup", "web"; or "login" when the view offers
// to log in or start MEGAcmd. The panel draws the cursor where hasCursor()
// says; move() scrolls the cursor's row into view in `flick`.
QtObject {
  id: root

  property var mega: null
  // False until a key moves the cursor or the mouse enters a row.
  property bool cursorActive: false
  property int cursorIndex: 0
  // The key of the sync or backup armed for removal, or "".
  property string pendingRemove: ""
  // The panel's scrolling area, whose rows declare their target in a `target`
  // property, and the room move() leaves above and below the cursor's row.
  property Flickable flick: null
  property real scrollMargin: 6

  readonly property var targets: {
    if (!mega || !mega.ready) return mega && mega.offer !== "" ? ["login"] : []
    var list = mega.syncs.length > 0 ? ["header"] : []
    for (var i = 0; i < mega.syncs.length; i++) list.push("sync:" + i)
    list.push("addSync")
    for (var j = 0; j < mega.backups.length; j++) list.push("backup:" + j)
    list.push("addBackup", "web")
    return list
  }
  readonly property string cursorTarget: targets.length > 0
                                         ? targets[Math.max(0, Math.min(cursorIndex, targets.length - 1))] : ""

  property Timer removeDisarm: Timer {
    interval: 4000
    onTriggered: root.pendingRemove = ""
  }

  // Hides the cursor, puts it back on the first row and disarms removal, as
  // when the panel opens.
  function reset() {
    cursorActive = false
    cursorIndex = 0
    pendingRemove = ""
    removeDisarm.stop()
  }

  // True when the keyboard cursor is on TARGET.
  function hasCursor(target) {
    return cursorActive && cursorTarget === target
  }

  // Puts the keyboard cursor on TARGET, as when the mouse enters its row.
  function setCursor(target) {
    var index = targets.indexOf(target)
    if (index < 0) return
    cursorActive = true
    cursorIndex = index
  }

  // Moves the keyboard cursor DY rows, or only shows it while it is hidden,
  // and scrolls its row into view.
  function move(dy) {
    if (cursorActive) cursorIndex = Math.max(0, Math.min(targets.length - 1, cursorIndex + dy))
    cursorActive = true
    scrollIntoView(rowFor(cursorTarget, flick ? flick.contentItem : null))
  }

  // The visible row under ITEM whose target is TARGET, or null.
  function rowFor(target, item) {
    if (!item || !item.visible) return null
    if (item.target === target) return item
    for (var i = 0; i < item.children.length; i++) {
      var found = rowFor(target, item.children[i])
      if (found) return found
    }
    return null
  }

  // Scrolls `flick` so that ITEM is fully shown, once the layout has settled.
  function scrollIntoView(item) {
    if (!flick || !item) return
    Qt.callLater(function() {
      if (!item || !flick) return
      var top = item.mapToItem(flick.contentItem, 0, 0).y
      var bottom = top + item.height
      var maxY = Math.max(0, flick.contentHeight - flick.height)
      if (top < flick.contentY + scrollMargin)
        flick.contentY = Math.max(0, top - scrollMargin)
      else if (bottom > flick.contentY + flick.height - scrollMargin)
        flick.contentY = Math.min(maxY, bottom + scrollMargin - flick.height)
    })
  }

  // The sync or backup TARGET names, or null for other rows.
  function itemFor(target) {
    var parts = String(target).split(":")
    if (parts[0] === "sync") return mega.syncs[Number(parts[1])]
    if (parts[0] === "backup") return mega.backups[Number(parts[1])]
    return null
  }

  // Runs the main action of the row TARGET names.
  function activate(target) {
    var parts = String(target).split(":")
    if (target === "login") mega.login()
    else if (target === "header") mega.toggleAll()
    else if (parts[0] === "sync") mega.toggleSync(itemFor(target))
    else if (parts[0] === "backup") editTarget(target)
    else if (target === "addSync") mega.addSync()
    else if (target === "addBackup") mega.addBackup()
    else if (target === "web") mega.openWeb()
  }

  // Opens the schedule and versions of the backup TARGET names.
  function editTarget(target) {
    if (String(target).indexOf("backup:") === 0) mega.editBackup(itemFor(target))
  }

  // Opens the local folder of the sync or backup TARGET names.
  function openTarget(target) {
    var item = itemFor(target)
    if (item) mega.openFolder(item.local)
  }

  // Removing asks twice: the first request arms it, the second removes. The
  // sync or backup is armed by its key, so a list that changed between the
  // two requests arms the row's new item instead of removing it.
  function requestRemove(target) {
    var item = itemFor(target)
    var key = item ? item.key : ""
    if (key === "") return
    if (pendingRemove !== key) {
      pendingRemove = key
      removeDisarm.restart()
      return
    }
    pendingRemove = ""
    removeDisarm.stop()
    if (String(target).indexOf("sync:") === 0) mega.removeSync(item)
    else mega.removeBackup(item)
  }
}

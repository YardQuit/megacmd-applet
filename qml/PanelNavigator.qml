// PanelNavigator.qml: structure, keyboard cursor and row actions of a MEGA panel.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// What the MEGA panels share, for the MegaService `mega`: the section
// headings, the rows as keyboard targets, the cursor that moves over them, the
// key map and what each row does by running the core's buttons. Targets, in
// display order: "header" (while there are syncs to pause), "syncLog", each sync's key,
// "addSync", each backup's key, "addBackup", "web"; or "login" when the view
// offers to log in or start MEGAcmd. A panel draws the cursor where
// hasCursor() says and feeds its keys to handleKey() or handleText(); move()
// scrolls the cursor's row into view in `flick`.
QtObject {
  id: root

  property var mega: null
  // False until a key moves the cursor or the mouse enters a row.
  property bool cursorActive: false
  // The target the cursor is on, kept by name so that a refresh that
  // reorders the rows leaves it on the same row.
  property string cursorKey: ""
  // The target of the sync or backup armed for removal, or "".
  property string pendingRemove: ""
  // The panel's scrolling area, whose rows declare their target in a `target`
  // property, and the room move() leaves above and below the cursor's row.
  property Flickable flick: null
  property real scrollMargin: 6

  readonly property var headings: ({ issues: "NOT SYNCING", syncs: "SYNC FOLDERS", backups: "BACKUPS" })

  readonly property var targets: {
    var actions = mega ? mega.actions : null
    if (!mega || !mega.ready) return actions && actions.offer ? ["login"] : []
    var list = actions && actions.toggleAll ? ["header", "syncLog"] : ["syncLog"]
    for (var i = 0; i < mega.syncs.length; i++) list.push(mega.syncs[i].key)
    list.push("addSync")
    for (var j = 0; j < mega.backups.length; j++) list.push(mega.backups[j].key)
    list.push("addBackup", "web")
    return list
  }
  property int _lastIndex: 0
  readonly property string cursorTarget: targets.indexOf(cursorKey) >= 0 ? cursorKey
      : targets.length > 0 ? targets[Math.max(0, Math.min(_lastIndex, targets.length - 1))] : ""

  property Timer removeDisarm: Timer {
    interval: 4000
    onTriggered: root.pendingRemove = ""
  }

  // Hides the cursor, puts it back on the first row and disarms removal, as
  // when the panel opens.
  function reset() {
    cursorActive = false
    cursorKey = ""
    _lastIndex = 0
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
    cursorKey = target
    _lastIndex = index
  }

  // Moves the keyboard cursor DY rows, or only shows it while it is hidden,
  // and scrolls its row into view.
  function move(dy) {
    if (cursorActive && targets.length > 0) {
      var from = Math.max(0, targets.indexOf(cursorTarget))
      setCursor(targets[Math.max(0, Math.min(targets.length - 1, from + dy))])
    }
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

  // The sync or backup TARGET (its key) names, or null for other rows.
  function itemFor(target) {
    var items = mega.syncs.concat(mega.backups)
    for (var i = 0; i < items.length; i++) if (items[i].key === target) return items[i]
    return null
  }

  // The button of the row TARGET names that its Enter key runs, or null.
  function mainButton(target) {
    var actions = mega.actions || ({})
    var item = itemFor(target)
    if (item) return item.actions.toggle || item.actions.edit
    return { login: actions.offer, header: actions.toggleAll, addSync: actions.addSync, addBackup: actions.addBackup,
             web: actions.openWeb }[target] || null
  }

  // Runs the main button of the row TARGET names.
  function activate(target) {
    if (target === "syncLog") mega.toggleSyncLog()
    else mega.runButton(mainButton(target))
  }

  // Opens the schedule and versions of the backup TARGET names.
  function editTarget(target) {
    var item = itemFor(target)
    if (item) mega.runButton(item.actions.edit)
  }

  // Opens the local folder of the sync or backup TARGET names.
  function openTarget(target) {
    var item = itemFor(target)
    if (item) mega.runButton(item.actions.open)
  }

  // Removing asks twice: the first request arms the row, the second removes.
  // The row is armed by its key, so a list that changed between the two
  // requests arms the row's new item instead of removing it.
  function requestRemove(target) {
    var item = itemFor(target)
    if (!item) return
    if (mega.actionsOff !== "") {
      mega.runButton(item.actions.remove)
      return
    }
    if (pendingRemove !== target) {
      pendingRemove = target
      removeDisarm.restart()
      return
    }
    pendingRemove = ""
    removeDisarm.stop()
    mega.runButton(item.actions.remove)
  }

  // Runs the main button of the row under the cursor, once it is shown.
  function activateCursor() { if (cursorActive) activate(cursorTarget) }

  // Starts removing the row under the cursor, once it is shown.
  function removeCursor() { if (cursorActive) requestRemove(cursorTarget) }

  // Handles the letter T of a key press: "r" refreshes, "o" opens the row's
  // folder, "s" its backup's settings, "p" pauses or resumes all syncing.
  // Returns true when T is one of them.
  function handleText(t) {
    var letter = String(t).toLowerCase()
    if (letter === "r") mega.refresh()
    else if (letter === "o") openTarget(cursorTarget)
    else if (letter === "s") editTarget(cursorTarget)
    else if (letter === "p") mega.toggleAll()
    else return false
    return true
  }

  // Handles a key press with the Qt key code KEY, MODIFIERS and text TEXT:
  // Up and Down (or k and j, Shift+Tab and Tab) move the cursor, Enter or
  // Space runs the row's main button, Delete or "x" removes it, then the
  // letters of handleText(). Returns true when the key was used.
  function handleKey(key, modifiers, text) {
    if (modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return false
    if (key === Qt.Key_Up || key === Qt.Key_K || key === Qt.Key_Backtab) move(-1)
    else if (key === Qt.Key_Down || key === Qt.Key_J || key === Qt.Key_Tab) move(1)
    else if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) activateCursor()
    else if (key === Qt.Key_Delete || key === Qt.Key_X) removeCursor()
    else return handleText(text)
    return true
  }

  // The lines that explain the issue ISSUE below its title and sync.
  function issueDetails(issue) {
    return [String(issue.text || "")].concat(issue.lines || []).filter(function(t) { return t !== "" })
  }
}

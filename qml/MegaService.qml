// MegaService.qml: MEGAcmd state and actions for the QuickShell bar widgets.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Io

// MEGA's state for a QuickShell shell: make one instance for the whole shell,
// whose state every bar's panel shows. Polls the shared core
// (bin/megacmd-applet status) for the account, syncs, backups, transfers and
// what they mean, hands on the notices the core raises (see noticeArrived),
// and runs the core's actions for the panels. Polling starts once a panel has
// handed over the widget's settings (see configure); it is quick while a
// panel is open on any screen (see setPanelOpen) and every
// `refreshIntervalSec` otherwise. Setting `previewName` to the name of a saved
// state in fixtures/ shows that state instead; actions do nothing while a
// preview is shown.
//
// The core is found from this file's place: it sits in the qml/ folder of
// the core's folder.
Item {
  id: root

  // The widget's settings, handed over by the panels through configure():
  // refreshIntervalSec, syncFolder, backupFolder, terminal (the command the
  // guided dialogs run in; empty lets the core find one) and megacmdDir
  // (MEGAcmd's folder, searched before the PATH; empty uses the PATH alone).
  property var settings: ({})
  property bool configured: false
  readonly property bool fastRefresh: _openPanels.length > 0
  property string previewName: ""

  // The core's view (see "megacmd-applet status"); until the first one
  // arrives the state is unknown, with nothing offered.
  property bool ok: false
  property bool loggedIn: false
  property string email: ""
  property string kind: "unknown"
  property string kindText: ""
  property string badgeColour: "orange"
  property string offer: ""
  property string offerText: ""
  property string offerHint: ""
  property bool anyRunning: false
  property string usageText: ""
  property int storageLevel: 0
  property string transfersText: ""
  property var syncs: []
  property var backups: []
  property var issues: []
  property string issuesMoreText: ""
  property string error: ""
  property string actionStatus: ""
  // True when the account and its syncs and backups can be shown.
  readonly property bool ready: ok && loggedIn

  // The core's folder: this file sits in its qml/ folder.
  readonly property string repoDir: decodeURIComponent(String(Qt.resolvedUrl("..")).replace(/^file:\/\//, "")).replace(/\/$/, "")
  readonly property string cli: repoDir + "/bin/megacmd-applet"
  readonly property int refreshIntervalSec: intSetting("refreshIntervalSec", 60, 10, 3600)
  readonly property string syncFolder: String(setting("syncFolder", "/"))
  readonly property string backupFolder: String(setting("backupFolder", "/Backups"))
  readonly property string megacmdDir: String(setting("megacmdDir", ""))
  readonly property bool busy: controlProcess.running

  // The command, taking the program and its arguments after it, that the
  // guided dialogs open in; empty lets the core find a terminal.
  property string guidedTerminal: String(setting("terminal", ""))
  // The command, taking a web address after it, that opens the browser.
  property var browserCommand: ["xdg-open"]

  // A notice from the core to show as a notification: {title, body, urgency,
  // icon}, with " (preview)" after the title while a preview is shown (see
  // notices.py in the core).
  signal noticeArrived(var notice)

  property var _queue: []
  property var _openPanels: []
  property bool _refreshPending: false
  property string _statusPreview: ""

  // The setting NAME, or FALLBACK when it is unset or empty.
  function setting(name, fallback) {
    var value = settings ? settings[name] : undefined
    return value === undefined || value === null || value === "" ? fallback : value
  }

  // The setting NAME as a whole number between MIN and MAX.
  function intSetting(name, fallback, min, max) {
    var n = parseInt(String(setting(name, fallback)), 10)
    return Math.max(min, Math.min(max, isFinite(n) ? n : fallback))
  }

  // Takes the widget's SETTINGS from a panel; a refresh follows once they
  // have stopped changing, and the first one starts polling.
  function configure(newSettings) {
    settings = newSettings || ({})
    settingsSettle.restart()
  }

  // Records whether `panel` is open; refreshes at once when the first opens.
  function setPanelOpen(panel, open) {
    var others = _openPanels.filter(function(p) { return p !== panel })
    var wasFast = fastRefresh
    _openPanels = open ? others.concat([panel]) : others
    if (fastRefresh && !wasFast) refresh()
  }

  // The core's command line with ARGS, with the MEGAcmd folder set.
  function core(args) {
    return ["python3", "-I", cli].concat(megacmdDir !== "" ? ["--megacmd-dir=" + megacmdDir] : [], args)
  }

  // Asks the core for the current view; while a run is going, one more run
  // follows when it ends.
  function refresh() {
    if (statusProcess.running) {
      _refreshPending = true
      return
    }
    _refreshPending = false
    _statusPreview = previewName
    var args = ["status", "--timeout", "20"]
    if (previewName !== "") args = ["status", "--preview", previewName]
    statusProcess.command = core(args)
    statusProcess.running = true
  }

  // The view in the core's output TEXT, or null when it is not one.
  function parseView(text) {
    try {
      var data = JSON.parse(String(text || ""))
      return data && typeof data === "object" ? data : null
    } catch (e) {
      return null
    }
  }

  // Takes over the view DATA from the core and hands on its notices.
  function applyView(data) {
    ok = data.ok === true
    loggedIn = data.loggedIn === true
    email = String(data.email || "")
    kind = String(data.kind || "unknown")
    kindText = String(data.kindText || "")
    badgeColour = String(data.badgeColour || "")
    offer = String(data.offer || "")
    offerText = String(data.offerText || "")
    offerHint = String(data.offerHint || "")
    anyRunning = data.anyRunning === true
    usageText = String(data.usageText || "")
    storageLevel = Number(data.storageLevel || 0)
    transfersText = String(data.transfersText || "")
    syncs = data.syncs || []
    backups = data.backups || []
    issues = data.issues || []
    issuesMoreText = String(data.issuesMoreText || "")
    error = String(data.error || "")
    var notices = data.notices || []
    for (var i = 0; i < notices.length; i++) {
      var notice = Object.assign({}, notices[i])
      if (previewName !== "") notice.title = "%1 (preview)".arg(String(notice.title || ""))
      noticeArrived(notice)
    }
  }

  // Shows the state as unknown because the core could not run; TEXT says why.
  function applyFailure(text) {
    applyView({ ok: false, kind: "unknown", kindText: text, error: text, badgeColour: "orange" })
  }

  // Shows the MEGA status as of the saved state `name` (see fixtures/), or
  // the live state again when `name` is empty.
  function preview(name) {
    previewName = String(name || "")
    refresh()
  }

  // False, with a note in the panel, while a preview is shown: its syncs and
  // backups are saved examples, not the account's.
  function actionsAllowed() {
    if (previewName === "") return true
    showActionStatus("Preview: actions are off")
    return false
  }

  // Shows TEXT as the panel's action status for a few seconds.
  function showActionStatus(text) {
    actionStatus = text
    actionStatusTimer.restart()
  }

  // Runs the core's actions one after another, then refreshes.
  function runActions(actions) {
    if (!actionsAllowed()) return
    _queue = _queue.concat(actions)
    if (!controlProcess.running) runNext()
  }

  // Starts the next queued action, or refreshes when none is left.
  function runNext() {
    if (_queue.length === 0) {
      refresh()
      settleTimer.restart()
      return
    }
    controlProcess.command = core(_queue[0])
    _queue = _queue.slice(1)
    controlProcess.running = true
  }

  // Pauses SYNC.
  function pauseSync(sync) { if (sync) runActions([["pause", sync.id]]) }
  // Resumes SYNC.
  function resumeSync(sync) { if (sync) runActions([["resume", sync.id]]) }
  // Resumes SYNC when it is paused, otherwise pauses it.
  function toggleSync(sync) { if (sync && sync.paused) resumeSync(sync); else pauseSync(sync) }
  // Pauses every sync while any is running, otherwise resumes them all.
  function toggleAll() { runActions([["toggle-all"]]) }
  // Stops SYNC; its files stay where they are.
  function removeSync(sync) { if (sync) runActions([["remove-sync", sync.id]]) }
  // Stops BACKUP; the copies made so far stay in MEGA.
  function removeBackup(backup) { if (backup) runActions([["remove-backup", backup.tag]]) }
  // Runs the core command line ARGS that a button of a sync issue names.
  function runIssueAction(args) { if (args && args.length > 0) runActions([args.map(String)]) }
  // Opens the local folder PATH in the file manager.
  function openFolder(path) { if (path) runActions([["open-folder", String(path)]]) }

  // Opens MEGA's web app in the browser.
  function openWeb() {
    Quickshell.execDetached(browserCommand.concat(["https://mega.nz/fm"]))
  }

  // Opens the guided dialog NAME from bin/ with ARGS in a terminal (see
  // guidedTerminal), and keeps refreshing while it may be open.
  function runGuided(name, args) {
    if (!actionsAllowed()) return
    var terminal = guidedTerminal !== "" ? ["--terminal=" + guidedTerminal] : []
    runActions([["guided"].concat(terminal, [name, "--"], args || [])])
    guidedRefresh.ticks = 0
    guidedRefresh.restart()
  }

  // Opens the dialog the view's offer names: log in, or start MEGAcmd.
  function login() { runGuided("mega-account-login") }
  // Opens the dialog that adds a sync.
  function addSync() { runGuided("mega-add-sync", [syncFolder]) }
  // Opens the dialog that adds a backup.
  function addBackup() { runGuided("mega-add-backup", [backupFolder]) }
  // Opens the dialog that changes BACKUP's schedule and number of copies kept.
  function editBackup(backup) {
    if (backup) runGuided("mega-edit-backup", [String(backup.tag), String(backup.period ?? ""), String(backup.maxBackups ?? "")])
  }

  Timer {
    interval: root.fastRefresh ? 3000 : root.refreshIntervalSec * 1000
    repeat: true
    running: root.configured
    onTriggered: root.refresh()
  }

  Timer {
    // Settings arrive from the panels one after another and change as they are
    // typed; refresh once they have settled.
    id: settingsSettle
    interval: 500
    onTriggered: {
      root.configured = true
      root.refresh()
    }
  }

  Timer {
    // MEGAcmd applies pause/resume asynchronously; check again a little later.
    id: settleTimer
    interval: 2000
    onTriggered: root.refresh()
  }

  Timer {
    // A guided dialog runs in its own terminal; keep checking while it is open.
    id: guidedRefresh
    property int ticks: 0
    interval: 5000
    repeat: true
    onTriggered: {
      ticks += 1
      root.refresh()
      if (ticks >= 60) stop()
    }
  }

  Timer {
    id: actionStatusTimer
    interval: 4000
    onTriggered: root.actionStatus = ""
  }

  Process {
    id: statusProcess
    stdout: StdioCollector { id: statusOut; waitForEnd: true }
    stderr: StdioCollector { id: statusErr; waitForEnd: true }
    onExited: function(exitCode) {
      var view = exitCode === 0 ? root.parseView(statusOut.text) : null
      if (root._statusPreview !== root.previewName) root._refreshPending = true
      else if (view) root.applyView(view)
      else root.applyFailure(String(statusErr.text || "").trim() || "Could not run the MEGA status check")
      if (root._refreshPending) Qt.callLater(root.refresh)
    }
  }

  Process {
    id: controlProcess
    stdout: StdioCollector { id: controlOut; waitForEnd: true }
    stderr: StdioCollector { id: controlErr; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) root.showActionStatus(String(controlErr.text || "").trim() || "MEGA command failed")
      root.runNext()
    }
  }
}

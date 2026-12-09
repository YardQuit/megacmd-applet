// MegaService.qml: MEGAcmd state and actions for the QuickShell bar widgets.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell.Io

// MEGA's state for a QuickShell shell: make one instance for the whole shell,
// whose state every bar's panel shows. Polls the shared core
// (bin/megacmd-applet status) for the account, syncs, backups, transfers and
// what they mean, hands on the notices the core raises (see noticeArrived),
// and runs the core's actions for the panels. Polling starts once a panel has
// handed over the widget's settings (see configure); it is quick while a
// panel is open on any screen (see setPanelOpen), where it also reads the
// files being synced while the sync log is on, and every
// `refreshIntervalSec` otherwise. Setting `previewName` to the name of a saved
// state in fixtures/ shows that state instead; its buttons do nothing (see
// runButton).
//
// The core is found from this file's place: it sits in the qml/ folder of
// the core's folder.
Item {
  id: root

  // The widget's settings, handed over by the panels through configure(); with
  // several bars, the bar that configured last decides:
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
  // The sync log (see "megacmd-applet status --sync-log"): the toggle's
  // labels and hint, and the groups of files {key, title, rows, moreText}
  // that the core read while the log was on. Panels draw the sections only
  // while `syncLogVisible`.
  property string syncLogShowLabel: ""
  property string syncLogHideLabel: ""
  property string syncLogHint: ""
  property var syncLogSections: []
  property string syncLogEmptyText: ""
  property bool syncLogShown: false
  // Whether the sync log is on: held in memory only, off at the start; see
  // toggleSyncLog().
  property bool syncLogOn: false
  // True when a panel should draw the log's sections.
  readonly property bool syncLogVisible: syncLogOn && syncLogShown
  // The toggle's label for the log's present state.
  readonly property string syncLogLabel: syncLogOn ? syncLogHideLabel : syncLogShowLabel
  // The core's buttons (see "megacmd-applet status"): offer, addSync,
  // addBackup, openWeb and toggleAll, each {label, hint, args, dialog,
  // confirm, refresh} or null; every sync and backup carries its own in `actions`.
  property var actions: ({})
  // Why buttons do nothing right now ("" when they run).
  property string actionsOff: ""
  property var syncs: []
  property var backups: []
  property var issues: []
  property string issuesMoreText: ""
  property string error: ""
  property string actionStatus: ""
  // True when the account and its syncs and backups can be shown.
  readonly property bool ready: ok && loggedIn

  // The core's folder: this file sits in its qml/ folder.
  readonly property string repoDir:
      decodeURIComponent(String(Qt.resolvedUrl("..")).replace(/^file:\/\//, "")).replace(/\/$/, "")
  readonly property string cli: repoDir + "/bin/megacmd-applet"
  readonly property int refreshIntervalSec: intSetting("refreshIntervalSec", 60, 10, 3600)
  readonly property string syncFolder: String(setting("syncFolder", ""))
  readonly property string backupFolder: String(setting("backupFolder", ""))
  readonly property string megacmdDir: String(setting("megacmdDir", ""))
  readonly property bool busy: controlProcess.running

  // The command, taking the program and its arguments after it, that the
  // guided dialogs open in; empty lets the core find a terminal.
  property string guidedTerminal: String(setting("terminal", ""))

  // A notice from the core to show as a notification: {title, body, urgency,
  // icon}; the core marks the title of a notice from a preview itself.
  signal noticeArrived(var notice)

  property var _queue: []
  property bool _changed: false
  property var _current: null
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

  // Turns the sync log on or off and refreshes at once. The log is not a core
  // action, so it works in a preview too.
  function toggleSyncLog() {
    syncLogOn = !syncLogOn
    refresh()
  }

  // The core's command line with ARGS, with the MEGAcmd folder set.
  function core(args) {
    return ["python3", "-I", cli].concat(megacmdDir !== "" ? ["--megacmd-dir=" + megacmdDir] : [], args)
  }

  // Refreshes unless a run is going, as the timers do, so that a slow engine
  // is not asked again the moment it answers.
  function tick() {
    if (!statusProcess.running) refresh()
  }

  // Asks the core for the current view, passing on the settings that shape its
  // buttons; while a run is going, one more run follows when it ends.
  function refresh() {
    if (statusProcess.running) {
      _refreshPending = true
      return
    }
    _refreshPending = false
    _statusPreview = previewName
    var args = ["status", "--timeout=20"]
    var options = { "--preview": previewName, "--terminal": guidedTerminal, "--sync-folder": syncFolder,
                    "--backup-folder": backupFolder }
    for (var name in options) if (options[name] !== "") args.push(name + "=" + options[name])
    if (syncLogOn && fastRefresh) args.push("--sync-log")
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
    actions = data.actions || ({})
    actionsOff = String(data.actionsOff || "")
    anyRunning = data.anyRunning === true
    usageText = String(data.usageText || "")
    storageLevel = Number(data.storageLevel || 0)
    transfersText = String(data.transfersText || "")
    var log = data.syncLog || ({})
    syncLogShown = log.shown === true
    syncLogShowLabel = String(log.showLabel || "")
    syncLogHideLabel = String(log.hideLabel || "")
    syncLogHint = String(log.hint || "")
    syncLogSections = log.sections || []
    syncLogEmptyText = String(log.emptyText || "")
    syncs = data.syncs || []
    backups = data.backups || []
    issues = data.issues || []
    issuesMoreText = String(data.issuesMoreText || "")
    error = String(data.error || "")
    var notices = data.notices || []
    for (var i = 0; i < notices.length; i++) {
      noticeArrived(notices[i])
    }
  }

  // Shows the state as unknown because the core could not run or its output
  // could not be read; DETAIL says why, when it is known.
  function applyFailure(detail) {
    var text = "Could not read MEGA status" + (detail ? ": " + detail : "")
    applyView({ ok: false, kind: "unknown", kindText: text, error: text, badgeColour: "orange" })
  }

  // Shows the MEGA status as of the saved state `name` (see fixtures/), or
  // the live state again when `name` is empty.
  function preview(name) {
    previewName = String(name || "")
    refresh()
  }

  // Shows TEXT as the panel's action status for a few seconds.
  function showActionStatus(text) {
    actionStatus = text
    actionStatusTimer.restart()
  }

  // Runs BUTTON, one of the core's buttons: its `args` as given, through the
  // core, after any that are still running; the state is read again after it
  // unless the button's `refresh` is false. While the view says buttons are
  // off, shows that instead. A button that opens a guided dialog starts the
  // refreshing that follows it once the dialog has been opened.
  function runButton(button) {
    if (!button || !button.args || button.args.length === 0) return
    if (actionsOff !== "") {
      showActionStatus(actionsOff)
      return
    }
    _queue = _queue.concat([button])
    if (!controlProcess.running) runNext()
  }

  // Pauses every sync while any is running, otherwise resumes them all.
  function toggleAll() { runButton(actions.toggleAll) }

  // Starts the next queued button, or refreshes when none is left and one of
  // them changed something.
  function runNext() {
    if (_queue.length === 0) {
      _current = null
      if (_changed) {
        _changed = false
        refresh()
        settleTimer.restart()
      }
      return
    }
    _current = _queue[0]
    _queue = _queue.slice(1)
    if (_current.refresh !== false) _changed = true
    controlProcess.command = core(_current.args.map(String))
    controlProcess.running = true
  }

  Timer {
    interval: root.fastRefresh ? 3000 : root.refreshIntervalSec * 1000
    repeat: true
    running: root.configured
    onTriggered: root.tick()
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
    onTriggered: root.tick()
  }

  Timer {
    // A guided dialog runs in its own terminal; keep checking while it is open.
    id: guidedRefresh
    property int ticks: 0
    interval: 5000
    repeat: true
    onTriggered: {
      ticks += 1
      root.tick()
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
      else root.applyFailure(String(statusErr.text || "").trim() || (exitCode !== 0 ? "exit code " + exitCode : ""))
      if (root._refreshPending) Qt.callLater(root.refresh)
    }
  }

  Process {
    id: controlProcess
    stdout: StdioCollector { id: controlOut; waitForEnd: true }
    stderr: StdioCollector { id: controlErr; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) root.showActionStatus(String(controlErr.text || "").trim() || "MEGA command failed")
      else if (root._current && root._current.dialog === true) {
        guidedRefresh.ticks = 0
        guidedRefresh.restart()
      }
      root.runNext()
    }
  }
}

// main.qml: the MEGA Plasma widget: MEGAcmd's state and actions in the panel.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.notification

// Polls the shared core (megacmd/bin/megacmd-applet status, bundled in the
// package) for the account, syncs, backups and what they mean, shows the
// notifications the core hands it, and runs the core's actions for the
// popup. Refreshes every 3 seconds while the popup is open and every
// `refreshIntervalSec` otherwise. The hidden setting `previewName` shows a
// saved state instead; actions are refused then.
PlasmoidItem {
    id: root

    // Shown until the first status arrives: nothing known yet, nothing offered.
    property var view: ({ ok: false, kind: "unknown", kindText: "", offer: "", syncs: [], backups: [], actions: {} })
    property string shownJson: ""
    property string actionStatus: ""
    property string armedKey: ""
    property bool statusRunning: false
    property bool statusPending: false
    // Whether the sync log is on. Kept in memory only; off at start.
    property bool syncLog: false

    readonly property string coreDir: decodeURIComponent(String(Qt.resolvedUrl("../megacmd")).replace(/^file:\/\//, ""))
    readonly property string previewName: String(Plasmoid.configuration.previewName || "")
    readonly property bool showAccount: view.ok === true && view.loggedIn === true

    // The Breeze status icon of each state the core names, for the overall
    // state and the rows.
    readonly property var stateIcons: ({
        missing: "state-warning", unknown: "state-information",
        stopped: "state-offline", off: "state-offline", error: "state-error", warning: "state-warning",
        paused: "state-pause", syncing: "state-sync", synced: "state-ok", pending: "backup"
    })

    // The icon of each notice icon the core names.
    readonly property var noticeIcons: ({ error: "state-error", off: "state-offline", cloud: "cloudstatus" })

    Plasmoid.icon: "cloudstatus"
    Plasmoid.status: view.attention === true ? PlasmaCore.Types.NeedsAttentionStatus : PlasmaCore.Types.ActiveStatus
    toolTipMainText: i18n("MEGA")
    toolTipSubText: view.kindText || ""
    toolTipTextFormat: Text.PlainText
    compactRepresentation: CompactRepresentation {}
    fullRepresentation: FullRepresentation {}

    onExpandedChanged: if (expanded) refresh()

    Connections {
        target: Plasmoid.configuration
        function onMegacmdDirChanged() { settingsTimer.restart() }
        function onPreviewNameChanged() { settingsTimer.restart() }
        function onRefreshIntervalSecChanged() { settingsTimer.restart() }
        function onTerminalChanged() { settingsTimer.restart() }
        function onSyncFolderChanged() { settingsTimer.restart() }
        function onBackupFolderChanged() { settingsTimer.restart() }
    }

    // ARG quoted for the shell the executable engine runs commands in.
    function shellQuote(arg) {
        return "'" + String(arg).replace(/'/g, "'\\''") + "'"
    }

    // TEXT escaped, so the notification server shows it as plain text.
    function plainText(text) {
        return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    }

    // Runs the core's command line with ARGS; DONE(exitCode, stdout, stderr)
    // follows. False, with nothing run, while the same command line is still
    // running.
    function core(args, done) {
        var dir = Plasmoid.configuration.megacmdDir
        var folder = dir ? ["--megacmd-dir=" + dir] : []
        var command = ["python3", "-I", coreDir + "/bin/megacmd-applet"].concat(folder, args).map(shellQuote).join(" ")
        if (command in runner.callbacks) return false
        runner.callbacks[command] = done
        runner.connectSource(command)
        return true
    }

    // The text shown when the core could not run or its output could not be
    // read, with DETAIL after it when there is one.
    function failedText(detail) {
        var text = i18n("Could not read MEGA status")
        return detail ? text + ": " + detail : text
    }

    // The view shown when the core itself could not run or printed no view.
    function failedView(text) {
        return { ok: false, kind: "unknown", kindText: text, badgeColour: "orange", offer: "", syncs: [], backups: [],
                 actions: {}, attention: false, actionsOff: "" }
    }

    // The view from a finished status run, or a failed view when there is none.
    function readView(exitCode, stdout, stderr) {
        if (exitCode !== 0) return failedView(failedText(stderr.trim() || i18n("exit code %1", exitCode)))
        try {
            return JSON.parse(stdout)
        } catch (e) {
            return failedView(failedText(String(e)))
        }
    }

    // Reads the state from the core and shows it. One run at a time: a
    // refresh asked for meanwhile runs once when it ends, and a result for
    // a preview setting no longer in effect is not shown, though its
    // notices are.
    function refresh() {
        if (statusRunning) {
            statusPending = true
            return
        }
        statusRunning = true
        var preview = previewName
        var args = ["status", "--timeout", "20"]
        if (preview !== "") args.push("--preview=" + preview)
        if (expanded && syncLog) args.push("--sync-log")
        var settings = { terminal: "--terminal=", syncFolder: "--sync-folder=", backupFolder: "--backup-folder=" }
        for (var name in settings) {
            var value = Plasmoid.configuration[name]
            if (value) args.push(settings[name] + value)
        }
        var started = core(args, function(exitCode, stdout, stderr) {
            statusRunning = false
            var data = readView(exitCode, stdout, stderr)
            var notices = data.notices || []
            delete data.notices
            if (preview === previewName) showView(data)
            for (var i = 0; i < notices.length; i++) notify(notices[i])
            if (statusPending) {
                statusPending = false
                refresh()
            }
        })
        if (!started) statusRunning = false
    }

    // Replaces the view only when it changed, so the popup is not rebuilt
    // on every refresh.
    function showView(data) {
        var json = JSON.stringify(data)
        if (json === shownJson) return
        shownJson = json
        view = data
    }

    // Shows a notice from the core; activating it opens the popup.
    function notify(notice) {
        var title = String(notice.title)
        noticeComponent.createObject(root, {
            title: title,
            text: plainText(String(notice.body)),
            iconName: noticeIcons[notice.icon] || noticeIcons.error,
            urgency: notice.urgency === "critical" ? Notification.HighUrgency : Notification.NormalUrgency
        }).sendEvent()
    }

    // Turns the sync log on or off and refreshes at once.
    function toggleSyncLog() {
        syncLog = !syncLog
        refresh()
    }

    function showActionStatus(text) {
        actionStatus = text
        actionStatusTimer.restart()
    }

    // Runs the view's BUTTON through the core as given. Refused, with the
    // view's note in the popup, while a preview is shown. When the button
    // opens a guided dialog and the core started it, the state is then
    // checked now and then, as the dialog runs on its own. Unless the button
    // says its command leaves MEGAcmd's state alone (`refresh` false),
    // refreshes at once and again a little later, as MEGAcmd applies changes
    // after a moment.
    function runButton(button) {
        if (view.actionsOff) {
            showActionStatus(view.actionsOff)
            return
        }
        core(button.args, function(exitCode, stdout, stderr) {
            if (exitCode !== 0) showActionStatus(stderr.trim() || i18n("MEGA command failed"))
            else if (button.dialog) {
                guidedRefresh.checks = 0
                guidedRefresh.restart()
            }
            if (button.refresh === false) return
            refresh()
            settleTimer.restart()
        })
    }

    // The first press of a remove BUTTON arms the item KEY for a few
    // seconds and shows the button's confirm text; a second press while
    // armed runs it.
    function confirmRemove(key, button) {
        if (view.actionsOff) {
            showActionStatus(view.actionsOff)
        } else if (armedKey === key) {
            disarm()
            runButton(button)
        } else {
            armedKey = key
            armTimer.restart()
        }
    }

    function disarm() {
        armTimer.stop()
        armedKey = ""
    }

    P5Support.DataSource {
        id: runner
        engine: "executable"
        property var callbacks: ({})
        onNewData: function(source, data) {
            var done = callbacks[source]
            delete callbacks[source]
            disconnectSource(source)
            if (done) done(data["exit code"], String(data.stdout || ""), String(data.stderr || ""))
        }
    }

    // Stops the core processes still running.
    Component.onDestruction: {
        for (var source in runner.callbacks) runner.disconnectSource(source)
    }

    Component {
        id: noticeComponent
        Notification {
            componentName: "plasma_workspace"
            eventId: "notification"
            autoDelete: true
            defaultAction: NotificationAction {
                label: i18n("Open")
                onActivated: root.expanded = true
            }
        }
    }

    Timer {
        interval: root.expanded ? 3000 : Math.max(10, Plasmoid.configuration.refreshIntervalSec) * 1000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Timer {
        id: settingsTimer
        interval: 1000
        onTriggered: root.refresh()
    }

    Timer {
        id: settleTimer
        interval: 2000
        onTriggered: root.refresh()
    }

    Timer {
        id: armTimer
        interval: 4000
        onTriggered: root.armedKey = ""
    }

    Timer {
        id: guidedRefresh
        property int checks: 0
        interval: 5000
        repeat: true
        onTriggered: {
            checks += 1
            root.refresh()
            if (checks >= 60) stop()
        }
    }

    Timer {
        id: actionStatusTimer
        interval: 4000
        onTriggered: root.actionStatus = ""
    }
}

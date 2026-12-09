// FullRepresentation.qml: the MEGA widget's popup.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami

// The overall state with a switch that pauses or resumes all syncing, the
// account's storage and transfers, the files that are not syncing with
// their buttons, the sync log when it is on, the sync folders and backups
// with their buttons, and the actions to add more. Otherwise the state and,
// when the core offers one, a button that logs in or starts MEGAcmd.
PlasmaExtras.Representation {
    id: full

    Layout.minimumWidth: Kirigami.Units.gridUnit * 24
    Layout.preferredWidth: Kirigami.Units.gridUnit * 24
    Layout.minimumHeight: Kirigami.Units.gridUnit * 26
    collapseMarginsHint: true

    header: PlasmaExtras.PlasmoidHeading {
        RowLayout {
            anchors.fill: parent

            Kirigami.Icon {
                source: root.stateIcons[root.view.kind] || "state-information"
                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
            }
            ColumnLayout {
                spacing: 0
                Layout.fillWidth: true
                Kirigami.Heading {
                    level: 3
                    text: i18n("MEGA")
                }
                PlasmaComponents3.Label {
                    text: root.view.kindText || ""
                    textFormat: Text.PlainText
                    opacity: 0.7
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
            }
            PlasmaComponents3.Switch {
                visible: root.showAccount && root.view.actions.toggleAll
                checked: root.view.anyRunning === true
                text: i18n("Syncing")
                PlasmaComponents3.ToolTip.text: root.view.actions.toggleAll ? root.view.actions.toggleAll.hint : ""
                PlasmaComponents3.ToolTip.visible: hovered && PlasmaComponents3.ToolTip.text !== ""
                onToggled: {
                    root.runButton(root.view.actions.toggleAll)
                    // Pressing the switch replaces the binding; the core's state decides.
                    checked = Qt.binding(() => root.view.anyRunning === true)
                }
            }
            PlasmaComponents3.ToolButton {
                icon.name: "view-refresh"
                display: PlasmaComponents3.AbstractButton.IconOnly
                text: i18n("Refresh")
                onClicked: root.refresh()
                PlasmaComponents3.ToolTip.text: text
                PlasmaComponents3.ToolTip.visible: hovered
            }
        }
    }

    PlasmaComponents3.ScrollView {
        id: scroll
        anchors.fill: parent
        PlasmaComponents3.ScrollBar.horizontal.policy: PlasmaComponents3.ScrollBar.AlwaysOff
        contentWidth: availableWidth

        ColumnLayout {
            id: content
            width: scroll.availableWidth - 2 * Kirigami.Units.largeSpacing
            x: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            PlasmaExtras.PlaceholderMessage {
                visible: !root.showAccount && root.view.actions.offer
                Layout.fillWidth: true
                iconName: root.stateIcons[root.view.kind] || "state-information"
                text: root.view.offerText || ""
                explanation: root.view.offerHint || ""
                helpfulAction: Kirigami.Action {
                    icon.name: "network-connect"
                    text: root.view.offerText || ""
                    onTriggered: root.runButton(root.view.actions.offer)
                }
            }
            // The state in full when there is nothing to offer, e.g. why it
            // could not be read.
            PlasmaComponents3.Label {
                visible: !root.showAccount && !root.view.actions.offer && text !== ""
                text: root.view.kindText || ""
                textFormat: Text.PlainText
                Layout.fillWidth: true
                wrapMode: Text.Wrap
            }

            PlasmaComponents3.Label {
                visible: root.showAccount
                text: root.view.email || ""
                textFormat: Text.PlainText
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
            PlasmaComponents3.Label {
                visible: root.showAccount && text !== ""
                text: root.view.usageText ? i18n("Stored: %1", root.view.usageText) : ""
                textFormat: Text.PlainText
                color: root.view.storageLevel > 0 ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.textColor
                Layout.fillWidth: true
            }
            PlasmaComponents3.Label {
                visible: root.showAccount && text !== ""
                text: root.view.transfersText || ""
                textFormat: Text.PlainText
                opacity: 0.7
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
            }

            PlasmaComponents3.Button {
                visible: root.showAccount && root.view.syncLog !== undefined
                flat: true
                icon.name: "view-list-details"
                text: !root.view.syncLog ? ""
                      : root.syncLog ? root.view.syncLog.hideLabel : root.view.syncLog.showLabel
                onClicked: root.toggleSyncLog()
                PlasmaComponents3.ToolTip.text: root.view.syncLog ? root.view.syncLog.hint : ""
                PlasmaComponents3.ToolTip.visible: hovered && PlasmaComponents3.ToolTip.text !== ""
            }
            Repeater {
                model: root.showAccount && root.syncLog && root.view.syncLog && root.view.syncLog.shown
                       ? root.view.syncLog.sections : []
                ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 0
                    Kirigami.Heading {
                        level: 4
                        text: modelData.title
                        textFormat: Text.PlainText
                        Layout.topMargin: Kirigami.Units.largeSpacing
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                    Repeater {
                        model: modelData.rows
                        ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 0
                            PlasmaComponents3.Label {
                                text: modelData.title
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                elide: Text.ElideMiddle
                            }
                            PlasmaComponents3.Label {
                                text: modelData.meta
                                textFormat: Text.PlainText
                                opacity: 0.7
                                font: Kirigami.Theme.smallFont
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }
                    }
                    PlasmaComponents3.Label {
                        visible: text !== ""
                        text: modelData.moreText || ""
                        textFormat: Text.PlainText
                        opacity: 0.7
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                }
            }
            PlasmaComponents3.Label {
                visible: root.showAccount && root.syncLog && text !== ""
                text: root.view.syncLog && root.view.syncLog.shown ? root.view.syncLog.emptyText || "" : ""
                textFormat: Text.PlainText
                opacity: 0.7
                Layout.fillWidth: true
                wrapMode: Text.Wrap
            }

            Kirigami.Heading {
                visible: root.showAccount && issues.count > 0
                level: 4
                text: i18n("Not syncing")
                Layout.topMargin: Kirigami.Units.largeSpacing
            }
            Repeater {
                id: issues
                model: root.showAccount && root.view.issues ? root.view.issues : []
                ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 0
                    PlasmaComponents3.Label {
                        text: modelData.title
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        elide: Text.ElideMiddle
                    }
                    PlasmaComponents3.Label {
                        text: modelData.syncTitle
                        textFormat: Text.PlainText
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                        Layout.fillWidth: true
                        elide: Text.ElideMiddle
                    }
                    Repeater {
                        model: [modelData.text].concat(modelData.lines || []).filter(function(line) { return line })
                        PlasmaComponents3.Label {
                            required property string modelData
                            text: modelData
                            textFormat: Text.PlainText
                            opacity: 0.7
                            font: Kirigami.Theme.smallFont
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                        }
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing
                        Repeater {
                            model: modelData.actions
                            PlasmaComponents3.Button {
                                required property var modelData
                                text: modelData.label
                                onClicked: root.runButton(modelData)
                                PlasmaComponents3.ToolTip.text: modelData.hint
                                PlasmaComponents3.ToolTip.visible: hovered && modelData.hint !== ""
                            }
                        }
                    }
                }
            }
            PlasmaComponents3.Label {
                visible: root.showAccount && text !== ""
                text: root.view.issuesMoreText || ""
                textFormat: Text.PlainText
                opacity: 0.7
                Layout.fillWidth: true
                wrapMode: Text.Wrap
            }

            Kirigami.Heading {
                visible: root.showAccount
                level: 4
                text: i18n("Sync folders")
                Layout.topMargin: Kirigami.Units.largeSpacing
            }
            Repeater {
                model: root.showAccount ? root.view.syncs : []
                ItemRow {
                    required property var modelData
                    Layout.fillWidth: true
                    armed: modelData.key === root.armedKey
                    iconName: root.stateIcons[modelData.kind] || "state-information"
                    title: modelData.title
                    meta: modelData.meta
                    toggleIcon: modelData.paused ? "media-playback-start" : "media-playback-pause"
                    toggle: modelData.actions.toggle
                    open: modelData.actions.open
                    remove: modelData.actions.remove
                    onToggled: root.runButton(modelData.actions.toggle)
                    onOpened: root.runButton(modelData.actions.open)
                    onRemoved: root.confirmRemove(modelData.key, modelData.actions.remove)
                }
            }
            PlasmaComponents3.Button {
                visible: root.showAccount && root.view.actions.addSync
                icon.name: "list-add"
                text: root.view.actions.addSync ? root.view.actions.addSync.label : ""
                onClicked: root.runButton(root.view.actions.addSync)
                PlasmaComponents3.ToolTip.text: root.view.actions.addSync ? root.view.actions.addSync.hint : ""
                PlasmaComponents3.ToolTip.visible: hovered
            }

            Kirigami.Heading {
                visible: root.showAccount
                level: 4
                text: i18n("Backups")
                Layout.topMargin: Kirigami.Units.largeSpacing
            }
            Repeater {
                model: root.showAccount ? root.view.backups : []
                ItemRow {
                    required property var modelData
                    Layout.fillWidth: true
                    armed: modelData.key === root.armedKey
                    iconName: root.stateIcons[modelData.kind] || "backup"
                    title: modelData.title
                    meta: modelData.meta
                    toggleIcon: "configure"
                    toggle: modelData.actions.edit
                    open: modelData.actions.open
                    remove: modelData.actions.remove
                    onToggled: root.runButton(modelData.actions.edit)
                    onOpened: root.runButton(modelData.actions.open)
                    onRemoved: root.confirmRemove(modelData.key, modelData.actions.remove)
                }
            }
            PlasmaComponents3.Button {
                visible: root.showAccount && root.view.actions.addBackup
                icon.name: "list-add"
                text: root.view.actions.addBackup ? root.view.actions.addBackup.label : ""
                onClicked: root.runButton(root.view.actions.addBackup)
                PlasmaComponents3.ToolTip.text: root.view.actions.addBackup ? root.view.actions.addBackup.hint : ""
                PlasmaComponents3.ToolTip.visible: hovered
            }

            PlasmaComponents3.Button {
                visible: root.showAccount && root.view.actions.openWeb
                icon.name: "internet-services"
                text: root.view.actions.openWeb ? root.view.actions.openWeb.label : ""
                onClicked: root.runButton(root.view.actions.openWeb)
                PlasmaComponents3.ToolTip.text: root.view.actions.openWeb ? root.view.actions.openWeb.hint : ""
                PlasmaComponents3.ToolTip.visible: hovered
                Layout.topMargin: Kirigami.Units.largeSpacing
            }

            PlasmaComponents3.Label {
                visible: text !== ""
                text: root.actionStatus !== "" ? root.actionStatus
                                               : (root.view.ok === true ? root.view.error || "" : "")
                textFormat: Text.PlainText
                color: Kirigami.Theme.neutralTextColor
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
            }
        }
    }
}

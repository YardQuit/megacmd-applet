// ItemRow.qml: one sync folder or backup in the MEGA widget's popup.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

// A status icon, the folder pair and its second line, and buttons for the
// row's main action (`toggle`), opening its local folder and removing it.
// `removed` is signalled on every press of the remove button; `armed` shows
// that button asking for confirmation.
RowLayout {
    id: row

    property string iconName: ""
    property string title: ""
    property string meta: ""
    property string toggleIcon: ""
    property bool armed: false
    // The core's buttons ({label, hint, confirm, ...}) for the row.
    property var toggle: ({ label: "", hint: "" })
    property var open: ({ label: "", hint: "" })
    property var remove: ({ label: "", hint: "", confirm: "" })

    signal toggled()
    signal opened()
    signal removed()

    spacing: Kirigami.Units.smallSpacing

    Kirigami.Icon {
        source: row.iconName
        Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
        Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
        Layout.alignment: Qt.AlignVCenter
    }
    ColumnLayout {
        spacing: 0
        Layout.fillWidth: true
        PlasmaComponents3.Label {
            text: row.title
            textFormat: Text.PlainText
            Layout.fillWidth: true
            elide: Text.ElideMiddle
        }
        PlasmaComponents3.Label {
            text: row.meta
            textFormat: Text.PlainText
            opacity: 0.7
            font: Kirigami.Theme.smallFont
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
    }
    PlasmaComponents3.ToolButton {
        icon.name: row.toggleIcon
        display: PlasmaComponents3.AbstractButton.IconOnly
        text: row.toggle.label
        onClicked: row.toggled()
        PlasmaComponents3.ToolTip.text: row.toggle.hint
        PlasmaComponents3.ToolTip.visible: hovered
    }
    PlasmaComponents3.ToolButton {
        icon.name: "folder-open"
        display: PlasmaComponents3.AbstractButton.IconOnly
        text: row.open.label
        onClicked: row.opened()
        PlasmaComponents3.ToolTip.text: row.open.hint
        PlasmaComponents3.ToolTip.visible: hovered
    }
    PlasmaComponents3.ToolButton {
        icon.name: row.armed ? "dialog-ok-apply" : "edit-delete"
        display: row.armed ? PlasmaComponents3.AbstractButton.TextBesideIcon : PlasmaComponents3.AbstractButton.IconOnly
        text: row.armed ? row.remove.confirm : row.remove.label
        onClicked: row.removed()
        PlasmaComponents3.ToolTip.text: row.armed ? row.remove.confirm : row.remove.hint
        PlasmaComponents3.ToolTip.visible: hovered
    }
}

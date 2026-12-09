// Panel.qml: MEGA bar widget with sync and backup panel.
// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import "../qml"
import "../qml/Glyphs.js" as Glyphs

// Bar icon showing MEGAcmd's overall state, and a keyboard-navigable panel to
// pause, resume, add and remove syncs and backups. Left click opens the
// panel, right click pauses or resumes all syncing, middle click refreshes.
// In the panel, Enter or Space runs a row's main action; "o" opens its
// folder, "s" opens a backup's settings, Delete or "x" twice removes it, "p"
// pauses or resumes all syncing, "r" refreshes.
//
// Every bar's panel shows the one shared state of the plugin's service
// (Service.qml), which the shell loads once.
//
// IPC target "yardquit.mega": open, close, show, hide, toggle, refresh,
// status, and preview NAME / live to show a saved state from fixtures/.
Panel {
  id: root
  moduleName: "yardquit.mega"
  ipcTarget: "yardquit.mega"
  manageIpc: false

  // The plugin's service, or `offline` until the shell has loaded it.
  property var mega: offline

  // The panel's scrolling area, null until the panel first opens.
  readonly property Item panelFlick: panel.loadedContent ? panel.loadedContent.panelFlick : null

  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property string kind: mega.kind
  // Theme colours by name, for the state badges the shared core names.
  readonly property var stateColors: ({
    red: themeColors.red, orange: themeColors.orange, yellow: themeColors.yellow,
    blue: themeColors.blue, green: themeColors.green
  })
  readonly property color badgeColor: stateColors[mega.badgeColour] || foreground
  readonly property color panelBackground: Color.popups.background

  // The keyboard cursor over the rows, and what each row does.
  readonly property PanelNavigator nav: PanelNavigator {
    mega: root.mega
    flick: root.panelFlick
    scrollMargin: Style.space(6)
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onOpenedChanged: {
    if (opened && mega === offline) findService()
    mega.setPanelOpen(root, opened)
    if (!opened) return
    nav.reset()
    if (panelFlick) panelFlick.contentY = 0
    Qt.callLater(function() { if (panel.loadedContent) panel.loadedContent.forceActiveFocus() })
  }
  onSettingsChanged: mega.configure(settings)
  Component.onCompleted: findService()
  Component.onDestruction: mega.setPanelOpen(root, false)

  // Looks up the plugin's service and hands it this widget's settings; until
  // the shell has loaded it, `serviceRetry` keeps looking, less and less often.
  function findService() {
    var service = bar && bar.shell ? bar.shell.serviceFor("yardquit.mega") : null
    if (!service) {
      serviceRetry.start()
      return
    }
    serviceRetry.stop()
    mega = service
    mega.configure(settings)
    if (opened) mega.setPanelOpen(root, true)
  }

  Timer {
    id: serviceRetry
    interval: 1000
    repeat: true
    onTriggered: {
      interval = Math.min(interval * 2, 60000)
      root.findService()
    }
  }

  // Stands in for the service until it is loaded: shows that, and does nothing.
  QtObject {
    id: offline
    readonly property bool ready: false
    readonly property string email: ""
    readonly property var syncs: []
    readonly property var backups: []
    readonly property var issues: []
    readonly property string issuesMoreText: ""
    readonly property string usageText: ""
    readonly property int storageLevel: 0
    readonly property string transfersText: ""
    readonly property string syncLogLabel: ""
    readonly property string syncLogHint: ""
    readonly property bool syncLogVisible: false
    readonly property var syncLogSections: []
    readonly property string syncLogEmptyText: ""
    function toggleSyncLog() {}
    readonly property bool ok: false
    readonly property string error: ""
    readonly property string actionStatus: ""
    readonly property string kind: "unknown"
    readonly property string kindText: "MEGA service not loaded"
    readonly property string badgeColour: "orange"
    readonly property string offer: ""
    readonly property string offerText: ""
    readonly property string offerHint: ""
    readonly property bool anyRunning: false
    readonly property bool busy: false
    function configure(settings) {}
    function setPanelOpen(panel, open) {}
    function refresh() {}
    function preview(name) {}
    readonly property var actions: ({})
    readonly property string actionsOff: ""
    function toggleAll() {}
    function runButton(button) {}
  }

  ShellIpc {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): string { mega.refresh(); return "ok" }
    function status(): string { return mega.kindText }
    function preview(name: string): string { mega.preview(name); return "preview " + name }
    function live(): string { mega.preview(""); return "live" }
  }

  ThemePalette { id: themeColors }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // The cloud is the button's own glyph, so the bar sizes it like its other
    // icons; the badge sits on top and takes no part in that sizing.
    text: Glyphs.ICON_CLOUD
    tooltipText: mega.kindText !== "" ? "MEGA: " + mega.kindText : "MEGA"
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) mega.toggleAll()
      else if (buttonCode === Qt.MiddleButton) mega.refresh()
      else root.toggle()
    }
  }

  StateBadge {
    width: Math.round(button.glyphPaintedHeight * 0.75)
    x: (button.width + button.glyphPaintedWidth) / 2 - width * 0.55
    y: (button.height + button.glyphPaintedHeight) / 2 - width * 0.6
    visible: button.glyphPaintedWidth > 0
    kind: root.kind
    badgeColor: root.badgeColor
    ringColor: root.bar ? root.bar.background : Color.bar.background
    fontFamily: root.fontFamily
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(620))

    content: PanelKeyCatcher {
      property alias panelFlick: panelFlick
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        if (dy !== 0 || !root.nav.cursorActive) root.nav.move(dy)
      }
      onActivateRequested: root.nav.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onDeleteRequested: root.nav.removeCursor()
      onTextKey: function(t, modifiers) {
        if (!(modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) root.nav.handleText(t)
      }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          width: panelFlick.width
          spacing: Style.space(12)

          Item {
            id: header
            width: parent.width
            implicitHeight: hero.implicitHeight
            readonly property string target: "header"
            readonly property bool ringVisible: root.nav.hasCursor("header")

            PanelHero {
              id: hero
              width: parent.width
              title: "MEGA"
              meta: mega.kindText
              detail: mega.ready ? mega.email : ""
              foreground: root.foreground
              fontFamily: root.fontFamily
              iconComponent: Component {
                MegaIcon {
                  size: Style.font.display
                  kind: root.kind
                  color: root.foreground
                  badgeColor: root.badgeColor
                  ringColor: root.panelBackground
                  fontFamily: root.fontFamily
                }
              }
              trailingControl: Component {
                ToggleSwitch {
                  id: syncSwitch
                  visible: root.nav.targets.indexOf("header") >= 0
                  checked: mega.anyRunning
                  busy: mega.busy
                  hasCursor: header.ringVisible
                  foreground: hero.foreground
                  onHovered: function(on) { if (on) root.nav.setCursor("header") }
                  onToggled: mega.toggleAll()

                  PanelToolTip {
                    visible: syncSwitch.containsMouse
                    text: mega.actions.toggleAll ? mega.actions.toggleAll.label : ""
                    fontFamily: hero.fontFamily
                  }
                }
              }
            }
          }

          // The panel's header shows the state upper-cased and cut short, so
          // an unreadable state's reason is repeated here in full.
          Text {
            readonly property string note: mega.actionStatus !== "" ? mega.actionStatus : mega.error
            textFormat: Text.PlainText
            visible: note !== ""
            width: parent.width
            text: note
            color: root.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.Wrap
          }

          ActionRow {
            visible: !mega.ready && !!mega.actions.offer
            width: parent.width
            target: "login"
            title: mega.offerText
            meta: mega.offerHint
            button: mega.actions.offer
          }

          Column {
            visible: mega.ready
            width: parent.width
            spacing: Style.spacing.labelGap

            InfoPair {
              label: "Stored"
              value: mega.usageText
              valueColor: mega.storageLevel > 0 ? root.urgent : root.foreground
            }

            Text {
              textFormat: Text.PlainText
              visible: text !== ""
              width: parent.width
              text: mega.transfersText
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              elide: Text.ElideRight
            }
          }

          ActionRow {
            visible: mega.ready
            width: parent.width
            target: "syncLog"
            title: mega.syncLogLabel
            meta: mega.syncLogHint
          }

          Column {
            visible: mega.ready && mega.syncLogVisible
            width: parent.width
            spacing: Style.space(6)

            Repeater {
              model: mega.syncLogSections

              Column {
                id: logSection
                required property var modelData
                width: parent.width
                spacing: Style.space(4)

                PanelSectionHeader {
                  text: String(logSection.modelData.title || "")
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                }

                Repeater {
                  model: logSection.modelData.rows || []

                  RowTexts {
                    required property var modelData
                    width: parent.width
                    title: String(modelData.title || "")
                    meta: String(modelData.meta || "")
                    titleElide: Text.ElideMiddle
                  }
                }

                Text {
                  textFormat: Text.PlainText
                  visible: text !== ""
                  width: parent.width
                  text: String(logSection.modelData.moreText || "")
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              visible: text !== ""
              width: parent.width
              text: mega.syncLogEmptyText
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.Wrap
            }
          }

          PanelSeparator { visible: mega.ready; foreground: root.foreground }

          Column {
            visible: mega.ready && mega.issues.length > 0
            width: parent.width
            spacing: Style.space(6)

            PanelSectionHeader {
              text: root.nav.headings.issues
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Repeater {
              model: mega.issues
              IssueBlock {
                required property var modelData
                width: parent.width
                issue: modelData
              }
            }

            Text {
              textFormat: Text.PlainText
              visible: text !== ""
              width: parent.width
              text: mega.issuesMoreText
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.Wrap
            }
          }

          PanelSeparator { visible: mega.ready && mega.issues.length > 0; foreground: root.foreground }

          Column {
            visible: mega.ready
            width: parent.width
            spacing: Style.space(6)

            PanelSectionHeader {
              text: root.nav.headings.syncs
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Repeater {
              model: mega.syncs
              ItemRow {
                required property var modelData
                required property int index
                width: parent.width
                target: modelData.key
                actions: modelData.actions
                paused: modelData.paused
                iconKind: modelData.kind
                iconColour: modelData.badgeColour
                title: modelData.title
                meta: modelData.meta
              }
            }

            ActionRow {
              width: parent.width
              target: "addSync"
              button: mega.actions.addSync
            }
          }

          PanelSeparator { visible: mega.ready; foreground: root.foreground }

          Column {
            visible: mega.ready
            width: parent.width
            spacing: Style.space(6)

            PanelSectionHeader {
              text: root.nav.headings.backups
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Repeater {
              model: mega.backups
              ItemRow {
                required property var modelData
                required property int index
                width: parent.width
                target: modelData.key
                actions: modelData.actions
                glyph: Glyphs.ICON_BACKUP
                glyphColor: root.stateColors[modelData.badgeColour] || root.foreground
                title: modelData.title
                meta: modelData.meta
              }
            }

            ActionRow {
              width: parent.width
              target: "addBackup"
              button: mega.actions.addBackup
            }
          }

          PanelSeparator { visible: mega.ready; foreground: root.foreground }

          ActionRow {
            visible: mega.ready
            width: parent.width
            target: "web"
            button: mega.actions.openWeb
          }
        }
      }
    }
  }

  // A row with a single action, such as "Add sync…".
  component ActionRow: CursorSurface {
    id: actionRow
    property string target: ""
    // The core's button this row runs; the row shows its label and hint
    // unless given a title and meta.
    property var button: null
    property string glyph: Glyphs.ACTION[target] || ""
    property string title: button ? String(button.label || "") : ""
    property string meta: button ? String(button.hint || "") : ""

    hasCursor: root.nav.hasCursor(target)
    foreground: root.foreground
    implicitHeight: actionContent.implicitHeight + Style.spacing.rowPaddingX

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: root.nav.setCursor(actionRow.target)
      onClicked: root.nav.activate(actionRow.target)
    }

    RowLayout {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(8)

      Text {
        textFormat: Text.PlainText
        text: actionRow.glyph
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
        Layout.alignment: Qt.AlignVCenter
      }

      RowTexts {
        id: actionContent
        title: actionRow.title
        meta: actionRow.meta
      }
    }
  }

  // A sync or backup row with its own buttons.
  component ItemRow: CursorSurface {
    id: itemRow
    property string target: ""
    // The sync's or backup's buttons {toggle, edit, open, remove}.
    property var actions: null
    // True for a paused sync, whose toggle resumes it.
    property bool paused: false
    property string iconKind: ""
    property string iconColour: ""
    property string glyph: ""
    property color glyphColor: root.foreground
    property string title: ""
    property string meta: ""
    readonly property bool armed: root.nav.pendingRemove === target

    hasCursor: root.nav.hasCursor(target)
    foreground: root.foreground
    implicitHeight: itemContent.implicitHeight + Style.spacing.rowPaddingX

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      onEntered: root.nav.setCursor(itemRow.target)
    }

    RowLayout {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(6)
      spacing: Style.space(8)

      MegaIcon {
        visible: itemRow.iconKind !== ""
        size: Style.font.icon
        kind: itemRow.iconKind
        color: root.foreground
        badgeColor: root.stateColors[itemRow.iconColour] || root.foreground
        ringColor: root.panelBackground
        fontFamily: root.fontFamily
        Layout.alignment: Qt.AlignVCenter
      }

      Text {
        visible: itemRow.iconKind === ""
        textFormat: Text.PlainText
        text: itemRow.glyph
        color: itemRow.glyphColor
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
        Layout.alignment: Qt.AlignVCenter
      }

      RowTexts {
        id: itemContent
        title: itemRow.title
        titleElide: Text.ElideMiddle
        meta: itemRow.armed ? itemRow.actions.remove.confirm : itemRow.meta
        metaColor: itemRow.armed ? root.urgent : root.dim
      }

      PanelActionButton {
        visible: !!itemRow.actions.toggle
        iconText: itemRow.paused ? Glyphs.ICON_RESUME : Glyphs.ICON_PAUSE
        tooltipText: itemRow.actions.toggle ? itemRow.actions.toggle.label : ""
        foreground: root.foreground
        fontFamily: root.fontFamily
        Layout.alignment: Qt.AlignVCenter
        onClicked: root.nav.activate(itemRow.target)
      }

      PanelActionButton {
        visible: !!itemRow.actions.edit
        iconText: Glyphs.ICON_SETTINGS
        tooltipText: itemRow.actions.edit ? itemRow.actions.edit.label : ""
        foreground: root.foreground
        fontFamily: root.fontFamily
        Layout.alignment: Qt.AlignVCenter
        onClicked: root.nav.editTarget(itemRow.target)
      }

      PanelActionButton {
        iconText: Glyphs.ICON_FOLDER
        tooltipText: itemRow.actions.open.label
        foreground: root.foreground
        fontFamily: root.fontFamily
        Layout.alignment: Qt.AlignVCenter
        onClicked: root.nav.openTarget(itemRow.target)
      }

      PanelActionButton {
        iconText: Glyphs.ICON_REMOVE
        tooltipText: itemRow.armed ? itemRow.actions.remove.confirm : itemRow.actions.remove.label
        foreground: itemRow.armed ? root.urgent : root.foreground
        hoverColor: root.urgent
        fontFamily: root.fontFamily
        Layout.alignment: Qt.AlignVCenter
        onClicked: root.nav.requestRemove(itemRow.target)
      }
    }
  }

  // A row's title with a smaller line below it.
  component RowTexts: ColumnLayout {
    property string title: ""
    property string meta: ""
    property int titleElide: Text.ElideRight
    property color metaColor: root.dim

    Layout.fillWidth: true
    spacing: Style.space(1)

    Text {
      textFormat: Text.PlainText
      Layout.fillWidth: true
      text: parent.title
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      elide: parent.titleElide
    }

    Text {
      textFormat: Text.PlainText
      Layout.fillWidth: true
      text: parent.meta
      color: parent.metaColor
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }
  }

  // A file that is not syncing: its name, what is wrong and a button for each
  // way the core offers to put it right.
  component IssueBlock: Column {
    id: issueBlock
    property var issue: ({})
    readonly property var details: root.nav.issueDetails(issue)

    spacing: Style.space(2)

    Text {
      textFormat: Text.PlainText
      width: parent.width
      text: String(issueBlock.issue.title || "")
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      elide: Text.ElideMiddle
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      text: String(issueBlock.issue.syncTitle || "")
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      elide: Text.ElideMiddle
    }

    Repeater {
      model: issueBlock.details
      Text {
        required property string modelData
        textFormat: Text.PlainText
        width: issueBlock.width
        text: modelData
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        wrapMode: Text.Wrap
      }
    }

    Flow {
      width: parent.width
      topPadding: Style.space(4)
      spacing: Style.space(6)

      Repeater {
        model: issueBlock.issue.actions || []
        Rectangle {
          id: issueButton
          required property var modelData
          width: Math.min(buttonLabel.implicitWidth + Style.space(20), parent.width)
          height: buttonLabel.implicitHeight + Style.space(10)
          radius: Style.space(6)
          color: buttonArea.containsMouse ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.16)
                                          : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.08)

          Text {
            id: buttonLabel
            textFormat: Text.PlainText
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - Style.space(20))
            text: String(issueButton.modelData.label || "")
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            elide: Text.ElideRight
          }

          MouseArea {
            id: buttonArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mega.runButton(issueButton.modelData)
          }

          PanelToolTip {
            visible: buttonArea.containsMouse && text !== ""
            text: String(issueButton.modelData.hint || "")
            fontFamily: root.fontFamily
          }
        }
      }
    }
  }

  component InfoPair: Row {
    property string label: ""
    property string value: ""
    property color valueColor: root.foreground

    width: parent.width
    spacing: Style.space(8)

    Text {
      textFormat: Text.PlainText
      text: parent.label
      color: root.foreground
      opacity: 0.6
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
    }
    Item {
      width: Math.max(0, parent.width - parent.children[0].implicitWidth - parent.children[2].implicitWidth
                         - parent.spacing * 2)
      height: 1
    }
    Text {
      textFormat: Text.PlainText
      text: parent.value
      color: parent.valueColor
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }
  }
}

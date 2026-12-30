import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "AppSearch.js" as AppSearch

// Omarchy-style app grid — a standalone Quickshell port of Omarchy's
// shell/plugins/dock/AppGrid.qml (MIT, omacom/omarchy).
//
// Same geometry, search ranking and keyboard model as the original; the
// dock-coupled extras (drag-to-pin, right-click menu, uninstall dialog,
// launch OSD) are not ported — this build only shows and launches.
//
// Bound to SUPER + ALT + SPACE via ~/.local/bin/app-grid.
Item {
    id: root

    // ================= Palette =================
    // Omarchy's token structure (menu.background / menu.text / scrim /
    // selectedBackground), with values sampled from the reference
    // screenshot. Stock Omarchy defaults are background #101315 and
    // foreground #cacccc; the screenshot's theme runs a touch lighter.
    // Edit these six lines to retheme the whole grid.
    readonly property color background: "#1e2125"
    readonly property color foreground: "#cacccc"
    readonly property color scrim: Qt.rgba(background.r, background.g, background.b, 0.5)
    readonly property color headerFill: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.06)
    readonly property color selectionFill: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.08)
    readonly property color cardBorder: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.10)

    // ================= Typography =================
    // Omarchy resolves the "monospace" fontconfig alias via fc-match at
    // runtime; this pins the resolved family (override with APPGRID_FONT).
    readonly property string fontFamily:
        Quickshell.env("APPGRID_FONT") !== "" ? Quickshell.env("APPGRID_FONT") : "DejaVu Sans Mono"
    readonly property int fontCaption: 10   // Style.font.caption
    readonly property int fontBody: 12      // Style.font.body
    readonly property int fontHeading: 16   // Style.font.heading
    readonly property int fontTitle: 14     // Style.font.title

    // ================= Geometry =================
    // Verbatim from AppGrid.qml + Style.qml defaults (fontScale = 1).
    readonly property int iconSize: 56                  // round(56 * fontScale)
    readonly property int cellGutter: 4                 // spacing.sm
    readonly property int cellPadding: 8                // spacing.lg
    readonly property int spacingXs: 3                  // spacing.xs
    readonly property int spacingMd: 6                  // spacing.md
    readonly property int spacingXl: 10                 // spacing.xl
    readonly property int controlPaddingX: 10           // spacing.controlPaddingX
    readonly property int cornerRadius: 6               // Omarchy's corners-rounded rounding
    readonly property int borderWidth: 2                // max(1, space(2))
    readonly property int contentMargin: 18             // spacing.panelPadding
    readonly property int inset: contentMargin + borderWidth
    readonly property int headerHeight: Math.max(36, fontHeading + 6 * 2)
    readonly property int headerSpacing: spacingXl
    readonly property int screenMargin: 40              // space(40)
    readonly property int maxColumns: 7
    readonly property int visibleRows: 4
    readonly property int cellWidth: Math.round(iconSize * 2.2)
    readonly property int labelHeight: Math.ceil(labelMetrics.height) * 2
    // Deviation: the original reserves a version line under the focused
    // app's name (via omarchy-launch-versions, not available here), so the
    // version term is dropped from cellHeight.
    readonly property int cellHeight: cellPadding * 2 + iconSize + spacingMd + labelHeight

    // The card fits whole columns; leftover width splits evenly (verbatim).
    readonly property int cardWidth:
        Math.min(root.width - screenMargin * 2, maxColumns * cellWidth + inset * 2)
    readonly property int columns:
        Math.max(1, Math.floor((cardWidth - inset * 2) / cellWidth))
    readonly property int gridWidth: columns * cellWidth
    readonly property int cardHeight: Math.min(
        root.height - screenMargin * 2,
        inset * 2 + headerHeight + headerSpacing + visibleRows * cellHeight)

    // ================= State =================
    property bool opened: false
    property bool closing: false
    property string filterText: ""
    property int selectedIndex: 0
    property var apps: []
    signal closeFinished()

    // Terminal apps open here (matches hyprland.lua's `terminal = "kitty"`;
    // override with APPGRID_TERMINAL).
    readonly property string terminal:
        Quickshell.env("APPGRID_TERMINAL") !== "" ? Quickshell.env("APPGRID_TERMINAL") : "kitty"

    FontMetrics {
        id: labelMetrics
        font.family: root.fontFamily
        font.pixelSize: root.fontBody
    }

    // ================= App list =================
    // No dock pinning in this port, so nothing is hidden.
    function isHidden(entry) {
        return false
    }

    function entryName(entry) {
        if (!entry) return ""
        return String(entry.name || entry.genericName || entry.id || "")
    }

    function iconSource(name) {
        if (!name) return ""
        var s = String(name)
        if (s.startsWith("file://")) return s
        if (s.startsWith("/")) return s
        // iconPath() always returns an image://icon/ URL, even for names the
        // active icon theme does not have — Qt then paints its magenta
        // checkerboard. hasThemeIcon() is the real existence check; when
        // nothing resolves, leave the cell blank instead.
        if (Quickshell.hasThemeIcon(s)) return Quickshell.iconPath(s)
        if (Quickshell.hasThemeIcon("application-x-executable"))
            return Quickshell.iconPath("application-x-executable")
        return ""
    }

    function rebuild() {
        var rows = AppSearch.sortedEntries(
            DesktopEntries.applications.values, filterText, isHidden)
        apps = rows.map(function (row) { return row.entry })
        selectedIndex = Math.max(0, Math.min(selectedIndex, apps.length - 1))
        grid.positionViewAtBeginning()
    }

    // Apps came or went while the grid is open: keep the user where they were.
    function refresh() {
        var position = grid.contentY
        rebuild()
        grid.forceLayout()
        grid.contentY = Math.max(0, Math.min(position, grid.contentHeight - grid.height))
    }

    function setFilter(text) {
        filterText = text
        selectedIndex = 0
        rebuild()
    }

    function select(delta) {
        if (apps.length === 0) return
        selectedIndex = Math.max(0, Math.min(apps.length - 1, selectedIndex + delta))
        grid.positionViewAtIndex(selectedIndex, GridView.Contain)
    }

    function open() {
        filterText = ""
        selectedIndex = 0
        rebuild()
        opened = true
        closing = false
        Qt.callLater(function () { keyCatcher.forceActiveFocus() })
    }

    function requestClose() {
        if (closing) return
        closing = true
        closeTimer.start()
    }

    function launch(index) {
        var entry = apps[index]
        if (!entry) return
        requestClose()
        spawn(entry)
    }

    // Field codes (%u, %U, ...) are the launcher's job to fill; drop them.
    function commandWithoutFieldCodes(entry) {
        var out = []
        var cmd = entry.command || []
        for (var i = 0; i < cmd.length; i++) {
            if (!/^%[a-zA-Z]$/.test(String(cmd[i]))) out.push(String(cmd[i]))
        }
        return out
    }

    function spawn(entry) {
        var cmd
        if (entry.runInTerminal) {
            var termCmd = commandWithoutFieldCodes(entry)
            if (termCmd.length === 0) return
            cmd = [terminal, "-e"].concat(termCmd)
        } else if (entry.id) {
            var did = String(entry.id)
            if (!did.endsWith(".desktop")) did += ".desktop"
            cmd = ["gtk-launch", "--", did]
        } else {
            var plain = commandWithoutFieldCodes(entry)
            if (plain.length === 0) return
            cmd = plain
        }
        if (hasUwsm) cmd = ["uwsm", "app", "--"].concat(cmd)
        Quickshell.execDetached(({ command: cmd }))
    }

    // uwsm present? The session is SDDM+uwsm; launching through it keeps
    // apps session-managed. Falls back to plain gtk-launch without it.
    property bool hasUwsm: false
    Process {
        id: uwsmCheck
        command: ["sh", "-c", "command -v uwsm"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.hasUwsm = text.trim() !== ""
        }
    }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() {
            if (root.opened && !root.closing) root.refresh()
        }
    }

    Timer {
        id: closeTimer
        interval: 120 // just past the fade-out
        repeat: false
        onTriggered: root.closeFinished()
    }

    // ================= UI =================
    // Fade in 150ms / out 100ms, OutCubic — same as the original.
    opacity: (opened && !closing) ? 1 : 0
    Behavior on opacity {
        id: rootFade
        NumberAnimation {
            duration: rootFade.targetValue > 0 ? 150 : 100
            easing.type: Easing.OutCubic
        }
    }

    // Scrim: dims the desktop; clicking anywhere outside the card closes.
    Rectangle {
        id: scrim
        anchors.fill: parent
        color: root.scrim

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: root.requestClose()
        }
    }

    // The card.
    Rectangle {
        id: card
        width: root.cardWidth
        height: root.cardHeight
        anchors.centerIn: parent
        radius: root.cornerRadius
        color: root.background
        border.width: root.borderWidth
        border.color: root.cardBorder

        // Swallow clicks on the card so they never reach the scrim.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: {}
        }

        Column {
            width: root.gridWidth
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.topMargin: root.inset
            anchors.bottomMargin: root.inset
            spacing: root.headerSpacing

            // Search bar: shows what you typed, or the placeholder.
            Rectangle {
                x: root.cellGutter
                width: parent.width - root.cellGutter * 2
                height: root.headerHeight
                radius: root.cornerRadius
                color: root.headerFill

                Text {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: root.controlPaddingX
                    anchors.rightMargin: root.controlPaddingX
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: root.filterText !== "" ? root.filterText : "Go..."
                    color: root.foreground
                    opacity: root.filterText !== "" ? 1 : 0.58
                    font.family: root.fontFamily
                    font.pixelSize: root.fontHeading
                    elide: Text.ElideRight
                }
            }

            // Grid + empty state.
            Item {
                width: parent.width
                height: parent.height - root.headerHeight - parent.spacing

                GridView {
                    id: grid
                    objectName: "appGrid"
                    anchors.fill: parent
                    model: root.apps
                    clip: true
                    cellWidth: root.cellWidth
                    cellHeight: root.cellHeight
                    boundsBehavior: Flickable.StopAtBounds

                    // Touchpad wheels keep the grid's own scrolling.
                    WheelHandler {
                        acceptedDevices: PointerDevice.TouchPad
                        target: null
                        onWheel: function (event) {
                            var bottom = grid.originY
                                + Math.max(0, grid.contentHeight - grid.height)
                            grid.contentY = Math.max(
                                grid.originY,
                                Math.min(bottom, grid.contentY - event.pixelDelta.y * 3.0))
                        }
                    }

                    delegate: Item {
                        id: cell

                        required property int index
                        required property var modelData
                        readonly property bool selected: index === root.selectedIndex

                        width: root.cellWidth
                        height: root.cellHeight

                        Image {
                            id: icon
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: root.cellPadding
                            width: root.iconSize
                            height: root.iconSize
                            sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
                            source: root.iconSource(cell.modelData.icon)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: false
                            smooth: true
                            mipmap: true
                        }

                        // The selection marks the app's name, not the cell.
                        Rectangle {
                            anchors.centerIn: label
                            width: Math.min(
                                cell.width - root.cellGutter * 2,
                                label.contentWidth + root.spacingMd * 2)
                            height: label.contentHeight + root.spacingXs * 2
                            radius: root.cornerRadius
                            color: cell.selected ? root.selectionFill : "transparent"
                        }

                        Text {
                            id: label
                            anchors.top: icon.bottom
                            anchors.topMargin: root.spacingMd
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: parent.width - (root.cellGutter + root.spacingMd) * 2
                            textFormat: Text.PlainText
                            text: root.entryName(cell.modelData)
                            color: root.foreground
                            font.family: root.fontFamily
                            font.pixelSize: root.fontBody
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignTop
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        HoverHandler {
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            cursorShape: Qt.PointingHandCursor
                            onHoveredChanged: if (hovered) root.selectedIndex = cell.index
                        }

                        TapHandler {
                            acceptedButtons: Qt.LeftButton
                            onTapped: {
                                root.selectedIndex = cell.index
                                root.launch(cell.index)
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: root.apps.length === 0
                    textFormat: Text.PlainText
                    text: root.filterText !== ""
                        ? 'No apps match "' + root.filterText + '"'
                        : "No apps found"
                    color: root.foreground
                    opacity: 0.7
                    font.family: root.fontFamily
                    font.pixelSize: root.fontTitle
                }
            }
        }
    }

    // Keyboard: type to filter, arrows to move, Enter to launch,
    // Esc clears the filter then closes, Backspace edits.
    Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function (event) {
            if (event.key === Qt.Key_Escape) {
                if (root.filterText !== "") root.setFilter("")
                else root.requestClose()
            } else if (event.key === Qt.Key_Backspace) {
                root.setFilter(root.filterText.slice(0, -1))
            } else if (event.key === Qt.Key_Left) {
                root.select(-1)
            } else if (event.key === Qt.Key_Right) {
                root.select(1)
            } else if (event.key === Qt.Key_Up) {
                root.select(-root.columns)
            } else if (event.key === Qt.Key_Down) {
                root.select(root.columns)
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.launch(root.selectedIndex)
            } else if (event.text && event.text.length === 1
                    && event.text.charCodeAt(0) >= 32
                    && event.text.charCodeAt(0) !== 127) {
                root.setFilter(root.filterText + event.text)
            } else {
                return
            }
            event.accepted = true
        }
    }
}
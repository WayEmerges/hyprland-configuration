import QtQuick
import Quickshell
import Quickshell.Wayland

// Entry point for the Omarchy-style app grid.
// Run with: quickshell -c appgrid   (or via ~/.local/bin/app-grid)
//
// quickshell 0.3.2 has no OverlayWindow (newer API), so the fullscreen
// layer surface is built from PanelWindow (all four anchors) + the
// WlrLayershell attached properties — the 0.3.2 equivalent.
ShellRoot {
    PanelWindow {
        id: win
        anchors {
            left: true
            right: true
            top: true
            bottom: true
        }
        exclusiveZone: 0
        exclusionMode: ExclusionMode.Ignore
        aboveWindows: true
        focusable: true
        visible: true
        color: "transparent"

        WlrLayershell.namespace: "app-grid"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        AppGrid {
            id: grid
            anchors.fill: parent

            Component.onCompleted: grid.open()
            onCloseFinished: Qt.quit()
        }
    }
}
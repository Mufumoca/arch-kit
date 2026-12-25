import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services

// Shared stage of the slanted panels: transparent fullscreen window, entrance and exit, closes on Esc or a click outside
Item {
    id: stage

    property string layerName: "archkit-stage"
    property Component content: null
    property bool shown: false
    property bool closing: false
    property real t: 0
    property string screenName: ""
    readonly property bool open: shown && !closing
    // 0 is in place, 1 is fully off screen
    readonly property real slide: closing ? 1 - t : Math.pow(1 - Math.min(1, t / 0.55), 4)
    readonly property real inner: closing ? 1 : t

    function show(screen) {
        PopoutManager.closeAllPopouts();
        PluginService.setGlobalVar("pandemoniumStage", "current", layerName);
        screenName = screen || (CompositorService.getFocusedScreen()?.name ?? "");
        leave.stop();
        closing = false;
        shown = true;
        enter.restart();
    }
    function hide() {
        if (!open)
            return;
        closing = true;
        enter.stop();
        leave.restart();
    }
    function toggle(screen) {
        open ? hide() : show(screen);
    }

    // Only one panel is open at a time
    Connections {
        target: PluginService
        function onGlobalVarChanged(id, name) {
            if (id === "pandemoniumStage" && PluginService.globalVars[id].current !== stage.layerName)
                stage.hide();
        }
    }

    NumberAnimation {
        id: enter
        target: stage
        property: "t"
        to: 1
        duration: Theme.reduceMotion ? 0 : 620
    }
    SequentialAnimation {
        id: leave
        NumberAnimation { target: stage; property: "t"; to: 0; duration: Theme.reduceMotion ? 0 : 170 }
        ScriptAction {
            script: {
                stage.shown = false;
                stage.closing = false;
            }
        }
    }

    LazyLoader {
        active: stage.shown

        PanelWindow {
            screen: Quickshell.screens.find(s => s.name === stage.screenName) ?? Quickshell.screens[0]
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: stage.layerName
            WlrLayershell.keyboardFocus: stage.closing ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onPressed: stage.hide()
            }
            Item {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: stage.hide()
                Loader {
                    anchors.fill: parent
                    sourceComponent: stage.content
                }
            }
        }
    }
}

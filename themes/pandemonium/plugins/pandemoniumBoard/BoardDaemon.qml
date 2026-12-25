import QtQuick
import Quickshell.Io
import qs.Services

Item {
    id: root

    property var pluginService: null
    property string pluginId: "pandemoniumBoard"

    Stage {
        id: stage
        layerName: "archkit-monitor"
        content: Component {
            Item {
                MonitorPanel {
                    anchors.right: parent.right
                    anchors.rightMargin: 14 - stage.slide * (width + 60)
                    y: 56
                    scale: Math.min(1, (parent.height - 72) / height)
                    transformOrigin: Item.TopRight
                    t: stage.inner
                    onCloseRequested: stage.hide()
                }
            }
        }
    }

    Connections {
        target: PluginService
        function onGlobalVarChanged(id, name) {
            if (id === "pandemoniumBoard" && name === "toggle")
                stage.toggle(PluginService.globalVars[id].toggle.screen);
        }
    }

    IpcHandler {
        target: "pandemonium-monitor"

        function toggle(): string {
            stage.toggle("");
            return stage.open ? "OPEN" : "CLOSED";
        }
        function close(): string {
            stage.hide();
            return "CLOSED";
        }
        function status(): string {
            return stage.open ? "open" : "closed";
        }
    }
}

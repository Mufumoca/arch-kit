import QtQuick
import Quickshell.Io
import qs.Services

Item {
    id: root

    property var pluginService: null
    property string pluginId: "pandemoniumControl"

    function detail(section) {
        const screen = stage.screenName || (CompositorService.getFocusedScreen()?.name ?? "");
        stage.hide();
        PluginService.setGlobalVar("pandemoniumControl", "detail", {
            section: section,
            screen: screen,
            at: Date.now()
        });
    }

    Stage {
        id: stage
        layerName: "archkit-panel"
        onOpenChanged: PluginService.setGlobalVar("pandemoniumControl", "open", open)
        content: Component {
            Item {
                Deck {
                    anchors.right: parent.right
                    anchors.rightMargin: 14 - stage.slide * (width + 60)
                    y: 56
                    scale: Math.min(1, (parent.height - 72) / height)
                    transformOrigin: Item.TopRight
                    screenName: stage.screenName
                    t: stage.inner
                    onCloseRequested: stage.hide()
                    onDetailRequested: section => root.detail(section)
                }
            }
        }
    }

    Connections {
        target: PluginService
        function onGlobalVarChanged(id, name) {
            if (id === "pandemoniumControl" && name === "toggle")
                stage.toggle(PluginService.globalVars[id].toggle.screen);
        }
    }

    IpcHandler {
        target: "pandemonium-panel"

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
        // Open DMS's original control center; section can be network, bluetooth, audioOutput and so on, or empty
        function original(section: string): string {
            root.detail(section);
            return "OK";
        }
    }
}

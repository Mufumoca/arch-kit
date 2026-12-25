import QtQuick
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Modals.DLauncherV2

Item {
    id: root

    property var pluginService: null
    property string pluginId: "pandemoniumLauncher"

    function start(query, mode, screen) {
        PopoutService.dankIslandRouter?.closeDash?.();
        PopoutService.closeDankLauncherV2();
        const text = query || (SettingsData.rememberLastQuery ? (SessionData.launcherLastQuery || "") : "");
        ctl.openSession(text, !!query, mode || SessionData.getLauncherRestoreMode(), true);
        stage.show(screen);
    }

    readonly property alias search: ctl

    // Search, ranking, history and launching are all left to DMS's own controller
    Controller {
        id: ctl
        active: stage.shown
        retainResultsOnClose: true
        forceLinearNavigation: true
        viewModeContext: "spotlight"
        onItemExecuted: stage.hide()
        onModeChanged: (mode, byUser) => {
            if (byUser && SettingsData.rememberLastMode)
                SessionData.setLauncherLastMode(mode);
        }
    }

    Stage {
        id: stage
        layerName: "archkit-launcher"
        onOpenChanged: PluginService.setGlobalVar("pandemoniumLauncher", "open", open)
        content: Component {
            Item {
                Rectangle {
                    anchors.fill: parent
                    color: "#120B0E"
                    opacity: 0.5 * (1 - stage.slide)
                }
                WineList {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.horizontalCenterOffset: -stage.slide * 260
                    y: Math.max(56, (parent.height - height) * 0.42)
                    scale: Math.min(1, (parent.width - 40) / width, (parent.height - 80) / height)
                    transformOrigin: Item.Top
                    opacity: 1 - stage.slide
                    ctl: root.search
                    t: stage.inner
                    onCloseRequested: stage.hide()
                }
            }
        }
    }

    Connections {
        target: PluginService
        function onGlobalVarChanged(id, name) {
            if (id !== "pandemoniumLauncher" || name !== "toggle")
                return;
            stage.open ? stage.hide() : root.start("", "", PluginService.globalVars[id].toggle.screen);
        }
    }

    IpcHandler {
        target: "pandemonium-launcher"

        function toggle(): string {
            stage.open ? stage.hide() : root.start("", "", "");
            return stage.open ? "OPEN" : "CLOSED";
        }
        function openQuery(query: string): string {
            root.start(query, "", "");
            return "OPEN";
        }
        // all, apps, files or plugins
        function openWith(mode: string): string {
            root.start("", mode, "");
            return "OPEN";
        }
        function close(): string {
            stage.hide();
            return "CLOSED";
        }
        function status(): string {
            return `${stage.open ? "open" : "closed"} mode=${ctl.searchMode} results=${ctl.flatModel.filter(e => !e.isHeader).length}`;
        }
    }
}

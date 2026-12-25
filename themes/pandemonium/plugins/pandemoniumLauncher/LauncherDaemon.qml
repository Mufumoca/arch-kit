import QtQuick
import Quickshell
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
        fresh = true;
        ask.running = true;
        ctl.openSession(text, !!query, mode || SessionData.getLauncherRestoreMode(), true);
        stage.show(screen);
    }

    readonly property alias search: ctl

    // Asked from niri each time the launcher opens, because DMS does not keep the order windows were used in
    property var windows: []
    Process {
        id: ask
        command: ["niri", "msg", "-j", "windows"]
        stdout: StdioCollector {
            onStreamFinished: root.windows = root.arrange(text)
        }
    }
    function arrange(text) {
        let list = [];
        try {
            list = JSON.parse(text);
        } catch (e) {
            return [];
        }
        const used = w => (w.focus_timestamp?.secs ?? 0) + (w.focus_timestamp?.nanos ?? 0) / 1e9;
        const last = NiriService.lastFocusedWindowId;
        list.sort((a, b) => (a.id === last) - (b.id === last) || used(b) - used(a));
        // Results from DMS's cache do not carry the window class, so each window lists every app it may belong to
        const apps = DesktopEntries.applications.values;
        const owners = id => apps.filter(e => e.startupClass && e.startupClass.toLowerCase() === id.toLowerCase()).map(e => e.id);
        return list.filter(w => w.app_id).map(w => {
            const space = NiriService.workspaces[w.workspace_id];
            const place = !space ? "" : (space.output !== stage.screenName ? space.output + " · " : "") + "工作区 " + (space.name || space.idx);
            return {
                id: w.id,
                names: [w.app_id, DesktopEntries.heuristicLookup(Paths.moddedAppId(w.app_id))?.id, ...owners(w.app_id)].filter(x => x).map(x => x.toLowerCase()),
                title: w.title || w.app_id,
                where: w.id === last ? "当前窗口" : place,
                here: w.id === last
            };
        });
    }
    function focusWindow(id) {
        stage.hide();
        NiriService.focusWindow(id);
    }

    // Fullscreen card table (the default) or the small wine list; F11 switches and the choice is remembered
    property bool full: PluginService.loadPluginData("pandemoniumLauncher", "fullscreen", true) === true
    property bool fresh: true
    function setFull(on) {
        if (on === full)
            return;
        fresh = !stage.open;
        full = on;
        PluginService.savePluginData("pandemoniumLauncher", "fullscreen", on);
    }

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
                Loader {
                    anchors.fill: parent
                    focus: true
                    opacity: 1 - stage.slide
                    sourceComponent: root.full ? tableView : listView
                }
                Component {
                    id: listView
                    Item {
                        WineList {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.horizontalCenterOffset: -stage.slide * 260
                            y: Math.max(56, (parent.height - height) * 0.42)
                            scale: Math.min(1, (parent.width - 40) / width, (parent.height - 80) / height)
                            transformOrigin: Item.Top
                            ctl: root.search
                            t: stage.inner
                            fresh: root.fresh
                            windows: root.windows
                            onWindowRequested: id => root.focusWindow(id)
                            onCloseRequested: stage.hide()
                            onViewRequested: root.setFull(true)
                        }
                    }
                }
                Component {
                    id: tableView
                    CardTable {
                        ctl: root.search
                        t: stage.inner
                        fresh: root.fresh
                        windows: root.windows
                        onWindowRequested: id => root.focusWindow(id)
                        onCloseRequested: stage.hide()
                        onViewRequested: root.setFull(false)
                    }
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
        // full, window or toggle; takes effect at once if the launcher is open
        function view(name: string): string {
            root.setFull(name === "toggle" ? !root.full : name === "full");
            return root.full ? "FULL" : "WINDOW";
        }
        function forget(): string {
            SettingsData.removePluginSetting("pandemoniumLauncher", "fullscreen");
            return "OK";
        }
        function status(): string {
            return `${stage.open ? "open" : "closed"} view=${root.full ? "full" : "window"} mode=${ctl.searchMode} results=${ctl.flatModel.filter(e => !e.isHeader).length}`;
        }
    }
}

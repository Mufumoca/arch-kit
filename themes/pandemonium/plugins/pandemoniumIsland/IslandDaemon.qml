import QtQuick
import Quickshell.Io
import qs.Services

Item {
    id: root

    property var pluginService: null
    property string pluginId: "pandemoniumIsland"
    readonly property string mark: "archkitIslandSkin"

    function hosts() {
        // 路由器里是外层窗口，灵动岛本体在 body 里
        return (PopoutService.dankIslandRouter?.hosts() ?? []).map(h => h?.body ?? h).filter(h => h?.surface && h.islandController);
    }
    function skinsOf(host) {
        return Array.from(host.children).filter(c => c.objectName === mark);
    }
    function attach() {
        for (const host of hosts())
            if (skinsOf(host).length === 0)
                skin.createObject(host, {
                    host: host,
                    objectName: mark
                });
    }
    function original(activity) {
        const name = stage.screenName;
        stage.hide();
        const host = hosts().find(h => h.screen?.name === name) ?? hosts()[0];
        host?.islandController.requestActivity(activity, true, true);
    }

    Component {
        id: skin
        IslandSkin {
            onOpenRequested: stage.toggle(host.screen?.name ?? "")
        }
    }
    // 状态栏重建后外观会跟着消失，定时补上
    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.attach()
    }
    Component.onDestruction: {
        for (const host of hosts()) {
            for (const s of skinsOf(host)) {
                s.retired = true;
                s.destroy();
            }
            host.surface.opacity = 1;
        }
    }

    Stage {
        id: stage
        layerName: "archkit-island"
        content: Component {
            Item {
                IslandPanel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 6 - stage.slide * (height + 40)
                    t: stage.inner
                    onOriginalRequested: activity => root.original(activity)
                }
            }
        }
    }

    IpcHandler {
        target: "pandemonium-island"

        function toggle(): string {
            stage.toggle("");
            return stage.open ? "OPEN" : "CLOSED";
        }
        function close(): string {
            stage.hide();
            return "CLOSED";
        }
        function status(): string {
            return `${stage.open ? "open" : "closed"} skins=${root.hosts().map(h => root.skinsOf(h).map(s => s.kind || "original").join()).join(";")}`;
        }
    }
}

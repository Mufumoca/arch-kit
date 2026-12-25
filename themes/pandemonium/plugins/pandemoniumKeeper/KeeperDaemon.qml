import QtQuick
import Quickshell.Io
import qs.Common
import qs.Services

// Mood and lines are decided only here; the bar and the desktop card read them through global variables
Item {
    id: root

    property var pluginService: null
    property string pluginId: "pandemoniumKeeper"

    property string forced: ""
    property string mood: "sober"
    property real load: 0
    property int staleDays: 0
    property string lastUpgrade: ""

    readonly property var lines: ({
            sober: ["欢迎光临万魔殿。", "今晚喝点什么？", "机器很闲，我也很闲。", "放心，这杯没毒。大概。"],
            tipsy: ["再来一杯嘛～", "唔，有点热起来了。", "风扇在唱歌，你听见没？"],
            drunk: ["嘿嘿……核心在转圈圈……", "满上！全都满上！", "我没醉……是 CPU 醉了……"],
            sleep: ["zzz……", "……打烊了……明天再编译……", "……你也该睡了……"],
            sulk: ["%d 天没更新了，酒窖都空了。", "先 pacman -Syu，再跟我说话。", "哼。空瓶子，看见没？"]
        })

    function publish(name, value) {
        PluginService.setGlobalVar("pandemoniumKeeper", name, value);
    }
    function say(text) {
        publish("line", {
            text: text,
            at: Date.now()
        });
    }
    function chat() {
        const pool = lines[mood];
        say(pool[Math.floor(Math.random() * pool.length)].replace("%d", staleDays));
    }

    // Different thresholds for rising and falling, so the mood does not flicker at a boundary
    function decide() {
        const h = new Date().getHours();
        if (load >= (mood === "drunk" ? 70 : 85))
            return "drunk";
        if (load >= (mood === "tipsy" || mood === "drunk" ? 38 : 50) || DgopService.memoryUsage >= 90)
            return "tipsy";
        if (h >= 1 && h < 6)
            return "sleep";
        return staleDays >= 14 ? "sulk" : "sober";
    }
    function refresh() {
        mood = forced || decide();
    }

    onMoodChanged: {
        publish("mood", mood);
        chat();
    }
    Component.onCompleted: {
        publish("mood", mood);
        chat();
    }

    property Ref statsRef: Ref {
        service: DgopService
        modules: ["cpu", "memory"]
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        onTriggered: {
            root.load = root.load * 0.6 + DgopService.cpuUsage * 0.4;
            root.refresh();
        }
    }

    Timer {
        interval: 300000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: upgradeProbe.running = true
    }

    Process {
        id: upgradeProbe
        command: ["sh", "-c", "tac /var/log/pacman.log 2>/dev/null | grep -a -m1 'starting full system upgrade'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.match(/^\[(\d+)-(\d+)-(\d+)T(\d+):(\d+)/);
                if (!m)
                    return;
                const when = new Date(+m[1], m[2] - 1, +m[3], +m[4], +m[5]);
                root.staleDays = Math.max(0, Math.floor((Date.now() - when.getTime()) / 86400000));
                root.publish("staleDays", root.staleDays);
                const fresh = root.lastUpgrade !== "" && root.lastUpgrade !== m[0];
                root.lastUpgrade = m[0];
                root.refresh();
                if (fresh)
                    root.say("开新酒啦！干杯！");
            }
        }
    }

    Connections {
        target: PluginService
        function onGlobalVarChanged(id, name) {
            if (id === "pandemoniumKeeper" && name === "poke")
                root.chat();
        }
    }

    IpcHandler {
        target: "pandemonium"

        function mood(name: string): string {
            if (name !== "auto" && !root.lines[name])
                return "Available: auto " + Object.keys(root.lines).join(" ");
            root.forced = name === "auto" ? "" : name;
            root.refresh();
            return root.mood;
        }
        function status(): string {
            return `${root.mood} load=${Math.round(root.load)} staleDays=${root.staleDays}`;
        }
        // Used by arch-kit restore: forget the position of the desktop card
        function forget(): string {
            SessionData.removeDesktopWidgetInstancePositions("dw_archkit_keeper");
            return "OK";
        }
    }
}

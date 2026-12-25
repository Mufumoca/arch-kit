import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.ProcessList

// Performance page: CPU, memory and GPU rows, then network, disk and the busiest processes
Item {
    id: panel

    property real t: 1
    signal closeRequested

    width: 620
    height: 666

    readonly property color ink: "#120B0E"
    readonly property color paper: "#F6E8ED"
    readonly property color red: "#FC015A"
    readonly property color violet: "#CF7BE0"
    readonly property color green: "#17C17C"
    readonly property color pink: "#F098AE"
    readonly property color dim: "#8F7480"
    readonly property real k: 0.07
    readonly property real bodyH: 654

    readonly property var gpu: (DgopService.availableGpus ?? []).find(g => g.usage !== undefined) ?? null
    readonly property var rootDisk: (DgopService.diskMounts ?? []).find(m => (m.mount ?? m.mountpoint) === "/") ?? null
    property string sortBy: "cpu"
    readonly property var busiest: {
        const f = sortBy === "cpu" ? "cpu" : sortBy === "vram" ? "vramKB" : "memoryKB";
        return (DgopService.allProcesses ?? []).slice().sort((a, b) => (b[f] || 0) - (a[f] || 0)).slice(0, 5);
    }
    property int armed: 0
    readonly property bool hasVram: (DgopService.allProcesses ?? []).some(p => p.vramKB > 0)
    readonly property var cpu: DgopService.cpuInfo
    readonly property var mem: DgopService.memoryInfo
    readonly property string gpuKey: "gpu:" + (gpu?.busId || gpu?.pciId || "")

    function lean(y) {
        return k * (bodyH - y);
    }
    function late(i) {
        const p = Math.max(0, Math.min(1, (t - 0.18 - i * 0.055) / 0.5));
        return Math.pow(1 - p, 3) * 150;
    }
    function rate(bytes) {
        const kb = (bytes || 0) / 1024;
        return kb < 1000 ? Math.round(kb) + " K" : (kb / 1024).toFixed(1) + " M";
    }
    function gib(kb) {
        return ((kb || 0) / 1048576).toFixed(1);
    }
    function size(kb) {
        return kb >= 1048576 ? gib(kb) + "G" : Math.round((kb || 0) / 1024) + "M";
    }
    function ghz(mhz) {
        return ((mhz || 0) / 1000).toFixed(1);
    }
    function trace(device, value) {
        return DgopService.history(device, value).filter(v => isFinite(v));
    }

    property Ref statsRef: Ref {
        service: DgopService
        modules: ["cpu", "memory", "network", "disk", "diskmounts", "processes", "process-gpu", "gpu", "system"]
    }
    // GPU usage is only reported after subscribing by id
    property var held: []
    function holdGpus() {
        const ids = (DgopService.availableGpus ?? []).map(g => g.pciId).filter(id => id && !held.includes(id));
        if (ids.length === 0)
            return;
        held = held.concat(ids);
        ids.forEach(id => DgopService.addGpuPciId(id));
    }
    Component.onCompleted: holdGpus()
    Component.onDestruction: held.forEach(id => DgopService.removeGpuPciId(id))
    Connections {
        target: DgopService
        function onAvailableGpusChanged() {
            Qt.callLater(panel.holdGpus);
        }
    }
    Timer {
        id: disarm
        interval: 2600
        onTriggered: panel.armed = 0
    }

    component Zh: Text {
        color: panel.paper
        font.family: "Source Han Sans CN"
        font.weight: Font.Medium
        font.pixelSize: 13
        textFormat: Text.PlainText
    }
    component Num: Text {
        color: panel.paper
        font.family: "C059"
        font.weight: Font.Bold
        font.italic: true
        font.pixelSize: 28
    }
    component Tag: Item {
        id: tag
        property string text: ""
        property color fill: panel.violet
        width: word.implicitWidth + 24
        height: 20
        Slab { width: tag.width - 5; height: tag.height; color: tag.fill }
        Text { id: word; anchors.centerIn: parent; text: tag.text; color: panel.ink; font.family: Theme.fontFamily; font.weight: Font.Black; font.italic: true; font.pixelSize: 13 }
    }

    // One row: label, big score, history (the thin line is the second metric), breakdown bar, four figures
    component Block: Item {
        id: block
        property string name: ""
        property string model: ""
        property string head: ""
        property real value: 0
        property bool idle: false
        property color tint: panel.violet
        property var line: []
        property var thin: []
        property string thinName: ""
        property var facts: []
        default property alias detail: slot.data
        readonly property bool hot: value >= 85
        readonly property color ink: hot ? panel.red : tint
        width: 508
        height: 120

        Tag { id: tag; text: block.name; fill: block.ink }
        Zh { x: tag.width + 8; y: 1; width: 280; elide: Text.ElideRight; text: block.model; font.pixelSize: 12; color: panel.dim }
        Num { anchors.right: parent.right; y: -3; text: block.head; font.pixelSize: 19 }

        Num { id: big; x: -2; y: 12; text: block.idle ? "--" : Math.round(block.value); font.pixelSize: 58; color: block.hot ? panel.red : panel.paper }
        Num { anchors.left: big.right; anchors.leftMargin: 4; y: 49; text: "%"; font.pixelSize: 19; color: panel.dim }

        Rectangle { x: 134; y: 26; width: 374; height: 48; color: "#1C1318" }
        Shape {
            id: plot
            x: 134
            y: 26
            width: 374
            height: 48
            preferredRendererType: Shape.CurveRenderer
            function points(v) {
                const p = v.length > 1 ? v : [v[0] ?? 0, v[0] ?? 0];
                return p.map((n, i) => Qt.point(i / (p.length - 1) * width, height - 2 - Math.max(0, Math.min(100, n)) / 100 * (height - 5)));
            }
            readonly property var main: points(block.line.length > 1 ? block.line : [block.value])
            readonly property var second: points(block.thin)
            ShapePath {
                strokeWidth: -1
                fillColor: Qt.alpha(block.ink, 0.22)
                PathPolyline { path: [Qt.point(0, plot.height)].concat(plot.main, [Qt.point(plot.width, plot.height)]) }
            }
            ShapePath {
                strokeWidth: block.thin.length > 1 ? 1.2 : -1
                strokeColor: panel.dim
                fillColor: "transparent"
                PathPolyline { path: plot.second }
            }
            ShapePath {
                strokeWidth: 2.2
                strokeColor: block.ink
                fillColor: "transparent"
                joinStyle: ShapePath.MiterJoin
                PathPolyline { path: plot.main }
            }
        }
        // The caption sits under the score so the history line does not cross it
        Zh { visible: block.thin.length > 1; anchors.right: plot.left; anchors.rightMargin: 6; y: 26; text: "细线" + block.thinName; font.pixelSize: 10; color: panel.dim }

        Item { id: slot; y: 80; width: parent.width; height: 18 }

        Repeater {
            model: 4
            Row {
                required property int index
                readonly property var fact: block.facts[index] ?? null
                visible: !!fact
                x: index * 127
                y: 102
                spacing: 5
                Zh { text: parent.fact?.[0] ?? ""; font.pixelSize: 11; color: panel.dim; anchors.verticalCenter: parent.verticalCenter }
                Zh { text: parent.fact?.[1] ?? ""; font.pixelSize: 12; font.weight: Font.Bold; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }

    // Segmented bar
    component Bar: Item {
        id: bar
        property var parts: []
        property string label: ""
        anchors.fill: parent
        Slab { y: 4; width: 340; height: 10; color: "#3A2A32" }
        Repeater {
            model: bar.parts.length
            Slab {
                required property int index
                readonly property real before: bar.parts.slice(0, index).reduce((sum, p) => sum + p.r, 0)
                x: 340 * Math.min(1, before)
                y: 4
                width: 340 * Math.max(0, Math.min(1 - Math.min(1, before), bar.parts[index].r))
                height: 10
                color: bar.parts[index].c
            }
        }
        Zh { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: bar.label; font.pixelSize: 12; color: "#CDB3BD" }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }
    Slab { x: 12; y: 12; width: 560; height: panel.bodyH; k: panel.k; color: panel.red }
    Slab { width: 560; height: panel.bodyH; k: panel.k; color: panel.ink }

    Block {
        y: 22
        x: panel.lean(82) + 26 + panel.late(0)
        name: "CPU"
        tint: panel.violet
        value: DgopService.cpuUsage
        model: DgopService.cpuModel.replace(/\((R|TM)\)/g, "") + "  " + (panel.cpu?.physicalCores ?? "?") + " 核 " + DgopService.cpuCores + " 线程"
        head: DgopService.cpuTemperature > 0 ? DgopService.cpuTemperature + "°C" : ""
        line: panel.trace("cpu", "usage")
        thin: panel.trace("cpu", "temp")
        thinName: "温度"
        facts: [
            ["最快", panel.ghz(Math.max(DgopService.cpuFrequency, ...(panel.cpu?.coreFrequencies ?? []))) + (panel.cpu?.maxFrequency ? " / " + panel.ghz(panel.cpu.maxFrequency) : "") + " GHz"],
            ["负载", DgopService.loadAverage.split(" ").slice(0, 2).join("  ")],
            ["进程 / 线程", DgopService.processCount + " / " + DgopService.threadCount],
            ["开机", DgopService.shortUptime.replace(/^up\s*/, "")]
        ]

        // One column per thread
        Repeater {
            model: DgopService.perCoreCpuUsage.length
            Rectangle {
                id: core
                required property int index
                readonly property int n: DgopService.perCoreCpuUsage.length
                readonly property real load: DgopService.perCoreCpuUsage[index] ?? 0
                width: (508 + 3) / n - 3
                height: 18
                x: index * (width + 3)
                color: "#2A1C22"
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: parent.height * Math.max(0.06, Math.min(1, core.load / 100))
                    color: core.load >= 85 ? panel.red : panel.violet
                    Behavior on height {
                        enabled: !Theme.reduceMotion
                        NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
                    }
                }
            }
        }
    }
    Block {
        y: 158
        x: panel.lean(218) + 26 + panel.late(1)
        name: "RAM"
        tint: panel.green
        value: DgopService.memoryUsage
        readonly property real cache: Math.max(0, (panel.mem?.cached ?? 0) - (panel.mem?.shared ?? 0)) + (panel.mem?.buffers ?? 0) + (panel.mem?.sreclaimable ?? 0)
        model: "已用 / 缓存 / 空闲"
        head: panel.gib(DgopService.usedMemoryKB) + " / " + panel.gib(DgopService.totalMemoryKB) + " GB"
        line: panel.trace("memory", "used")
        thin: DgopService.usedSwapKB > 0 ? panel.trace("memory", "swap") : []
        thinName: "交换"
        facts: [
            ["可用", panel.size(panel.mem?.available)],
            ["缓存", panel.size(cache)],
            ["共享", panel.size(panel.mem?.shared)],
            ["已承诺", panel.size(panel.mem?.committed)]
        ]
        Bar {
            readonly property real whole: Math.max(1, DgopService.totalMemoryKB)
            parts: [{ r: DgopService.usedMemoryKB / whole, c: panel.green }, { r: parent.parent.cache / whole, c: "#0E5F40" }]
            label: DgopService.totalSwapKB > 0 ? "交换 " + panel.gib(DgopService.usedSwapKB) + " / " + panel.gib(DgopService.totalSwapKB) + " GB" : "没有交换空间"
        }
    }
    Block {
        y: 294
        x: panel.lean(354) + 26 + panel.late(2)
        name: "GPU"
        tint: panel.pink
        idle: !panel.gpu
        value: panel.gpu?.usage ?? 0
        model: (panel.gpu ?? DgopService.availableGpus?.[0])?.displayName ?? "没有找到显卡"
        head: panel.gpu ? (panel.gpu.temperature > 0 ? Math.round(panel.gpu.temperature) + "°C" : "") : "休眠"
        line: panel.gpu ? panel.trace(panel.gpuKey, "usage") : []
        thin: panel.gpu ? panel.trace(panel.gpuKey, "vram") : []
        thinName: "显存"
        facts: !panel.gpu ? [] : [
            ["功耗", panel.gpu.power !== undefined ? panel.gpu.power.toFixed(1) + " W" : "--"],
            ["核心", panel.gpu.coreClock ? panel.gpu.coreClock + " MHz" : "--"],
            ["显存", panel.gpu.memoryClock ? panel.gpu.memoryClock + " MHz" : "--"],
            ["编 / 解码", (panel.gpu.encoderUsage ?? 0) + " / " + (panel.gpu.decoderUsage ?? 0) + "%"]
        ]
        Bar {
            readonly property real r: panel.gpu?.memoryTotal > 0 ? panel.gpu.memoryUsed / panel.gpu.memoryTotal : 0
            parts: [{ r: r, c: r >= 0.85 ? panel.red : panel.pink }]
            label: panel.gpu?.memoryTotal > 0 ? "显存 " + panel.gib(panel.gpu.memoryUsed) + " / " + panel.gib(panel.gpu.memoryTotal) + " GB" : ""
        }
    }

    // ── Network and disk ──
    Row {
        y: 424
        x: panel.lean(434) + 26 + panel.late(3)
        spacing: 7
        component Unit: Zh { font.pixelSize: 12; color: panel.dim; anchors.verticalCenter: parent?.verticalCenter }
        component Val: Num { font.pixelSize: 17; anchors.verticalCenter: parent?.verticalCenter }
        Unit { text: "网络" }
        Val { text: "↓" + panel.rate(DgopService.networkRxRate) }
        Val { text: "↑" + panel.rate(DgopService.networkTxRate) }
        Item { width: 10; height: 1 }
        Unit { text: "磁盘读" }
        Val { text: panel.rate(DgopService.diskReadRate) }
        Unit { text: "写" }
        Val { text: panel.rate(DgopService.diskWriteRate) }
        Item { width: 10; height: 1 }
        Unit { text: "根分区" }
        Val { text: panel.rootDisk?.percent ?? "--" }
        Unit { visible: !!panel.rootDisk?.avail; text: "剩 " + (panel.rootDisk?.avail ?? "") }
    }

    // ── Busiest processes ──
    Row {
        y: 456
        x: panel.lean(468) + 26 + panel.late(4)
        spacing: 4
        Repeater {
            model: [{ id: "cpu", text: "吃 CPU 的" }, { id: "memory", text: "吃内存的" }].concat(panel.hasVram ? [{ id: "vram", text: "吃显存的" }] : [])
            Item {
                id: tab
                required property var modelData
                readonly property bool on: panel.sortBy === modelData.id
                width: name.implicitWidth + 28
                height: 24
                Slab { visible: tab.on; width: tab.width - 6; height: tab.height; color: panel.red }
                Zh { id: name; anchors.centerIn: parent; text: tab.modelData.text; font.weight: Font.Black; font.pixelSize: 14; color: tab.on || tabArea.containsMouse ? "#FFFFFF" : "#8F7480" }
                MouseArea {
                    id: tabArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        panel.sortBy = tab.modelData.id;
                        panel.armed = 0;
                    }
                }
            }
        }
    }
    Repeater {
        model: 5
        Item {
            id: row
            required property int index
            readonly property var p: panel.busiest[index] ?? null
            readonly property bool first: index === 0
            readonly property bool asked: !!p && panel.armed === p.pid
            readonly property bool endable: !!p && ProcessActions.canEnd(p) && !ProcessActions.isCritical(p)
            readonly property color fore: first ? panel.ink : panel.paper
            visible: !!p
            y: 490 + index * 30
            x: panel.lean(y) + 26 + panel.late(index + 4)
            width: 508
            height: 26

            // Figures use the colours of the three rows above; the first row is light, so it gets a darker shade
            component Cell: Num {
                property string kind: ""
                property color tint: panel.paper
                property color deep: panel.ink
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: panel.sortBy === kind ? 18 : 15
                color: row.first ? deep : panel.sortBy === kind ? tint : Qt.darker(tint, 1.35)
            }

            Slab { visible: row.first; x: 4; y: 4; width: 504; height: 26; color: panel.red }
            Slab { visible: row.first; width: 504; height: 26; color: panel.paper }
            Slab { visible: !row.first && over.hovered; width: 504; height: 26; color: "#2A1C22" }
            Num { x: 14; anchors.verticalCenter: parent.verticalCenter; text: row.index + 1; font.pixelSize: 17; color: row.first ? panel.red : panel.dim }
            Zh { x: 40; anchors.verticalCenter: parent.verticalCenter; width: 200; elide: Text.ElideRight; text: row.p?.command ?? ""; font.weight: Font.Black; font.pixelSize: 14; color: row.fore }
            Cell { kind: "cpu"; anchors.rightMargin: panel.hasVram ? 182 : 112; text: (row.p?.cpu ?? 0).toFixed(1) + "%"; tint: panel.violet; deep: "#8A2FA0" }
            Cell { kind: "memory"; anchors.rightMargin: panel.hasVram ? 112 : 42; text: panel.size(row.p?.memoryKB); tint: panel.green; deep: "#0B7A4B" }
            Cell { kind: "vram"; visible: panel.hasVram; anchors.rightMargin: 42; text: row.p?.vramKB > 0 ? panel.size(row.p.vramKB) : "–"; tint: panel.pink; deep: "#C4124F" }
            HoverHandler {
                id: over
            }
            // Click the cross, then click again to confirm; only then is the process ended
            Item {
                visible: row.endable && (over.hovered || row.asked)
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: row.asked ? 54 : 28
                height: 22
                Slab { visible: row.asked; width: 50; height: 22; color: panel.red }
                Zh { visible: row.asked; anchors.centerIn: parent; text: "结束"; font.weight: Font.Black; color: "#FFFFFF" }
                DIcon { visible: !row.asked; anchors.centerIn: parent; name: "close"; size: 18; color: endArea.containsMouse ? panel.red : row.fore }
                MouseArea {
                    id: endArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!row.asked) {
                            panel.armed = row.p.pid;
                            disarm.restart();
                            return;
                        }
                        panel.armed = 0;
                        ProcessActions.run("quit", row.p);
                    }
                }
            }
        }
    }

    Item {
        id: link
        y: 456
        x: panel.lean(468) + 26 + 508 - width + panel.late(5)
        width: more.implicitWidth + 40
        height: 24
        Slab { visible: moreArea.containsMouse; width: parent.width - 5; height: parent.height; color: panel.red }
        Row {
            anchors.centerIn: parent
            spacing: 3
            Zh { id: more; text: "全部进程"; font.weight: Font.Black; font.pixelSize: 14; color: moreArea.containsMouse ? "#FFFFFF" : panel.paper; anchors.verticalCenter: parent.verticalCenter }
            DIcon { name: "chevron_right"; size: 20; color: moreArea.containsMouse ? "#FFFFFF" : panel.red; anchors.verticalCenter: parent.verticalCenter }
        }
        MouseArea {
            id: moreArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                panel.closeRequested();
                PopoutService.showProcessListModal();
            }
        }
    }
}

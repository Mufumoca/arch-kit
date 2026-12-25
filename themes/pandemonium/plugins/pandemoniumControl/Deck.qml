import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.DCommon.Widgets

// Panel content. t runs from 0 to 1 and drives the entrance
Item {
    id: deck

    property string screenName: ""
    property real t: 1
    signal closeRequested
    signal detailRequested(string section)

    width: 464
    height: 652

    readonly property color ink: "#120B0E"
    readonly property color paper: "#F6E8ED"
    readonly property color red: "#FC015A"
    readonly property string cjk: "Source Han Sans CN"
    readonly property real k: 0.07
    readonly property real bodyH: 640
    readonly property string mood: PluginService.globalVars["pandemoniumKeeper"]?.mood ?? "sober"

    function lean(y) {
        return k * (bodyH - y);
    }
    // Item i slides in slightly after the panel
    function late(i) {
        const p = Math.max(0, Math.min(1, (t - 0.18 - i * 0.055) / 0.5));
        return Math.pow(1 - p, 3) * 150;
    }

    // ── Toggles ──
    readonly property bool wired: NetworkService.ethernetConnected || NetworkService.cellularConnected
    readonly property var btDevice: (BluetoothService.adapter?.devices?.values ?? []).find(d => d?.connected) ?? null
    readonly property var rows: [
        {
            icon: NetworkService.ethernetConnected ? "lan" : NetworkService.cellularConnected ? "network_cell" : NetworkService.wifiEnabled ? "wifi" : "wifi_off",
            title: "网络",
            note: NetworkService.wifiToggling ? "切换中…" : NetworkService.ethernetConnected ? "有线已连接" : NetworkService.cellularConnected ? "移动网络" : NetworkService.wifiConnected ? (NetworkService.currentWifiSSID || "已连接") : NetworkService.isConnecting ? "连接中…" : NetworkService.wifiEnabled ? "未连接" : "已关闭",
            on: wired || NetworkService.wifiEnabled,
            usable: NetworkService.networkAvailable,
            section: "network",
            // Wired has nothing to toggle, so a click opens the details
            act: () => wired ? deck.detailRequested("network") : NetworkService.toggleWifiRadio()
        },
        {
            icon: BluetoothService.enabled ? "bluetooth" : "bluetooth_disabled",
            title: "蓝牙",
            note: !BluetoothService.available ? "没有适配器" : btDevice ? (btDevice.name || btDevice.deviceName || "已连接") : BluetoothService.enabled ? "没有设备" : "",
            on: BluetoothService.enabled,
            usable: BluetoothService.available,
            section: "bluetooth",
            act: () => BluetoothService.toggleBluetooth()
        },
        {
            icon: "do_not_disturb_on",
            title: "勿扰",
            note: SessionData.doNotDisturb ? "已开启" : "",
            on: SessionData.doNotDisturb,
            usable: true,
            section: "",
            act: () => SessionData.setDoNotDisturb(!SessionData.doNotDisturb, 0)
        },
        {
            icon: "nightlight",
            title: "夜灯",
            note: !NightModeService.automationAvailable ? "不可用" : NightModeService.nightModeEnabled ? SessionData.nightModeTemperature + "K" : "",
            on: NightModeService.nightModeEnabled,
            usable: NightModeService.automationAvailable,
            section: "",
            act: () => NightModeService.toggleNightMode()
        },
        {
            icon: "local_cafe",
            title: "不熄屏",
            note: SessionService.idleInhibited ? "已开启" : "",
            on: SessionService.idleInhibited,
            usable: true,
            section: "",
            act: () => SessionService.toggleIdleInhibit(0)
        }
    ]

    // ── Volume and brightness ──
    readonly property var sink: AudioService.sink
    readonly property bool muted: sink?.audio?.muted ?? false
    readonly property var lights: {
        CacheData.brightnessDevicePins;
        BrightnessService.devices;
        BrightnessService.currentDevice;
        return BrightnessService.sliderDefaultTargets(screenName, "", false);
    }
    readonly property string light: lights.length > 0 ? lights[0] : ""
    readonly property var lightInfo: {
        BrightnessService.devices;
        return light ? BrightnessService.getCurrentDeviceInfoByName(light) : null;
    }

    function setVolume(v) {
        if (!sink?.audio)
            return;
        SessionData.suppressOSDTemporarily();
        AudioService.setNodeVolume(sink, v / 100);
        if (v > 0 && sink.audio.muted)
            sink.audio.muted = false;
    }
    function toggleMute() {
        if (!sink?.audio)
            return;
        SessionData.suppressOSDTemporarily();
        sink.audio.muted = !sink.audio.muted;
    }

    component Label: Text {
        color: deck.paper
        font.family: deck.cjk
        font.weight: Font.Black
        font.pixelSize: 23
        verticalAlignment: Text.AlignVCenter
    }

    component Meter: Item {
        id: meter
        property string icon: ""
        property real value: 0
        property real from: 0
        property real to: 100
        property real step: 5
        property bool usable: true
        property bool dim: false
        property real held: 0
        property real wheelAcc: 0
        readonly property bool dragging: grab.pressed
        readonly property real shown: dragging ? held : value
        readonly property real ratio: to > from ? Math.max(0, Math.min(1, (shown - from) / (to - from))) : 0
        signal moved(real v)
        signal iconClicked

        width: 344
        height: 36
        opacity: usable ? 1 : 0.35

        DIcon {
            x: 20
            anchors.verticalCenter: parent.verticalCenter
            name: meter.icon
            size: 24
            color: iconArea.containsMouse ? deck.red : deck.paper
            MouseArea {
                id: iconArea
                anchors.fill: parent
                anchors.margins: -8
                enabled: meter.usable
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: meter.iconClicked()
            }
        }
        Item {
            id: track
            x: 62
            width: 208
            height: parent.height
            Slab { y: 14; width: track.width; height: 8; color: "#3A2A32" }
            Slab { y: 14; width: track.width * meter.ratio; height: 8; color: meter.dim ? "#8F7480" : "#F098AE" }
            Slab { x: track.width * meter.ratio - 3; y: grab.containsMouse || meter.dragging ? 3 : 6; width: 6; height: 36 - y * 2; color: deck.paper }

            MouseArea {
                id: grab
                anchors.fill: parent
                anchors.leftMargin: -8
                anchors.rightMargin: -8
                enabled: meter.usable
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                function seek(x) {
                    const f = Math.max(0, Math.min(1, (x - 8) / track.width));
                    const v = Math.round(meter.from + f * (meter.to - meter.from));
                    if (v === meter.held)
                        return;
                    meter.held = v;
                    meter.moved(v);
                }
                onPressed: mouse => {
                    meter.held = -1;
                    seek(mouse.x);
                }
                onPositionChanged: mouse => {
                    if (pressed)
                        seek(mouse.x);
                }
                onWheel: wheel => {
                    meter.wheelAcc += wheel.angleDelta.y;
                    const n = Math.trunc(meter.wheelAcc / 120);
                    if (n === 0)
                        return;
                    meter.wheelAcc -= n * 120;
                    meter.moved(Math.max(meter.from, Math.min(meter.to, Math.round(meter.value) + n * meter.step)));
                }
            }
        }
        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(meter.shown)
            color: meter.dim ? "#8F7480" : deck.paper
            font.family: "C059"
            font.weight: Font.Bold
            font.italic: true
            font.pixelSize: 28
        }
    }

    // Swallow clicks on the panel so they do not count as clicks outside
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    Slab { x: 12; y: 12; width: 400; height: deck.bodyH; k: deck.k; color: deck.red }
    Slab { width: 400; height: deck.bodyH; k: deck.k; color: deck.ink }
    Eyes { x: deck.lean(140) - 34 + deck.late(0); y: 34; width: 420; height: 104; mood: deck.mood }

    Repeater {
        id: list
        model: deck.rows.length

        Item {
            id: row
            required property int index
            readonly property var d: deck.rows[index]
            readonly property bool lit: d.on && d.usable
            readonly property color tint: lit ? deck.ink : hover.containsMouse ? deck.paper : "#B79CA7"
            property real nudge: hover.containsMouse && d.usable ? 8 : 0

            y: 176 + index * 56
            x: deck.lean(y) + 26 + nudge + deck.late(index + 1)
            width: 344
            height: 44
            opacity: d.usable ? 1 : 0.5

            Behavior on nudge {
                enabled: !Theme.reduceMotion
                NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
            }

            Slab { visible: row.lit; x: 6; y: 6; width: 340; height: 44; color: deck.red }
            Slab { visible: row.lit; width: 340; height: 44; color: deck.paper }
            Slab { visible: !row.lit && hover.containsMouse && row.d.usable; x: 4; y: 8; width: 5; height: 28; color: deck.red }

            DIcon {
                x: 24
                anchors.verticalCenter: parent.verticalCenter
                name: row.d.icon
                size: 26
                color: row.lit ? deck.ink : hover.containsMouse ? deck.paper : "#8F7480"
            }
            Label {
                id: title
                x: 64
                anchors.verticalCenter: parent.verticalCenter
                text: row.d.title
                color: row.tint
            }
            Label {
                anchors.left: title.right
                anchors.leftMargin: 14
                anchors.right: parent.right
                anchors.rightMargin: row.d.section && row.d.usable ? 46 : 18
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                text: row.d.note
                font.pixelSize: 13
                font.weight: Font.Medium
                color: row.lit ? "#6B4552" : "#A98E99"
            }
            MouseArea {
                id: hover
                anchors.fill: parent
                enabled: row.d.usable
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: row.d.act()
            }
            Item {
                visible: row.d.section !== "" && row.d.usable
                anchors.right: parent.right
                anchors.rightMargin: 4
                width: 40
                height: parent.height
                DIcon {
                    anchors.centerIn: parent
                    name: "chevron_right"
                    size: 24
                    color: more.containsMouse ? deck.red : row.d.on ? deck.ink : "#8F7480"
                }
                MouseArea {
                    id: more
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: deck.detailRequested(row.d.section)
                }
            }
        }
    }

    Meter {
        id: volume
        objectName: "volume"
        y: 474
        x: deck.lean(y) + 26 + deck.late(6)
        icon: AudioService.volumeIconName(deck.sink)
        usable: !!deck.sink?.audio
        dim: deck.muted
        value: usable ? Math.round(AudioService.getNodeVolume(deck.sink) * 100) : 0
        to: AudioService.sinkMaxVolume
        step: AudioService.wheelVolumeStep
        onMoved: v => deck.setVolume(v)
        onIconClicked: deck.toggleMute()
    }
    Meter {
        id: brightness
        objectName: "brightness"
        y: 520
        x: deck.lean(y) + 26 + deck.late(7)
        icon: "light_mode"
        usable: BrightnessService.brightnessAvailable && deck.light !== ""
        value: {
            BrightnessService.brightnessVersion;
            return deck.light ? BrightnessService.getDeviceBrightness(deck.light) : 0;
        }
        from: BrightnessService.brightnessMinimum(deck.lightInfo)
        to: BrightnessService.brightnessMaximum(deck.lightInfo)
        onMoved: v => BrightnessService.setGroupBrightness(v, deck.lights, true)
        onIconClicked: deck.detailRequested("brightnessSlider")
    }

    Row {
        id: footer
        x: deck.lean(590) + 40 + deck.late(8)
        y: 576
        spacing: 14
        Repeater {
            model: [
                { icon: "lock", text: "锁屏", hot: false, run: () => Quickshell.execDetached(["dms", "ipc", "call", "lock", "lock"]) },
                { icon: "settings", text: "设置", hot: false, run: () => PopoutService.openSettings() },
                { icon: "power_settings_new", text: "电源", hot: true, run: () => PopoutService.openPowerMenu() }
            ]
            Item {
                id: action
                required property var modelData
                readonly property color tint: press.containsMouse ? "#FFFFFF" : modelData.hot ? deck.red : deck.paper
                width: inner.implicitWidth + 28
                height: 36
                Slab { visible: press.containsMouse; width: parent.width - 8; height: parent.height; color: deck.red }
                Row {
                    id: inner
                    anchors.centerIn: parent
                    spacing: 7
                    DIcon { name: action.modelData.icon; size: 21; color: action.tint; anchors.verticalCenter: parent.verticalCenter }
                    Label { text: action.modelData.text; font.pixelSize: 15; color: action.tint; anchors.verticalCenter: parent.verticalCenter }
                }
                MouseArea {
                    id: press
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        deck.closeRequested();
                        action.modelData.run();
                    }
                }
            }
        }
    }
}

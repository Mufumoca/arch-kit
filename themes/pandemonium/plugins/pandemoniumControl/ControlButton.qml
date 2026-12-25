import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins

// Bar button that replaces DMS's control center button
PluginComponent {
    id: root

    layerNamespacePlugin: "pandemonium-control"

    readonly property bool open: PluginService.globalVars["pandemoniumControl"]?.open === true
    readonly property var icons: {
        const out = [NetworkService.ethernetConnected ? "lan" : NetworkService.wifiConnected ? NetworkService.wifiSignalIcon : "wifi_off"];
        if (BluetoothService.enabled)
            out.push("bluetooth");
        out.push(AudioService.sinkVolumeIconName);
        return out;
    }
    property real wheelAcc: 0

    pillClickAction: () => PluginService.setGlobalVar("pandemoniumControl", "toggle", {
            screen: parentScreen?.name ?? "",
            at: Date.now()
        })
    pillRightClickAction: () => openOriginal("")
    pillWheelAction: wheel => {
        wheelAcc += wheel.angleDelta.y;
        const n = Math.trunc(wheelAcc / 120);
        const sink = AudioService.sink;
        if (n === 0 || !sink?.audio)
            return;
        wheelAcc -= n * 120;
        const now = Math.round(AudioService.getNodeVolume(sink) * 100);
        AudioService.setNodeVolume(sink, Math.max(0, Math.min(AudioService.sinkMaxVolume, now + n * AudioService.wheelVolumeStep)) / 100);
    }

    // With its own button replaced, DMS cannot find where to open the control center; provide the position here
    function openOriginal(section) {
        const loader = PopoutService.controlCenterLoader;
        const anchor = pillAnchor();
        if (!loader || !anchor)
            return;
        loader.active = true;
        const popout = loader.item;
        if (!popout)
            return;
        popout.triggerScreen = anchor.screen;
        popout.setTriggerPosition(anchor.trigger.x, anchor.trigger.y, anchor.trigger.width, anchor.section, anchor.screen, anchor.position, anchor.thickness, anchor.spacing, anchor.config, root);
        popout.pendingSection = section;
        PopoutManager.requestPopout(popout, undefined, "controlCenter");
    }

    Connections {
        target: PluginService
        function onGlobalVarChanged(id, name) {
            if (id !== "pandemoniumControl" || name !== "detail")
                return;
            const want = PluginService.globalVars[id].detail;
            if (want.screen === (root.parentScreen?.name ?? ""))
                root.openOriginal(want.section);
        }
    }

    component Icons: Grid {
        property bool tall: false
        columns: tall ? 1 : root.icons.length
        spacing: 7
        Repeater {
            model: root.icons
            DIcon {
                required property string modelData
                name: modelData
                size: root.iconSize
                color: root.open ? "#FFFFFF" : Theme.widgetIconColor
            }
        }
    }

    horizontalBarPill: Component {
        Item {
            implicitWidth: row.implicitWidth + 12
            implicitHeight: root.widgetThickness * 0.74
            Slab { visible: root.open; x: 2; y: 2; width: parent.width - 5; height: parent.height; color: Theme.surfaceText }
            Slab { visible: root.open; width: parent.width - 5; height: parent.height; color: "#FC015A" }
            Icons { id: row; anchors.centerIn: parent }
        }
    }
    verticalBarPill: Component {
        Icons { tall: true }
    }
}

import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins

// Bar button that replaces DMS's launcher button
PluginComponent {
    id: root

    layerNamespacePlugin: "pandemonium-launcher"

    readonly property bool open: PluginService.globalVars["pandemoniumLauncher"]?.open === true

    pillClickAction: () => PluginService.setGlobalVar("pandemoniumLauncher", "toggle", {
            screen: parentScreen?.name ?? "",
            at: Date.now()
        })
    pillRightClickAction: () => PopoutService.toggleDankLauncherV2()

    component Mark: Item {
        implicitWidth: root.iconSize + 10
        implicitHeight: root.widgetThickness * 0.74
        Slab { visible: root.open; x: 2; y: 2; width: parent.width - 5; height: parent.height; color: Theme.surfaceText }
        Slab { visible: root.open; width: parent.width - 5; height: parent.height; color: "#FC015A" }
        DIcon {
            anchors.centerIn: parent
            name: "wine_bar"
            size: root.iconSize + 2
            color: root.open ? "#FFFFFF" : Theme.widgetIconColor
        }
    }

    horizontalBarPill: Component {
        Mark {}
    }
    verticalBarPill: Component {
        Mark {}
    }
}

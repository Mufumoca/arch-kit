import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services

Item {
    id: root

    property var pluginService: null
    property string pluginId: "pandemoniumDock"

    // Takes the place of docks at the bottom that are switched off in DMS, and steps back when they are switched on again
    readonly property var slots: {
        const out = [];
        for (const config of SettingsData.dockConfigs) {
            if (config.enabled || config.position !== SettingsData.Position.Bottom)
                continue;
            for (const screen of Quickshell.screens)
                if (SettingsData.isScreenInPreferences(screen, config.screenPreferences))
                    out.push(JSON.stringify([screen.name, config.id]));
        }
        return out;
    }
    property var docks: ({})

    Variants {
        model: root.slots
        delegate: Component {
            Dock {
                Component.onCompleted: root.docks[modelData] = this
                Component.onDestruction: delete root.docks[modelData]
            }
        }
    }

    IpcHandler {
        target: "pandemonium-dock"

        // Show the dock for a moment, as if the pointer had touched the edge
        function peek(): string {
            for (const key in root.docks)
                root.docks[key].peek();
            return "OK";
        }
        function status(): string {
            return Object.keys(root.docks).map(key => root.docks[key].describe()).join("\n");
        }
    }
}

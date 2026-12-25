import QtQuick
import qs.Common
import qs.Services
import qs.Widgets

// One app on the dock: its icon, with a dash for every open window
Item {
    id: seat

    required property var host

    // Set by Springs
    property var entry: null
    property int flat: -1
    property int hot: -1
    property bool lit: false
    property bool away: false
    property bool seated: false
    property real place: 0
    property real show: 0
    property real hop: 0
    property real lift: 0

    // DMS's menus and window previews read these from the button they belong to
    readonly property var appData: entry
    readonly property var dockApps: host.strip
    readonly property var previewToplevels: WindowCaptureService.available && entry && entry.type !== "folder" ? host.windowsOf(entry) : []
    readonly property bool showsWindowPreview: previewToplevels.length > 0
    function activateWindow(toplevel) {
        CompositorService.activateToplevel(toplevel);
    }

    readonly property real k: host.k
    readonly property bool divider: entry?.type === "separator"
    readonly property int count: !entry || divider ? 0 : entry.type === "window" ? 1 : entry.windowCount ?? (entry.isRunning ? 1 : 0)
    readonly property bool launching: count === 0 && (host.waiting[entry?.appId] ?? 0) > 0
    readonly property bool urgent: count > 0 && host.urgent.length > 0 && host.windowsOf(entry).some(t => host.urgent.includes(t.niriWindowId))
    readonly property real grown: 1 + lift * host.grow

    visible: seated
    z: away ? 0 : 1 + lift
    width: host.pitch * grown
    height: host.config.iconSize * grown
    x: place - width / 2
    y: host.baseline - height

    function clink() {
        if (!Theme.reduceMotion)
            knock.restart();
    }

    property real held: lit && !away ? 1 : 0
    Behavior on held {
        enabled: !Theme.reduceMotion
        SpringAnimation { spring: 4; damping: 0.34; epsilon: 0.004 }
    }
    property real awake: count > 0 || launching ? 1 : 0
    Behavior on awake {
        enabled: !Theme.reduceMotion && seat.seated
        NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
    }

    Slab {
        visible: seat.divider
        x: (parent.width - width) / 2
        y: (parent.height - height) / 2
        width: 2 * seat.k
        height: 30 * seat.k
        color: "#5A4450"
        opacity: seat.show
    }

    // ── Icon ──
    Item {
        id: icon
        visible: !seat.divider
        readonly property real size: seat.host.config.iconSize
        property real shake: 0
        width: size
        height: size
        x: (parent.width - width) / 2
        // Up from below when it arrives, down again when it leaves
        y: parent.height - height - seat.held * 3 * seat.k - Math.max(-3 * seat.k, seat.hop) + (1 - seat.show) * (seat.away ? 34 : 46) * seat.k
        scale: seat.grown * (0.6 + 0.4 * Math.min(1.1, seat.show))
        rotation: shake
        transformOrigin: Item.Bottom
        opacity: Math.max(0, Math.min(1, seat.show * 1.5)) * (0.5 + 0.5 * Math.max(seat.awake, seat.lift))

        Loader {
            anchors.centerIn: parent
            sourceComponent: !seat.entry || seat.divider ? null : seat.entry.type === "folder" ? folderIcon : seat.entry.isCoreApp ? coreIcon : appIcon
            // Loaded larger than shown so that it stays sharp when it grows
            Component {
                id: appIcon
                AppIcon { iconSize: icon.size * 1.5; scale: 1 / 1.5; appId: seat.entry?.appId ?? ""; window: seat.entry?.toplevel ?? null }
            }
            Component {
                id: coreIcon
                AppIconRenderer { width: icon.size; height: width; iconSize: width; iconValue: seat.entry?.coreAppData?.icon ?? ""; iconColor: seat.held > 0.5 ? "#120B0E" : "#FFFFFF" }
            }
            Component {
                id: folderIcon
                AppFolderIcon { width: icon.size; height: width; loadScale: 1.5; members: seat.dockApps.folderMembers(seat.entry.folder, maxPreviewItems); materialIcon: seat.entry.folder.icon || "" }
            }
        }

        SequentialAnimation {
            id: knock
            NumberAnimation { target: icon; property: "shake"; to: -9; duration: 60; easing.type: Easing.OutQuad }
            NumberAnimation { target: icon; property: "shake"; to: 6; duration: 90; easing.type: Easing.InOutQuad }
            NumberAnimation { target: icon; property: "shake"; to: 0; duration: 130; easing.type: Easing.OutQuad }
        }
        // Rocks while the app starts or when a window asks for attention
        SequentialAnimation {
            running: (seat.launching || seat.urgent) && seat.host.reveal && !Theme.reduceMotion
            loops: Animation.Infinite
            onStopped: icon.shake = 0
            NumberAnimation { target: icon; property: "shake"; to: 7; duration: 90; easing.type: Easing.OutQuad }
            NumberAnimation { target: icon; property: "shake"; to: -7; duration: 150; easing.type: Easing.InOutQuad }
            NumberAnimation { target: icon; property: "shake"; to: 0; duration: 90; easing.type: Easing.InQuad }
            PauseAnimation { duration: seat.urgent ? 420 : 160 }
        }
    }

    // ── One dash per window ──
    Row {
        visible: !seat.divider
        x: (parent.width - width) / 2
        y: parent.height + 3 * seat.k
        spacing: 3 * seat.k
        opacity: seat.show
        Repeater {
            model: 4
            Slab {
                id: dash
                required property int index
                property real drawn: index < seat.count && !seat.away ? 1 : 0
                Behavior on drawn {
                    enabled: !Theme.reduceMotion && seat.seated
                    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                }
                visible: drawn > 0
                width: (seat.count > 1 ? 9 : 12) * seat.k * drawn
                height: 3 * seat.k
                k: 0.6
                color: "#FC015A"
            }
        }
    }
}

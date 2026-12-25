import QtQuick
import QtQuick.Shapes
import qs.Common
import qs.Services
import qs.Modules.Plugins

DesktopPluginComponent {
    id: root

    property var screen: null
    property real defaultWidth: 640
    property real defaultHeight: 320
    minWidth: 240
    minHeight: 160

    readonly property var vars: PluginService.globalVars["pandemoniumKeeper"] ?? ({})
    readonly property string mood: vars.mood ?? "sober"
    // Stop animating while covered by windows, to spare the GPU
    readonly property bool covered: {
        const ws = NiriService.allWorkspaces.find(w => w.is_active && w.output === (screen?.name ?? ""));
        return !!ws && NiriService.windows.some(w => w.workspace_id === ws.id);
    }
    readonly property real wobble: mood === "drunk" ? 2.2 : mood === "tipsy" ? 1.4 : 0

    onScreenChanged: placeTimer.restart()
    onInstanceIdChanged: placeTimer.restart()

    // DMS does not save anything written while it loads its settings, so place the card afterwards
    Timer {
        id: placeTimer
        interval: 1500
        onTriggered: root.place()
    }

    // Bottom right the first time; after that, wherever the user drags it
    function place() {
        if (!instanceId || !screen)
            return;
        // DMS stores a centred position while loading, so keep our own record of the screens already done
        const key = SettingsData.getScreenDisplayName(screen);
        const placed = SettingsData.getDesktopWidgetInstance(instanceId)?.config?.cornerPlaced ?? [];
        if (placed.includes(key))
            return;
        const s = Math.max(screen.width / 2560, screen.height / 1440);
        const w = Math.round(800 * s), h = Math.round(400 * s), gap = Math.round(40 * s);
        SessionData.updateDesktopWidgetInstancePosition(instanceId, key, {
            x: screen.width - w - gap,
            y: screen.height - h - gap,
            width: w,
            height: h,
            anchorX: "start",
            anchorY: "start"
        });
        SettingsData.updateDesktopWidgetInstanceConfig(instanceId, {
            cornerPlaced: placed.concat([key])
        });
    }

    Item {
        id: stand
        anchors.right: parent.right
        anchors.rightMargin: root.height * 0.07
        anchors.verticalCenter: parent.verticalCenter
        height: parent.height * 0.8
        width: height * 1300 / 1186

        Item {
            id: body
            property real sway: 0
            width: parent.width
            height: parent.height
            transformOrigin: Item.Bottom
            rotation: 4 + sway * root.wobble

            Rectangle { x: 10; y: 10; width: parent.width; height: parent.height; color: "#FC015A"; antialiasing: true }
            Rectangle { anchors.fill: parent; color: "#120B0E"; antialiasing: true }
            Image {
                anchors.fill: parent
                anchors.margins: 6
                source: Qt.resolvedUrl("art/femme-" + root.mood + ".png")
                fillMode: Image.PreserveAspectCrop
                mipmap: true
                antialiasing: true
            }

            SequentialAnimation on sway {
                running: root.wobble > 0 && !root.covered && !Theme.reduceMotion
                loops: Animation.Infinite
                NumberAnimation { to: 1; duration: 1100; easing.type: Easing.InOutSine }
                NumberAnimation { to: -1; duration: 2200; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0; duration: 1100; easing.type: Easing.InOutSine }
            }
            SequentialAnimation {
                id: hop
                NumberAnimation { target: body; property: "y"; to: 12; duration: 90; easing.type: Easing.OutQuad }
                NumberAnimation { target: body; property: "y"; to: 0; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 3 }
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: !root.editMode
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                hop.restart();
                PluginService.setGlobalVar("pandemoniumKeeper", "poke", Date.now());
            }
        }
    }

    property bool editMode: false

    Item {
        id: bubble
        readonly property real u: root.height / 320
        property bool shown: false
        anchors.right: stand.left
        anchors.rightMargin: -14 * u
        y: root.height * 0.34
        width: Math.min(root.width - stand.width + 24 * u, words.implicitWidth + 56 * u)
        height: words.height + 34 * u
        visible: opacity > 0
        opacity: shown ? 1 : 0
        rotation: -4
        Behavior on opacity {
            NumberAnimation { duration: Theme.shortDuration }
        }

        Repeater {
            model: [{ d: 7, c: "#FC015A" }, { d: 0, c: "#FFFFFF" }, { d: -1, c: "#120B0E" }]
            Shape {
                id: slab
                required property var modelData
                readonly property real inset: modelData.d < 0 ? 4 : 0
                anchors.fill: parent
                anchors.margins: inset
                transform: Translate { x: Math.max(0, slab.modelData.d); y: Math.max(0, slab.modelData.d) }
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1
                    fillColor: slab.modelData.c
                    startX: 14
                    startY: 0
                    PathLine { x: slab.width; y: 5 }
                    PathLine { x: slab.width - 12; y: slab.height }
                    PathLine { x: 0; y: slab.height - 6 }
                }
            }
        }
        Text {
            id: words
            anchors.centerIn: parent
            width: Math.min(implicitWidth, root.width - stand.width - 32 * bubble.u)
            text: root.vars.line?.text ?? ""
            color: "#FFFFFF"
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            font.family: "Source Han Sans CN"
            font.weight: Font.Black
            font.pixelSize: 17 * bubble.u
        }
        Timer {
            id: hush
            interval: 7000
            onTriggered: bubble.shown = false
        }
        Connections {
            target: root
            function onVarsChanged() {
                if ((root.vars.line?.at ?? 0) === bubble.lastAt)
                    return;
                bubble.lastAt = root.vars.line.at;
                bubble.shown = true;
                hush.restart();
            }
        }
        property real lastAt: 0
    }
}

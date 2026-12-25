import QtQuick
import QtQuick.Shapes
import qs.Common
import qs.Services
import qs.Modules.Plugins

PluginComponent {
    id: root

    layerNamespacePlugin: "pandemonium-shots"

    readonly property string screenName: parentScreen?.name ?? ""
    readonly property real glassH: Math.max(14, Math.round(widgetThickness * 0.66))
    readonly property real glassW: Math.round(glassH * 0.78)
    property real wheelAcc: 0

    readonly property var shots: {
        const counts = {};
        for (const w of NiriService.windows)
            counts[w.workspace_id] = (counts[w.workspace_id] || 0) + 1;
        return NiriService.allWorkspaces.filter(w => !screenName || w.output === screenName).map(w => ({
                    id: w.id,
                    label: w.name || String(w.idx),
                    active: w.is_active,
                    urgent: w.is_urgent,
                    windows: counts[w.id] || 0
                }));
    }

    function step(dir) {
        const i = shots.findIndex(s => s.active);
        if (i >= 0 && shots[i + dir])
            NiriService.switchToWorkspace(shots[i + dir].id);
    }

    // Touchpads send many small deltas; switch only after a full step
    pillWheelAction: wheel => {
        wheelAcc += wheel.angleDelta.y || wheel.angleDelta.x;
        if (Math.abs(wheelAcc) < 120)
            return;
        step(wheelAcc > 0 ? -1 : 1);
        wheelAcc = 0;
    }

    // Inline components cannot see outer ids, so every value comes in through properties
    component ShotGlass: Item {
        id: glass

        property real level: 0
        property color liquid: "#F098AE"
        property color rim: Theme.surfaceText

        readonly property real taper: width * 0.16
        readonly property real base: Math.max(2, height * 0.14)
        readonly property real surfaceY: (height - base) - level * (height - base - 2)

        function inset(y) {
            return taper * (y / height);
        }

        Behavior on level {
            enabled: !Theme.reduceMotion
            NumberAnimation {
                duration: Theme.mediumDuration
                easing.type: Easing.OutBack
            }
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: -1
                fillColor: glass.level > 0.02 ? glass.liquid : "transparent"
                startX: glass.inset(glass.surfaceY) + 1
                startY: glass.surfaceY
                PathLine { x: glass.width - glass.inset(glass.surfaceY) - 1; y: glass.surfaceY }
                PathLine { x: glass.width - glass.inset(glass.height - glass.base) - 1; y: glass.height - glass.base }
                PathLine { x: glass.inset(glass.height - glass.base) + 1; y: glass.height - glass.base }
            }

            ShapePath {
                strokeWidth: 1.5
                strokeColor: glass.rim
                fillColor: "transparent"
                joinStyle: ShapePath.MiterJoin
                startX: 0.75
                startY: 0.75
                PathLine { x: glass.taper; y: glass.height - 0.75 }
                PathLine { x: glass.width - glass.taper; y: glass.height - 0.75 }
                PathLine { x: glass.width - 0.75; y: 0.75 }
            }
        }
    }

    component SlashBlock: Item {
        id: slash

        property color fill: "#FC015A"
        property real lean: height * 0.28

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillColor: slash.fill
                startX: slash.lean
                startY: 0
                PathLine { x: slash.width; y: 0 }
                PathLine { x: slash.width - slash.lean; y: slash.height }
                PathLine { x: 0; y: slash.height }
            }
        }
    }

    component Shot: Item {
        id: shot

        property var ws: null
        property real glassW: 16
        property real glassH: 20
        property int textSize: 13
        property bool vertical: false

        readonly property bool active: ws?.active ?? false
        readonly property bool urgent: ws?.urgent ?? false
        readonly property bool showLabel: active && !vertical

        signal picked

        implicitWidth: showLabel ? glassW + label.implicitWidth + glassH * 0.95 : glassW + 2
        implicitHeight: glassH + 4

        Behavior on implicitWidth {
            enabled: !Theme.reduceMotion
            NumberAnimation {
                duration: Theme.shortDuration
                easing.type: Easing.OutCubic
            }
        }

        // Two offset slanted blocks: white below, red on top
        SlashBlock {
            visible: shot.active
            x: 2
            y: 2
            width: parent.width
            height: parent.height
            fill: Theme.surfaceText
        }
        SlashBlock {
            visible: shot.active
            width: parent.width
            height: parent.height
            fill: "#FC015A"
        }

        ShotGlass {
            id: glassItem
            x: shot.showLabel ? shot.glassH * 0.34 : (shot.width - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            width: shot.active ? shot.glassW * 0.86 : shot.glassW
            height: shot.active ? shot.glassH * 0.86 : shot.glassH
            rotation: shot.active ? -8 : 0
            level: shot.active ? 0.86 : (shot.ws?.windows ?? 0) > 0 ? 0.45 : 0
            liquid: shot.urgent ? "#FFC247" : shot.active ? "#FFFFFF" : "#F098AE"
            rim: shot.active ? "#FFFFFF" : shot.urgent ? "#FFC247" : (shot.ws?.windows ?? 0) > 0 ? Theme.surfaceText : Theme.outline
        }

        Text {
            id: label
            visible: shot.showLabel
            anchors.left: glassItem.right
            anchors.leftMargin: shot.glassH * 0.18
            anchors.verticalCenter: parent.verticalCenter
            text: shot.ws?.label ?? ""
            color: "#FFFFFF"
            font.family: "C059"
            font.weight: Font.Bold
            font.italic: true
            font.pixelSize: shot.textSize + 3
        }

        MouseArea {
            anchors.fill: parent
            anchors.margins: -2
            cursorShape: Qt.PointingHandCursor
            onClicked: shot.picked()
        }
    }

    // The model is a count, not an array: an array would rebuild the glasses on every update and lose the pouring animation
    horizontalBarPill: Component {
        Row {
            spacing: Math.round(root.glassH * 0.3)
            Repeater {
                model: root.shots.length
                Shot {
                    required property int index
                    anchors.verticalCenter: parent?.verticalCenter
                    ws: root.shots[index] ?? null
                    glassW: root.glassW
                    glassH: root.glassH
                    textSize: root.textSize
                    onPicked: NiriService.switchToWorkspace(ws.id)
                }
            }
        }
    }

    verticalBarPill: Component {
        Column {
            spacing: Math.round(root.glassH * 0.3)
            Repeater {
                model: root.shots.length
                Shot {
                    required property int index
                    anchors.horizontalCenter: parent?.horizontalCenter
                    ws: root.shots[index] ?? null
                    vertical: true
                    glassW: root.glassW
                    glassH: root.glassH
                    textSize: root.textSize
                    onPicked: NiriService.switchToWorkspace(ws.id)
                }
            }
        }
    }
}

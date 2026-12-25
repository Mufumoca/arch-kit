import QtQuick
import QtQuick.Shapes
import qs.Common
import qs.Services
import qs.Modules.Plugins

PluginComponent {
    id: root

    layerNamespacePlugin: "pandemonium-board"

    readonly property real cpu: DgopService.cpuUsage
    readonly property real ram: DgopService.memoryUsage
    readonly property real gaugeH: Math.max(14, Math.round(widgetThickness * 0.68))

    // No sampling while the bar is hidden
    property Ref statsRef: Ref {
        service: DgopService
        modules: ["cpu", "memory"]
        active: root.surfaceLive
    }

    pillClickAction: () => PluginService.setGlobalVar("pandemoniumBoard", "toggle", {
            screen: parentScreen?.name ?? "",
            at: Date.now()
        })
    pillRightClickAction: () => openOriginal()

    // Go through PopoutManager like DMS's own widgets, so it handles toggling and exclusivity; the popout is lazy-loaded and must be activated first
    function openOriginal() {
        const loader = PopoutService.processListPopoutLoader;
        const anchor = pillAnchor();
        if (!loader || !anchor)
            return;
        loader.active = true;
        const popout = loader.item;
        if (!popout)
            return;
        if (!popout.shouldBeVisible)
            popout.configure({
                style: "processes"
            });
        popout.setTriggerPosition(anchor.trigger.x, anchor.trigger.y, anchor.trigger.width, section, anchor.screen, anchor.position, anchor.thickness, anchor.spacing, anchor.config, root);
        PopoutManager.requestPopout(popout, undefined, popoutTriggerId);
    }

    component Gauge: Rectangle {
        id: gauge

        property real value: 0
        property color liquid: "#CF7BE0"

        width: 6
        color: "#120B0E"
        border.width: 1
        border.color: Theme.outline

        Rectangle {
            x: 1
            width: parent.width - 2
            height: (parent.height - 2) * Math.max(0, Math.min(100, gauge.value)) / 100
            y: parent.height - 1 - height
            color: gauge.value >= 85 ? "#FC015A" : gauge.liquid

            Behavior on height {
                enabled: !Theme.reduceMotion
                NumberAnimation {
                    duration: Theme.mediumDuration
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    // Slanted label + serif score
    component Score: Row {
        id: score

        property string tag: ""
        property real value: 0
        property color accent: "#CF7BE0"
        property int textSize: 13
        readonly property bool hot: value >= 85

        spacing: 4

        Item {
            id: chip
            anchors.verticalCenter: parent.verticalCenter
            width: tagText.implicitWidth + 12
            height: tagText.implicitHeight + 2

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1
                    fillColor: score.hot ? "#FC015A" : score.accent
                    startX: 5
                    startY: 0
                    PathLine { x: chip.width; y: 0 }
                    PathLine { x: chip.width - 5; y: chip.height }
                    PathLine { x: 0; y: chip.height }
                }
            }
            Text {
                id: tagText
                anchors.centerIn: parent
                text: score.tag
                color: score.hot ? "#FFFFFF" : "#120B0E"
                font.family: Theme.fontFamily
                font.weight: Font.Black
                font.italic: true
                font.pixelSize: Math.max(9, score.textSize - 3)
            }
        }

        // Reserve three digits so the bar does not shift as the value changes
        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: metrics.width
            height: number.implicitHeight

            TextMetrics {
                id: metrics
                font: number.font
                text: "100"
            }
            Text {
                id: number
                anchors.centerIn: parent
                text: Math.round(score.value)
                color: score.hot ? "#FC015A" : Theme.surfaceText
                font.family: "C059"
                font.weight: Font.Bold
                font.pixelSize: score.textSize + 4
            }
        }
    }

    horizontalBarPill: Component {
        Row {
            spacing: 6

            Gauge {
                anchors.verticalCenter: parent.verticalCenter
                height: root.gaugeH
                value: root.cpu
                liquid: "#CF7BE0"
            }
            Score {
                anchors.verticalCenter: parent.verticalCenter
                tag: "CPU"
                value: root.cpu
                accent: "#CF7BE0"
                textSize: root.textSize
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 2
                height: root.gaugeH
                rotation: 14
                antialiasing: true
                color: "#F098AE"
            }
            Score {
                anchors.verticalCenter: parent.verticalCenter
                tag: "RAM"
                value: root.ram
                accent: "#17C17C"
                textSize: root.textSize
            }
            Gauge {
                anchors.verticalCenter: parent.verticalCenter
                height: root.gaugeH
                value: root.ram
                liquid: "#17C17C"
            }
        }
    }

    verticalBarPill: Component {
        Row {
            spacing: 4
            Gauge {
                height: root.gaugeH * 1.6
                value: root.cpu
                liquid: "#CF7BE0"
            }
            Gauge {
                height: root.gaugeH * 1.6
                value: root.ram
                liquid: "#17C17C"
            }
        }
    }
}

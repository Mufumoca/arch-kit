import QtQuick
import qs.Common
import qs.Services
import qs.Modules.Plugins

PluginComponent {
    id: root

    layerNamespacePlugin: "pandemonium-keeper"

    readonly property var vars: PluginService.globalVars["pandemoniumKeeper"] ?? ({})
    readonly property string mood: vars.mood ?? "sober"
    readonly property real faceH: Math.round(widgetThickness * 0.88)

    component Face: Image {
        property string mood: "sober"
        source: Qt.resolvedUrl("art/femme-" + mood + ".png")
        width: height * 1300 / 1186
        smooth: true
        mipmap: true
    }

    horizontalBarPill: Component {
        Face {
            height: root.faceH
            mood: root.mood
        }
    }
    verticalBarPill: Component {
        Face {
            height: root.faceH
            mood: root.mood
        }
    }

    popoutWidth: 380
    popoutHeight: 450
    popoutContent: Component {
        PopoutComponent {
            id: pop

            headerText: "万魔殿"
            Component.onCompleted: PluginService.setGlobalVar("pandemoniumKeeper", "poke", Date.now())

            Item {
                width: parent.width
                height: root.popoutHeight - pop.headerHeight - Theme.spacingXL

                Text {
                    id: line
                    width: parent.width
                    text: root.vars.line?.text ?? ""
                    color: Theme.surfaceText
                    font.family: "Source Han Sans CN"
                    font.weight: Font.Black
                    font.pixelSize: 18
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                }
                Item {
                    id: body
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 62
                    width: 300
                    height: width * 1186 / 1300
                    rotation: -3
                    Rectangle { x: 9; y: 9; width: parent.width; height: parent.height; color: "#FC015A"; antialiasing: true }
                    Rectangle { anchors.fill: parent; color: "#120B0E"; antialiasing: true }
                    Image {
                        anchors.fill: parent
                        anchors.margins: 5
                        source: Qt.resolvedUrl("art/femme-" + root.mood + ".png")
                        fillMode: Image.PreserveAspectCrop
                        antialiasing: true
                    }
                }
                MouseArea {
                    anchors.fill: body
                    cursorShape: Qt.PointingHandCursor
                    onClicked: PluginService.setGlobalVar("pandemoniumKeeper", "poke", Date.now())
                }
                Rectangle {
                    id: bar
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 30
                    color: "#FC015A"

                    Text {
                        anchors.centerIn: parent
                        text: "距上次更新 " + (root.vars.staleDays ?? 0) + " 天"
                        color: "#FFFFFF"
                        font.family: "Source Han Sans CN"
                        font.weight: Font.Bold
                        font.pixelSize: 13
                    }
                }
            }
        }
    }
}

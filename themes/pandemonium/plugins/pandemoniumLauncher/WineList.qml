import QtQuick
import qs.Common
import qs.Services
import qs.Widgets
import qs.DCommon.Widgets

// The list on the left, the label of the selected bottle on the right
Order {
    id: panel

    width: 1040
    height: 632

    readonly property real k: 0.1
    readonly property real bodyH: 600
    readonly property int rowH: 48

    function lean(y) {
        return k * (bodyH - y);
    }

    component Zh: Text {
        color: panel.paper
        font.family: "Source Han Sans CN"
        font.weight: Font.Black
        font.pixelSize: 16
        textFormat: Text.PlainText
    }
    component Num: Text {
        color: panel.paper
        font.family: "C059"
        font.weight: Font.Bold
        font.italic: true
        font.pixelSize: 20
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: field.forceActiveFocus()
    }

    // ── Backing ──
    Slab { x: 12; y: 14; width: 600; height: panel.bodyH; k: panel.k; color: panel.red }
    Slab { y: 2; width: 600; height: panel.bodyH; k: panel.k; color: panel.ink }

    // ── Results ──
    ListView {
        id: list
        x: -44
        y: 128
        width: 740
        height: 398
        clip: true
        model: panel.ctl.flatModel.length
        currentIndex: panel.ctl.selectedFlatIndex
        // A new row count makes the view jump to row 0, a heading; point it at the selection again, without sliding there
        onModelChanged: {
            highlightMoveDuration = 0;
            currentIndex = Qt.binding(() => panel.ctl.selectedFlatIndex);
            forceLayout();
            highlightMoveDuration = Qt.binding(() => Theme.reduceMotion ? 0 : 110);
        }
        boundsBehavior: Flickable.StopAtBounds
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: 34
        preferredHighlightEnd: height - 28
        highlightMoveDuration: Theme.reduceMotion ? 0 : 110
        highlightResizeDuration: 0

        highlight: Item {
            id: bar
            readonly property real off: panel.lean(list.y + y - list.contentY) + 44
            visible: !!panel.chosen
            Slab { x: bar.off + 12; y: 6; width: 566; height: panel.rowH - 4; k: 0.2; color: panel.red }
            Slab { x: bar.off + 4; width: 566; height: panel.rowH - 4; k: 0.2; color: panel.paper }
        }

        delegate: Item {
            id: row
            required property int index
            readonly property var entry: panel.ctl.flatModel[index] ?? null
            readonly property bool head: entry?.isHeader ?? false
            readonly property var item: entry?.item ?? null
            readonly property bool lit: index === panel.ctl.selectedFlatIndex
            readonly property int hot: panel.quick.indexOf(index)
            width: list.width
            height: head ? 32 : panel.rowH

            Item {
                x: panel.lean(list.y + row.y - list.contentY) + 70 - panel.late(Math.max(0, Math.min(9, row.index)))
                width: 520
                height: parent.height

                Row {
                    visible: row.head
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Zh { text: row.entry?.section?.title ?? ""; font.pixelSize: 13; color: panel.pink }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 380; height: 1; color: "#3A2A32" }
                }

                AppIconRenderer {
                    id: icon
                    visible: !row.head
                    x: 6
                    y: (panel.rowH - 4 - height) / 2
                    width: row.lit ? 34 : 28
                    height: width
                    iconSize: width
                    iconValue: panel.iconOf(row.item)
                    materialIconSizeAdjustment: 4
                    iconColor: row.lit ? panel.ink : panel.paper
                    fallbackText: (row.item?.name ?? "?").charAt(0).toUpperCase()
                    fallbackBackgroundColor: panel.red
                    fallbackTextColor: "#FFFFFF"
                }
                Zh {
                    id: label
                    visible: !row.head
                    x: 54
                    y: (panel.rowH - 4 - height) / 2
                    width: Math.min(implicitWidth, 350)
                    elide: Text.ElideRight
                    textFormat: Text.StyledText
                    text: row.item ? panel.marked(row.item.name ?? "", row.lit ? "#D1004A" : "#FF5C86") : ""
                    font.pixelSize: row.lit ? 24 : 19
                    color: row.lit ? panel.ink : "#D9C3CC"
                    Behavior on font.pixelSize {
                        enabled: !Theme.reduceMotion
                        NumberAnimation { duration: 90 }
                    }
                }
                Zh {
                    visible: !row.head && row.item?.type !== "app"
                    anchors.left: label.right
                    anchors.leftMargin: 12
                    anchors.right: number.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: label.verticalCenter
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideMiddle
                    text: row.item?.subtitle ?? ""
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: row.lit ? "#6B4552" : panel.dim
                }
                Num {
                    id: number
                    visible: !row.head && row.hot >= 0
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    y: (panel.rowH - 4 - height) / 2
                    text: row.hot + 1
                    color: row.lit ? panel.red : "#6B4552"
                }
            }
            MouseArea {
                anchors.fill: parent
                enabled: !row.head
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: mouse => {
                    if (panel.mouseMoved(mapToGlobal(mouse.x, mouse.y)))
                        panel.ctl.selectIndex(row.index);
                }
                onClicked: {
                    panel.ctl.selectIndex(row.index);
                    panel.go(false);
                }
            }
        }
    }

    // Fade the bottom of the list so the last row does not look cut off
    Slab {
        x: panel.lean(526)
        y: 498
        width: 596
        height: 28
        k: panel.k
        gradient: Gradient {
            GradientStop { position: 0; color: "#00120B0E" }
            GradientStop { position: 0.8; color: "#120B0E" }
        }
    }

    // ── Nothing found ──
    Item {
        visible: panel.dry
        x: panel.lean(300) + 60
        y: 190
        Zh { text: "这儿没有这款酒。"; font.pixelSize: 34 }
        Zh { y: 56; width: 440; elide: Text.ElideRight; text: "「" + panel.ctl.searchQuery + "」没有找到"; font.pixelSize: 15; font.weight: Font.Medium; color: panel.dim }
        Zh { y: 84; text: "按 Ctrl + Tab 换个分类再找找"; font.pixelSize: 15; font.weight: Font.Medium; color: panel.dim }
    }

    // ── Search bar ──
    Item {
        x: panel.lean(70) - 40 - panel.late(0) * 1.4
        y: 34
        width: 680
        height: 74
        Slab { x: 8; y: 9; width: 672; height: 74; k: 0.2; color: panel.paper }
        Slab { width: 672; height: 74; k: 0.2; color: panel.red }
        DIcon { x: 40; anchors.verticalCenter: parent.verticalCenter; name: panel.ctl.searchMode === "files" ? "folder_open" : panel.ctl.searchMode === "plugins" ? "extension" : "search"; size: 34; color: "#FFFFFF" }
        Zh {
            visible: field.text === "" && field.preeditText === ""
            x: 92
            anchors.verticalCenter: parent.verticalCenter
            text: "今晚喝点什么？"
            font.pixelSize: 30
            color: "#FFA6C4"
        }
        TextInput {
            id: field
            x: 92
            width: 480
            anchors.verticalCenter: parent.verticalCenter
            clip: true
            focus: true
            color: "#FFFFFF"
            selectionColor: panel.ink
            selectedTextColor: "#FFFFFF"
            font.family: "Source Han Sans CN"
            font.weight: Font.Black
            font.pixelSize: 32
            cursorDelegate: Rectangle { width: 5; color: panel.ink; visible: field.cursorVisible }

            Component.onCompleted: {
                text = panel.ctl.searchQuery;
                if (panel.fresh)
                    selectAll();
                forceActiveFocus();
            }
            onTextEdited: panel.ctl.setSearchQuery(text)

            Keys.onPressed: event => panel.pressed(event, text)
        }
        Connections {
            target: panel.ctl
            function onSearchQueryRequested(query) {
                field.text = query;
                panel.ctl.setSearchQuery(query);
            }
        }
        Num { anchors.right: parent.right; anchors.rightMargin: 34; anchors.verticalCenter: parent.verticalCenter; text: panel.total; font.pixelSize: 40; color: "#FFFFFF" }
    }

    // ── Categories ──
    Row {
        x: panel.lean(556) + 28 - panel.late(8)
        y: 544
        spacing: 2
        Repeater {
            model: [["all", "全部"], ["apps", "应用"], ["files", "文件"], ["plugins", "插件"]]
            Item {
                id: tab
                required property var modelData
                readonly property bool on: panel.ctl.searchMode === modelData[0]
                width: word.implicitWidth + 34
                height: 30
                Slab { visible: tab.on; width: tab.width - 6; height: tab.height; color: panel.red }
                Zh { id: word; anchors.centerIn: parent; text: tab.modelData[1]; color: tab.on || area.containsMouse ? "#FFFFFF" : panel.dim }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panel.ctl.setMode(tab.modelData[0])
                }
            }
        }
    }
    Zh { x: panel.lean(556) + 572 - implicitWidth; y: 551; text: "F1 – F9 直接开"; font.pixelSize: 12; font.weight: Font.Medium; color: "#6B4552" }

    // ── Label ──
    Label {
        x: 690 + panel.late(3) * 1.6
        y: 126
        rotation: 3 + panel.late(3) * 0.06
        host: panel
    }
}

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
        onClicked: typing.field.forceActiveFocus()
    }

    // ── Backing ──
    Slab { x: 12; y: 14; width: 600; height: panel.bodyH; k: panel.k; color: panel.red }
    Slab { y: 2; width: 600; height: panel.bodyH; k: panel.k; color: panel.ink }

    // ── Results ──
    property real scroll: 0
    // keep: leave the scroll position alone instead of bringing the selected row into view
    function place(fresh, still, keep) {
        const tops = [];
        let end = 0;
        for (const e of rows) {
            tops.push(end);
            end += e.isHeader ? 32 : rowH;
        }
        const at = tops[spot] ?? 0;
        if (!keep)
            scroll = Math.max(at + rowH + 28 - list.height, Math.min(at - 34, scroll));
        // The last row stops above the fade at the bottom
        scroll = Math.max(0, Math.min(end + 28 - list.height, scroll));
        const near = [];
        for (let i = 0; i < rows.length; i++) {
            const y = tops[i] - scroll;
            if (y > -list.height && y < list.height * 2)
                near.push({ key: keys[i], entry: rows[i], flat: i, place: y, lit: i === spot, hot: quick.indexOf(i) });
        }
        flow.lay(near, at - scroll, fresh, still);
    }
    onLaid: (fresh, still) => place(fresh, still, false)
    onStruck: flow.kick()

    Item {
        id: list
        x: -44
        y: 128
        width: 740
        height: 398
        clip: true

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                panel.scroll -= event.pixelDelta.y || event.angleDelta.y * 0.9;
                panel.place(false, false, true);
            }
        }

        Item {
            id: bar
            readonly property real off: panel.lean(list.y + y) + 44
            y: flow.spot
            visible: !!panel.front
            Slab { x: bar.off + 12 + panel.pulse * 5; y: 6; width: 566; height: panel.rowH - 4; k: 0.2; color: panel.red }
            Slab { x: bar.off + 4; width: 566; height: panel.rowH - 4; k: 0.2; color: panel.paper }
        }

        Repeater {
            id: seats
            model: 26
            Item {
                id: row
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
                readonly property bool head: entry?.isHeader ?? false
                // How much of the row the white bar covers; the colours follow the bar, not the selection
                readonly property real over: bar.visible ? Math.max(0, 1 - Math.abs(place - flow.spot) / (panel.rowH * 0.8)) : 0
                readonly property var item: entry?.item ?? null

                visible: seated
                enabled: seated && !away
                y: place
                z: away ? 0 : 1
                width: list.width
                height: head ? 32 : panel.rowH
                opacity: Math.max(0, Math.min(1, show * 1.2))

                Item {
                    x: panel.lean(list.y + row.y) + 70 - panel.late(Math.max(0, Math.min(9, row.place / panel.rowH))) + (1 - row.show) * (row.away ? -46 : 64) + row.hop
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
                        visible: !row.head
                        x: 3
                        y: (panel.rowH - 4 - height) / 2
                        width: 34
                        height: 34
                        scale: 0.82 + 0.18 * row.lift
                        iconSize: 34
                        iconValue: panel.iconOf(row.item)
                        materialIconSizeAdjustment: 4
                        iconColor: panel.mix(panel.paper, panel.ink, row.over)
                        fallbackText: (row.item?.name ?? "?").charAt(0).toUpperCase()
                        fallbackBackgroundColor: panel.red
                        fallbackTextColor: "#FFFFFF"
                    }
                    Zh {
                        id: label
                        visible: !row.head
                        x: 54
                        y: (panel.rowH - 4 - height) / 2
                        width: Math.min(implicitWidth, 380)
                        elide: Text.ElideRight
                        textFormat: Text.StyledText
                        text: row.item ? panel.marked(row.item.name ?? "", row.over > 0.5 ? "#D1004A" : "#FF5C86") : ""
                        font.pixelSize: 24
                        transformOrigin: Item.Left
                        scale: 0.79 + 0.21 * row.lift
                        color: panel.mix("#D9C3CC", panel.ink, row.over)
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
                        color: panel.mix(panel.dim, "#6B4552", row.over)
                    }
                    Num {
                        id: number
                        visible: !row.head && row.hot >= 0
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        y: (panel.rowH - 4 - height) / 2
                        text: row.hot + 1
                        color: panel.mix("#6B4552", panel.red, row.over)
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !row.head
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: mouse => {
                        if (panel.mouseMoved(mapToGlobal(mouse.x, mouse.y)))
                            panel.ctl.selectIndex(row.flat);
                    }
                    onClicked: {
                        panel.ctl.selectIndex(row.flat);
                        panel.go(false);
                    }
                }
            }
        }
        Springs {
            id: flow
            seats: seats
            low: 0
            high: list.height
            pitch: panel.rowH
            punch: 260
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
        property real come: panel.dry ? 1 : 0
        Behavior on come {
            enabled: !Theme.reduceMotion
            NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
        }
        visible: come > 0
        opacity: come
        x: panel.lean(300) + 60 + (1 - come) * 60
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
        Slab { x: 8 + panel.pulse * 5; y: 9 + panel.pulse * 3; width: 672; height: 74; k: 0.2; color: panel.paper }
        Slab { width: 672; height: 74; k: 0.2; color: panel.red }
        DIcon { x: 40; anchors.verticalCenter: parent.verticalCenter; name: panel.ctl.searchMode === "files" ? "folder_open" : panel.ctl.searchMode === "plugins" ? "extension" : "search"; size: 34; color: "#FFFFFF" }
        Zh {
            visible: opacity > 0
            opacity: typing.empty ? 1 : 0
            Behavior on opacity {
                enabled: !Theme.reduceMotion
                NumberAnimation { duration: 120 }
            }
            x: 92 + (1 - opacity) * 30
            anchors.verticalCenter: parent.verticalCenter
            text: "今晚喝点什么？"
            font.pixelSize: 30
            color: "#FFA6C4"
        }
        Typing {
            id: typing
            x: 92
            width: 480
            height: parent.height
            family: "Source Han Sans CN"
            size: 32
            caret: 5
            mark: panel.ink
            onEdited: text => panel.search(text)
            onStruck: panel.struck()
            field.Keys.onPressed: event => panel.pressed(event, typing.field.text)

            Component.onCompleted: {
                field.text = panel.ctl.searchQuery;
                if (panel.fresh)
                    field.selectAll();
                field.forceActiveFocus();
            }
        }
        Connections {
            target: panel.ctl
            function onSearchQueryRequested(query) {
                typing.field.text = query;
                panel.search(query);
            }
        }
        Num { anchors.right: parent.right; anchors.rightMargin: 34; anchors.verticalCenter: parent.verticalCenter; text: Math.round(panel.counted); font.pixelSize: 40; color: "#FFFFFF" }
    }

    // ── Categories ──
    Slab {
        readonly property Item under: tabs.count < 4 ? null : tabs.itemAt(["all", "apps", "files", "plugins"].indexOf(panel.ctl.searchMode))
        visible: !!under
        x: words.x + (under?.x ?? 0)
        y: words.y
        width: (under?.width ?? 0) - 6
        height: 30
        color: panel.red
        Behavior on x {
            enabled: !Theme.reduceMotion && panel.t === 1
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
    }
    Row {
        id: words
        x: panel.lean(556) + 28 - panel.late(8)
        y: 544
        spacing: 2
        Repeater {
            id: tabs
            model: [["all", "全部"], ["apps", "应用"], ["files", "文件"], ["plugins", "插件"]]
            Item {
                id: tab
                required property var modelData
                readonly property bool on: panel.ctl.searchMode === modelData[0]
                width: word.implicitWidth + 34
                height: 30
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

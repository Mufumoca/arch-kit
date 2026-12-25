import QtQuick
import qs.Common
import qs.DCommon.Widgets

// Fullscreen view after the game's table: the results are a hand of cards, the torn panel describes the raised one
Order {
    id: table

    sideways: true

    readonly property color mint: "#00E88A"
    property color tone: ctl.searchMode === "files" || ctl.searchMode === "plugins" ? mint : red
    Behavior on tone {
        enabled: !Theme.reduceMotion
        ColorAnimation { duration: 200 }
    }
    readonly property real u: Math.min(width / 1920, height / 1080)
    readonly property bool idle: total === 0 && ctl.searchQuery === ""

    // Positions of the results in the flat model, headings left out
    readonly property var cards: {
        const out = [];
        for (let i = 0; i < rows.length; i++)
            if (!rows[i].isHeader)
                out.push(i);
        return out;
    }
    readonly property int chosenAt: cards.indexOf(spot)

    // The hand only shifts when the raised card gets near its end
    property real mid: 0
    onLaid: (fresh, still) => {
        const n = cards.length, at = Math.max(0, chosenAt);
        mid = n <= 9 ? (n - 1) / 2 : Math.max(4, Math.min(n - 5, Math.max(at - 3, Math.min(at + 3, mid))));
        const near = [];
        for (let i = Math.max(0, Math.ceil(mid - 20)); i < n && i <= mid + 20; i++)
            near.push({ key: keys[cards[i]], entry: rows[cards[i]], flat: cards[i], place: i - mid, lit: i === chosenAt, hot: i < 9 ? i : -1 });
        hand.lay(near, at - mid, fresh, still);
    }
    onStruck: hand.kick()

    component Zh: Text {
        color: table.paper
        font.family: "Source Han Sans CN"
        font.weight: Font.Bold
        font.pixelSize: 16
        textFormat: Text.PlainText
    }
    component Song: Text {
        color: table.ink
        font.family: "Noto Serif CJK SC"
        font.weight: Font.Black
        font.pixelSize: 24
        textFormat: Text.PlainText
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: table.closeRequested()
    }
    WheelHandler {
        property real turned: 0
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            turned += event.angleDelta.y || event.angleDelta.x;
            for (; turned <= -120; turned += 120)
                table.ctl.selectNext();
            for (; turned >= 120; turned -= 120)
                table.ctl.selectPrevious();
        }
    }

    // ── The bar ──
    Rectangle { anchors.fill: parent; color: "#0B0508" }
    Image {
        anchors.fill: parent
        source: Qt.resolvedUrl("art/wallpaper.jpg")
        sourceSize.width: 2560
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity {
            enabled: !Theme.reduceMotion
            NumberAnimation { duration: 160 }
        }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#D00B0508" }
            GradientStop { position: 0.26; color: "#200B0508" }
            GradientStop { position: 0.74; color: "#200B0508" }
            GradientStop { position: 1; color: "#D00B0508" }
        }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#A00B0508" }
            GradientStop { position: 0.2; color: "#000B0508" }
            GradientStop { position: 0.45; color: "#300B0508" }
            GradientStop { position: 0.78; color: "#F00B0508" }
            GradientStop { position: 1; color: "#FF0B0508" }
        }
    }

    // Everything below is laid out on a desk at least 1920 x 1080 and scaled to the screen
    Item {
        id: desk
        width: table.width / table.u
        height: table.height / table.u
        scale: table.u
        transformOrigin: Item.TopLeft

        // ── Categories ──
        Item {
            x: 56 - table.late(0) * 2
            y: 44
            Zh { x: 26; text: "酒单"; font.pixelSize: 15 }
            Torn { y: 26; width: 540; height: 50; brush: true; color: "#E01B181C"; seed: 5 }
            Torn {
                visible: at >= 0
                readonly property int at: ["all", "apps", "files", "plugins"].indexOf(table.ctl.searchMode)
                x: 16 + at * 124
                y: 30
                width: 136
                height: 42
                brush: true
                color: table.tone
                seed: 9
                Behavior on x {
                    enabled: !Theme.reduceMotion && table.t === 1
                    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                }
            }
            Row {
                x: 22
                y: 26
                Repeater {
                    model: [["all", "全部"], ["apps", "应用"], ["files", "文件"], ["plugins", "插件"]]
                    Item {
                        id: tab
                        required property var modelData
                        readonly property bool on: table.ctl.searchMode === modelData[0]
                        width: 124
                        height: 50
                        Song { anchors.centerIn: parent; text: tab.modelData[1]; color: tab.on ? table.ink : area.containsMouse ? "#FFFFFF" : "#B8A4AE" }
                        MouseArea {
                            id: area
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: table.ctl.setMode(tab.modelData[0])
                        }
                    }
                }
            }
        }

        // ── Which card of how many ──
        Item {
            visible: table.total > 0
            x: desk.width - 436 + table.late(0) * 2
            y: 62
            width: 380
            Torn { width: 380; height: 42; brush: true; color: "#FFFFFF"; seed: 12 }
            Song { anchors.horizontalCenter: parent.horizontalCenter; y: 3; text: "第 " + (table.chosenAt + 1) + " 款" }
            Song { anchors.horizontalCenter: parent.horizontalCenter; y: 50; text: "共 " + Math.round(table.counted) + " 款"; color: "#FFFFFF"; font.pixelSize: 30 }
        }

        // ── Windows of this app that are already open ──
        Item {
            id: opened
            // The rows stay until they have slid out
            property var list: []
            property real come: 0
            readonly property var now: table.running
            function follow() {
                if (now.length)
                    list = now;
                come = now.length ? 1 : 0;
            }
            onNowChanged: follow()
            Component.onCompleted: follow()
            Behavior on come {
                enabled: !Theme.reduceMotion
                NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
            }
            visible: come > 0
            x: -46 - (1 - come) * 480 - table.late(2) * 3
            y: desk.height - 672
            Zh { x: 74; text: opened.list.length > 3 ? "已经开着 " + opened.list.length + " 个，最近的 3 个" : "已经开着"; font.pixelSize: 15 }
            Repeater {
                model: Math.min(3, opened.list.length)
                Item {
                    id: win
                    required property int index
                    readonly property var w: opened.list[index] ?? null
                    property real out: over.containsMouse ? 1 : 0
                    Behavior on out {
                        enabled: !Theme.reduceMotion
                        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                    }
                    width: 470
                    height: 58
                    x: 18 * out - (1 - table.swing) * (50 + index * 26)
                    y: 32 + index * 66
                    rotation: 3
                    Torn { anchors.fill: parent; brush: true; color: table.mix("#F01B181C", table.red, win.out); seed: 50 + win.index }
                    DIcon { x: 66; anchors.verticalCenter: parent.verticalCenter; name: "select_window"; size: 24; color: "#FFFFFF" }
                    Zh { x: 104; y: 7; width: 316; elide: Text.ElideRight; text: win.w?.title ?? ""; font.pixelSize: 17; color: "#FFFFFF" }
                    Zh { x: 104; y: 33; width: 316; elide: Text.ElideRight; text: win.w?.where ?? ""; font.pixelSize: 13; font.weight: Font.Medium; color: table.mix("#B8A4AE", "#FFD3E0", win.out) }
                    MouseArea {
                        id: over
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: table.windowRequested(win.w.id)
                    }
                }
            }
        }

        // ── Panel ──
        Item {
            x: (desk.width - width) / 2
            y: desk.height - 664 + table.late(1) * 0.6
            width: 980
            height: 240
            Torn { anchors.fill: parent; color: "#EE1B181C"; edge: "#6A636B"; seed: 2 }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onClicked: typing.field.forceActiveFocus()
            }
            Zh {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 12
                text: table.sectionOf(table.spot)
                font.pixelSize: 14
            }
            Torn { x: 150; y: 38; width: 680; height: 52; brush: true; color: table.tone; seed: 7; transform: Scale { origin.x: 340; origin.y: 26; xScale: 1 + table.pulse * 0.022; yScale: 1 + table.pulse * 0.09 } }
            Song {
                visible: opacity > 0
                anchors.centerIn: typing
                text: "今晚喝点什么？"
                font.pixelSize: 28
                opacity: typing.empty ? 0.6 : 0
                Behavior on opacity {
                    enabled: !Theme.reduceMotion
                    NumberAnimation { duration: 120 }
                }
            }
            Typing {
                id: typing
                x: 200
                y: 38
                width: 580
                height: 52
                centered: true
                caretWhenEmpty: false
                family: "Noto Serif CJK SC"
                size: 28
                color: table.ink
                mark: table.ink
                onEdited: text => table.search(text)
                onStruck: table.struck()
                field.Keys.onPressed: event => table.pressed(event, typing.field.text)

                Component.onCompleted: {
                    field.text = table.ctl.searchQuery;
                    if (table.fresh)
                        field.selectAll();
                    field.forceActiveFocus();
                }
            }
            Connections {
                target: table.ctl
                function onSearchQueryRequested(query) {
                    typing.field.text = query;
                    table.search(query);
                }
            }
            Zh {
                x: 44 + (1 - table.swing) * 26
                opacity: 0.4 + 0.6 * table.swing
                y: 102
                width: parent.width - 88
                elide: Text.ElideRight
                text: table.dry ? "这儿没有这款酒。" : table.idle ? "想找哪一瓶？" : table.front?.name ?? ""
                font.pixelSize: 28
                font.weight: Font.Black
                color: "#FFFFFF"
            }
            Zh {
                x: 44 + (1 - table.swing) * 44
                opacity: 0.4 + 0.6 * table.swing
                y: 146
                width: parent.width - 88
                elide: table.front?.type === "file" ? Text.ElideMiddle : Text.ElideRight
                text: table.dry ? "「" + table.ctl.searchQuery + "」没有找到，换个分类再找找" : table.idle ? (table.ctl.searchMode === "files" ? "输入文件名，至少两个字" : "输入名字开始找") : table.front?.subtitle ?? ""
                font.pixelSize: 16
                font.weight: Font.Medium
                color: "#CDBFC6"
            }
            Rectangle { x: 40; y: 188; width: parent.width - 80; height: 1; color: "#4A444A" }
            Zh {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 200
                text: "← → 选酒　　↑ ↓ 选操作　　Ctrl + Tab 换酒单　　F1 – F9 直接开　　F11 回小窗"
                font.pixelSize: 13
                font.weight: Font.Medium
                color: "#A08C96"
            }
        }

        // ── Actions ──
        Column {
            x: desk.width - 424 + table.late(2) * 3
            y: desk.height - 672
            spacing: 9
            readonly property int first: Math.max(0, Math.min(table.act - 3, table.acts.length - 5))
            Repeater {
                model: Math.min(5, table.acts.length)
                Item {
                    id: line
                    required property int index
                    readonly property int at: parent.first + index
                    readonly property var a: table.acts[at] ?? null
                    readonly property bool on: at === table.act
                    width: 470
                    height: 46
                    property real out: on ? 1 : 0
                    Behavior on out {
                        enabled: !Theme.reduceMotion
                        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                    }
                    rotation: -3
                    x: -18 * out + (1 - table.swing) * (50 + index * 26)
                    Torn { anchors.fill: parent; brush: true; color: table.mix("#F01B181C", table.red, line.out); seed: 30 + line.index }
                    DIcon { x: 44; anchors.verticalCenter: parent.verticalCenter; name: line.a?.icon || "play_arrow"; size: 22; color: "#FFFFFF" }
                    Zh { x: 78; anchors.verticalCenter: parent.verticalCenter; width: 250; elide: Text.ElideRight; text: line.a?.name ?? ""; font.pixelSize: 19; color: "#FFFFFF" }
                    Zh { visible: line.on; x: 366; anchors.verticalCenter: parent.verticalCenter; text: "回车"; font.pixelSize: 13; color: "#FFD3E0" }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPositionChanged: mouse => {
                            if (table.mouseMoved(mapToGlobal(mouse.x, mouse.y)))
                                table.act = line.at;
                        }
                        onClicked: table.runAct(line.at)
                    }
                }
            }
        }

        // Nothing found: a single card with her sulking
        Card {
            property real come: table.dry ? 1 : 0
            Behavior on come {
                enabled: !Theme.reduceMotion
                NumberAnimation { duration: 300; easing.type: table.dry ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.1 }
            }
            visible: come > 0
            host: table
            face: Qt.resolvedUrl("art/femme-sulk.png")
            item: ({ name: "换一杯吧" })
            glow: 1
            x: (desk.width - width) / 2
            y: desk.height - 356 + (1 - come) * 380
            rotation: (1 - come) * -10
        }

        // ── The hand ──
        Repeater {
            id: seats
            model: 24
            Card {
                id: slot
                property var entry: null
                property int flat: -1
                property bool lit: false
                property bool away: false
                property bool seated: false
                property real place: 0
                property real show: 0
                property real hop: 0
                property real lift: 0

                host: table
                visible: seated
                enabled: seated && !away
                item: entry?.item ?? null
                glow: Math.max(0, Math.min(1, lift))
                x: desk.width / 2 - width / 2 + place * 186
                y: desk.height - 326 + place * place * 3 - lift * 34 - hop + table.late(1 + Math.abs(place)) * 2.6 + (1 - show) * 400
                z: (away ? 0 : 50) - Math.abs(place - hand.spot)
                rotation: place * 2.2 * (1 - lift * 0.7) + (1 - show) * (place < hand.spot ? -9 : 9)
                scale: 1 + lift * 0.08

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: mouse => {
                        if (table.mouseMoved(mapToGlobal(mouse.x, mouse.y)))
                            table.ctl.selectIndex(slot.flat);
                    }
                    onClicked: {
                        table.ctl.selectIndex(slot.flat);
                        table.go(false);
                    }
                }
            }
        }
        Springs {
            id: hand
            seats: seats
            // Wide screens show more of the hand
            high: Math.max(6, Math.min(9, desk.width / 372))
            low: -high
            punch: 420
        }
    }
}

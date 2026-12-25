import QtQuick
import qs.Common
import qs.DCommon.Widgets

// Fullscreen view after the game's table: the results are a hand of cards, the torn panel describes the raised one
Order {
    id: table

    sideways: true

    readonly property color mint: "#00E88A"
    readonly property color tone: ctl.searchMode === "files" || ctl.searchMode === "plugins" ? mint : red
    readonly property real u: Math.min(width / 1920, height / 1080)
    readonly property bool idle: total === 0 && ctl.searchQuery === ""

    // Positions of the results in the flat model, headings left out
    readonly property var cards: {
        const out = [];
        for (let i = 0; i < ctl.flatModel.length; i++)
            if (!ctl.flatModel[i].isHeader)
                out.push(i);
        return out;
    }
    readonly property int chosenAt: cards.indexOf(ctl.selectedFlatIndex)

    // The hand only shifts when the raised card gets near its end; new results are laid out without sliding
    property real raised: -1
    property real mid: 0
    property real goal: 0
    property bool dealing: false
    function place(jump) {
        const n = cards.length, at = Math.max(0, chosenAt);
        goal = n <= 9 ? (n - 1) / 2 : Math.max(4, Math.min(n - 5, Math.max(at - 3, Math.min(at + 3, goal))));
        shift.stop();
        if (jump || Theme.reduceMotion) {
            raised = chosenAt;
            mid = goal;
        } else {
            shift.start();
        }
    }
    onCardsChanged: {
        dealing = true;
        place(true);
        Qt.callLater(() => table.dealing = false);
    }
    onChosenAtChanged: place(dealing)
    ParallelAnimation {
        id: shift
        NumberAnimation { target: table; property: "raised"; to: table.chosenAt; duration: 150; easing.type: Easing.OutCubic }
        NumberAnimation { target: table; property: "mid"; to: table.goal; duration: 150; easing.type: Easing.OutCubic }
    }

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
                        Torn { visible: tab.on; x: -6; y: 4; width: 136; height: 42; brush: true; color: table.tone; seed: 9 }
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
            Song { anchors.horizontalCenter: parent.horizontalCenter; y: 50; text: "共 " + table.total + " 款"; color: "#FFFFFF"; font.pixelSize: 30 }
        }

        // ── How often it was opened ──
        Item {
            id: tally
            readonly property int poured: table.pouredOf(table.chosen)
            visible: poured > 0
            x: -30 - table.late(2) * 3
            y: desk.height - 610
            Torn { width: 340; height: 84; color: "#E81B181C"; edge: "#5A5258"; seed: 21 }
            Zh { x: 62; y: 30; text: "点过"; color: "#CDBFC6" }
            Song { x: 118; y: 12; width: 130; horizontalAlignment: Text.AlignHCenter; text: tally.poured; color: "#FFFFFF"; font.pixelSize: 40; font.family: "C059" }
            Rectangle {
                x: 272
                y: -6
                width: 96
                height: 96
                radius: 48
                color: "#120B0E"
                border { width: 3; color: "#FFFFFF" }
                Rectangle { anchors.fill: parent; anchors.margins: 8; radius: width / 2; color: "#C8102E" }
                DIcon { anchors.centerIn: parent; name: "wine_bar"; size: 50; color: "#120B0E" }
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
                onClicked: field.forceActiveFocus()
            }
            Zh {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 12
                text: table.sectionOf(table.ctl.selectedFlatIndex)
                font.pixelSize: 14
            }
            Torn { x: 150; y: 38; width: 680; height: 52; brush: true; color: table.tone; seed: 7 }
            Song {
                visible: field.text === "" && field.preeditText === ""
                anchors.centerIn: field
                text: "今晚喝点什么？"
                font.pixelSize: 28
                opacity: 0.6
            }
            TextInput {
                id: field
                x: 200
                y: 38
                width: 580
                height: 52
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                clip: true
                focus: true
                color: table.ink
                selectionColor: table.ink
                selectedTextColor: "#FFFFFF"
                font.family: "Noto Serif CJK SC"
                font.weight: Font.Black
                font.pixelSize: 28
                cursorDelegate: Rectangle { width: 4; color: table.ink; visible: field.cursorVisible && (field.text !== "" || field.preeditText !== "") }

                Component.onCompleted: {
                    text = table.ctl.searchQuery;
                    if (table.fresh)
                        selectAll();
                    forceActiveFocus();
                }
                onTextEdited: table.ctl.setSearchQuery(text)
                Keys.onPressed: event => table.pressed(event, text)
            }
            Connections {
                target: table.ctl
                function onSearchQueryRequested(query) {
                    field.text = query;
                    table.ctl.setSearchQuery(query);
                }
            }
            Zh {
                x: 44
                y: 102
                width: parent.width - 88
                elide: Text.ElideRight
                text: table.dry ? "这儿没有这款酒。" : table.idle ? "想找哪一瓶？" : table.chosen?.name ?? ""
                font.pixelSize: 28
                font.weight: Font.Black
                color: "#FFFFFF"
            }
            Zh {
                x: 44
                y: 146
                width: parent.width - 88
                elide: table.chosen?.type === "file" ? Text.ElideMiddle : Text.ElideRight
                text: table.dry ? "「" + table.ctl.searchQuery + "」没有找到，换个分类再找找" : table.idle ? (table.ctl.searchMode === "files" ? "输入文件名，至少两个字" : "输入名字开始找") : table.chosen?.subtitle ?? ""
                font.pixelSize: 16
                font.weight: Font.Medium
                color: "#CDBFC6"
            }
            Rectangle { x: 40; y: 188; width: parent.width - 80; height: 1; color: "#4A444A" }
            Zh {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 200
                text: "← → 选酒　　Tab 换操作　　Ctrl + Tab 换酒单　　F1 – F9 直接开　　F11 回小窗"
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
                    rotation: -3
                    x: on ? -18 : 0
                    Torn { anchors.fill: parent; brush: true; color: line.on ? table.red : "#F01B181C"; seed: 30 + line.index }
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
            visible: table.dry
            host: table
            face: Qt.resolvedUrl("art/femme-sulk.png")
            item: ({ name: "换一杯吧" })
            lit: true
            x: (desk.width - width) / 2
            y: desk.height - 356
        }

        // ── The hand ──
        Repeater {
            model: 13
            Card {
                id: slot
                required property int index
                // Thirteen cards are reused: a card keeps its result until it leaves the hand on one side
                readonly property int base: Math.round(table.mid) - 6
                readonly property int at: base + ((index - base) % 13 + 13) % 13
                readonly property int flat: table.cards[at] ?? -1
                readonly property real off: at - table.mid
                readonly property real up: Math.max(0, 1 - Math.abs(at - table.raised))

                host: table
                visible: !!item
                item: table.ctl.flatModel[flat]?.item ?? null
                lit: at === table.chosenAt
                hot: table.quick.indexOf(flat)
                x: desk.width / 2 - width / 2 + off * 186
                y: desk.height - 326 + off * off * 3 - up * 34 + table.late(1 + Math.abs(off)) * 2.6
                z: 50 - Math.abs(at - table.raised)
                rotation: off * 2.2 * (1 - up * 0.7)
                scale: 1 + up * 0.08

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
    }
}

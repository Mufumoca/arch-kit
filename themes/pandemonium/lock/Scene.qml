import QtQuick
import QtQuick.Shapes
import Quickshell

// The lock screen on one output. stage uses wallpaper coordinates (2560x1440) and is scaled to fill the screen
FocusScope {
    id: root

    property string phase: "idle" // idle | busy | open
    property int length: 0
    property int failTick: 0
    property string message: ""
    property bool capsLock: false

    signal typed(string text)
    signal backspace
    signal clearAll
    signal submit
    signal covered

    readonly property color ink: "#120B0E"
    readonly property color red: "#FC015A"
    readonly property color paper: "#F6E8ED"
    readonly property color pink: "#F098AE"
    readonly property string cjk: "Source Han Sans CN"

    property bool scolding: false
    property real shake: 0
    property real spill: 0
    property real enter: 0
    readonly property int hour: clock.date.getHours()
    readonly property string mood: phase === "open" ? "drunk" : scolding ? "sulk" : length >= 4 ? "tipsy" : length === 0 && hour >= 1 && hour < 6 ? "sleep" : "sober"
    readonly property string line: {
        if (phase === "open")
            return "进来吧，给你留了位子。";
        if (phase === "busy")
            return "让我尝尝……";
        if (scolding)
            return message || "不对。这杯不是你的。";
        if (length >= 4)
            return "继续倒，别停～";
        if (length > 0)
            return "嗯？熟客？";
        return mood === "sleep" ? "zzz……打烊了……" : "进门先报暗号。";
    }

    function intro() {
        enterAnim.restart();
    }

    onFailTickChanged: {
        scolding = true;
        failAnim.restart();
    }
    onLengthChanged: {
        if (length > 0) {
            if (failAnim.running) {
                failAnim.stop();
                glasses.clear();
                spill = 0;
                shake = 0;
            }
            scolding = false;
        }
        // On a wrong password failAnim knocks the glasses over before they are cleared
        if (length === 0 && failAnim.running)
            return;
        while (glasses.count < length)
            glasses.append({ seed: Math.random() });
        while (glasses.count > length)
            glasses.remove(glasses.count - 1);
    }
    onPhaseChanged: if (phase === "open") openAnim.restart()

    Keys.onPressed: event => {
        event.accepted = true;
        if (phase !== "idle")
            return;
        const ctrl = event.modifiers & Qt.ControlModifier;
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
            root.submit();
        else if (event.key === Qt.Key_Escape || (ctrl && (event.key === Qt.Key_U || event.key === Qt.Key_Backspace)))
            root.clearAll();
        else if (event.key === Qt.Key_Backspace)
            root.backspace();
        else if (!ctrl && event.text.length > 0 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127)
            root.typed(event.text);
        else
            event.accepted = false;
    }

    NumberAnimation { id: enterAnim; target: root; property: "enter"; from: 0; to: 1; duration: 700; easing.type: Easing.OutExpo }

    SequentialAnimation {
        id: failAnim
        ParallelAnimation {
            NumberAnimation { target: root; property: "spill"; from: 0; to: 1; duration: 620 }
            SequentialAnimation {
                NumberAnimation { target: root; property: "shake"; to: 34; duration: 50 }
                NumberAnimation { target: root; property: "shake"; to: -26; duration: 70 }
                NumberAnimation { target: root; property: "shake"; to: 14; duration: 70 }
                NumberAnimation { target: root; property: "shake"; to: 0; duration: 90 }
            }
        }
        ScriptAction { script: { glasses.clear(); root.spill = 0; } }
        PauseAnimation { duration: 2200 }
        ScriptAction { script: root.scolding = false }
    }

    SequentialAnimation {
        id: openAnim
        PauseAnimation { duration: 420 }
        NumberAnimation { target: slash; property: "cover"; from: 0; to: 1; duration: 420 }
        ScriptAction { script: root.covered() }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }
    ListModel {
        id: glasses
    }

    component Slab: Item {
        id: slab
        property color fill: "#120B0E"
        property real lean: 40
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillColor: slab.fill
                startX: slab.lean
                startY: 0
                PathLine { x: slab.width; y: 0 }
                PathLine { x: slab.width - slab.lean; y: slab.height }
                PathLine { x: 0; y: slab.height }
            }
        }
    }

    component Glass: Item {
        id: glass
        property real level: 0
        property color liquid: "#FC015A"
        width: 62
        height: 88
        readonly property real fillY: 76 - level * 62
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillColor: glass.level > 0.02 ? glass.liquid : "transparent"
                startX: 4 + glass.fillY * 0.1
                startY: glass.fillY
                PathLine { x: 58 - glass.fillY * 0.1; y: glass.fillY }
                PathLine { x: 50; y: 77 }
                PathLine { x: 12; y: 77 }
            }
            ShapePath {
                strokeWidth: 4.5
                strokeColor: "#F6E8ED"
                fillColor: "#22FFFFFF"
                joinStyle: ShapePath.MiterJoin
                startX: 3
                startY: 3
                PathLine { x: 11; y: 85 }
                PathLine { x: 51; y: 85 }
                PathLine { x: 59; y: 3 }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: root.ink
    }

    Item {
        id: stage
        width: 2560
        height: 1440
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.shake * scale
        scale: Math.max(root.width / 2560, root.height / 1440)

        Image {
            anchors.fill: parent
            source: Qt.resolvedUrl("art/wallpaper.jpg")
            asynchronous: false
        }

        // ── Clock ──
        Item {
            x: 150 - (1 - root.enter) * 900
            y: 80
            scale: 0.72
            transformOrigin: Item.TopLeft
            rotation: -5
            Slab { x: 16; y: 16; width: 800; height: 290; fill: root.red }
            Slab { width: 800; height: 290; fill: root.paper }
            Slab { x: 9; y: 8; width: 782; height: 274; fill: root.ink }
            Text {
                x: 86
                y: -8
                text: Qt.formatTime(clock.date, "HH:mm")
                color: root.red
                font: time.font
            }
            Text {
                id: time
                x: 78
                y: -16
                text: Qt.formatTime(clock.date, "HH:mm")
                color: root.paper
                font.family: "C059"
                font.weight: Font.Bold
                font.italic: true
                font.pixelSize: 250
            }
            Slab {
                x: 430
                y: 256
                width: date.implicitWidth + 90
                height: 74
                lean: 20
                fill: root.pink
                Text {
                    id: date
                    anchors.centerIn: parent
                    text: Qt.locale("zh_CN").toString(clock.date, "M月d日 dddd")
                    color: root.ink
                    font.family: root.cjk
                    font.weight: Font.Black
                    font.pixelSize: 38
                }
            }
        }

        // ── Mood card ──
        Item {
            x: 1990 + (1 - root.enter) * 700
            y: 770
            width: 400
            height: width * 1186 / 1300
            rotation: 4
            Rectangle { x: 13; y: 13; width: parent.width; height: parent.height; color: root.red; antialiasing: true }
            Rectangle { anchors.fill: parent; color: root.ink; antialiasing: true }
            Image {
                anchors.fill: parent
                anchors.margins: 8
                source: Qt.resolvedUrl("art/femme-" + root.mood + ".png")
                fillMode: Image.PreserveAspectCrop
                mipmap: true
                antialiasing: true
            }
        }

        // ── Lines ──
        Item {
            id: bubble
            x: 1960 - width
            y: 1040
            width: words.implicitWidth + 110
            height: 104
            rotation: -4
            opacity: root.enter
            Slab { x: 11; y: 11; width: parent.width; height: parent.height; lean: 26; fill: root.red }
            Slab { width: parent.width; height: parent.height; lean: 26; fill: "#FFFFFF" }
            Slab { x: 7; y: 6; width: parent.width - 14; height: parent.height - 12; lean: 24; fill: root.ink }
            Text {
                id: words
                anchors.centerIn: parent
                text: root.line
                color: "#FFFFFF"
                font.family: root.cjk
                font.weight: Font.Black
                font.pixelSize: 42
            }
        }

        // ── Password glasses ──
        Item {
            x: 830
            y: 1196
            width: 1180
            height: 164
            opacity: root.enter
            Slab { x: 14; y: 14; width: parent.width; height: parent.height; fill: root.scolding ? root.paper : root.red }
            Slab { width: parent.width; height: parent.height; fill: root.paper }
            Slab { x: 9; y: 7; width: parent.width - 18; height: parent.height - 14; fill: root.scolding ? root.red : root.ink }

            Text {
                anchors.centerIn: parent
                visible: glasses.count === 0
                text: root.scolding ? "WRONG" : "PASSWORD"
                color: root.scolding ? root.ink : "#8F7480"
                font.family: "C059"
                font.weight: Font.Bold
                font.italic: true
                font.pixelSize: 64
                font.letterSpacing: 8
            }

            Item {
                id: tray
                readonly property real pitch: Math.min(78, 1000 / Math.max(1, glasses.count))
                x: (parent.width - (glasses.count - 1) * pitch - 62) / 2
                y: 40
                Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                Repeater {
                    model: glasses
                    Glass {
                        id: cup
                        required property int index
                        required property real seed
                        property real drop: 1
                        x: index * tray.pitch
                        y: -60 * drop + root.spill * root.spill * 260
                        opacity: (1 - drop) * (1 - root.spill)
                        rotation: (seed - 0.5) * 8 + root.spill * (seed > 0.5 ? 110 : -110)
                        Component.onCompleted: pour.start()
                        ParallelAnimation {
                            id: pour
                            NumberAnimation { target: cup; property: "drop"; to: 0; duration: 150; easing.type: Easing.OutQuad }
                            NumberAnimation { target: cup; property: "level"; to: 0.72 + cup.seed * 0.2; duration: 380; easing.type: Easing.OutBack }
                        }
                    }
                }
            }

            Slab {
                visible: root.capsLock
                x: parent.width - width + 20
                y: -34
                width: 250
                height: 54
                lean: 16
                fill: "#FFC247"
                Text {
                    anchors.centerIn: parent
                    text: "CAPS LOCK"
                    color: root.ink
                    font.family: "Nimbus Sans Narrow"
                    font.weight: Font.Bold
                    font.pixelSize: 34
                }
            }
        }
    }

    Slash {
        id: slash
        anchors.fill: parent
        visible: cover > 0
    }
}

import QtQuick
import qs.Common
import qs.Widgets
import qs.DCommon.Widgets

// Bottle label: large icon, description and actions of the selected result
Item {
    id: tag

    required property var host
    readonly property var it: host.chosen
    readonly property bool dry: host.dry
    readonly property string picture: {
        const p = it?.type === "file" && !it.data?.is_dir ? String(it.data?.path ?? "") : "";
        return /\.(png|jpe?g|webp|gif|bmp|avif)$/i.test(p) ? "file://" + p.split("/").map(encodeURIComponent).join("/") : "";
    }
    readonly property int poured: it?.type === "app" ? (AppUsageHistoryData.appUsageRanking[it.id]?.usageCount ?? 0) : 0
    readonly property int first: Math.max(0, Math.min(host.act - 3, host.acts.length - 5))

    width: 330
    height: 470
    visible: !!it || dry

    component Zh: Text {
        color: "#120B0E"
        font.family: "Source Han Sans CN"
        font.weight: Font.Black
        textFormat: Text.PlainText
    }

    Rectangle { x: 11; y: 11; width: parent.width; height: parent.height; color: "#FC015A"; antialiasing: true }
    Rectangle { anchors.fill: parent; color: "#F6E8ED"; antialiasing: true }

    // Upper half: red with halftone dots
    Item {
        id: art
        x: 10
        y: 10
        width: parent.width - 20
        height: 192
        clip: true
        Rectangle { anchors.fill: parent; color: tag.dry ? "#4F1643" : "#120B0E" }
        Canvas {
            anchors.fill: parent
            onPaint: {
                const c = getContext("2d");
                c.reset();
                c.fillStyle = "#FC015A";
                c.beginPath();
                c.moveTo(0, height * 0.62);
                c.lineTo(width, height * 0.2);
                c.lineTo(width, height);
                c.lineTo(0, height);
                c.fill();
                for (let y = 0; y < height + 10; y += 10) {
                    for (let x = (y / 10 % 2) * 5; x < width; x += 10) {
                        const edge = height * (0.62 - 0.42 * x / width) - y;
                        const s = edge > 0 ? 4.6 * (1 - edge / 70) : 0;
                        if (s > 0.6) {
                            c.beginPath();
                            c.arc(x, y, s, 0, Math.PI * 2);
                            c.fill();
                        }
                    }
                }
            }
        }
        Image {
            visible: tag.dry || tag.picture !== ""
            anchors.fill: parent
            anchors.margins: tag.dry ? 0 : 14
            source: tag.dry ? Qt.resolvedUrl("art/femme-sulk.png") : tag.picture
            sourceSize.width: 640
            fillMode: tag.dry ? Image.PreserveAspectCrop : Image.PreserveAspectFit
            asynchronous: !tag.dry
            mipmap: true
        }
        AppIconRenderer {
            id: big
            visible: !tag.dry && tag.picture === ""
            anchors.centerIn: parent
            width: 128
            height: 128
            iconSize: 128
            iconValue: tag.host.iconOf(tag.it)
            iconColor: "#FFFFFF"
            fallbackText: (tag.it?.name ?? "?").charAt(0).toUpperCase()
            fallbackBackgroundColor: "#F6E8ED"
            fallbackTextColor: "#FC015A"
            rotation: -3
        }
    }
    // The icon pops when the selection changes
    Connections {
        target: tag
        function onItChanged() {
            if (!Theme.reduceMotion && tag.it)
                pop.restart();
        }
    }
    NumberAnimation { id: pop; target: big; property: "scale"; from: 0.78; to: 1; duration: 240; easing.type: Easing.OutBack; easing.overshoot: 2.4 }

    Zh {
        id: title
        x: 20
        y: 210
        width: parent.width - 40
        text: tag.dry ? "换一杯吧" : tag.it?.name ?? ""
        font.pixelSize: implicitTitle.implicitWidth > width ? 21 : 27
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        lineHeight: 0.92
        Zh { id: implicitTitle; visible: false; text: title.text; font.pixelSize: 27 }
    }
    Zh {
        id: about
        x: 20
        anchors.top: title.bottom
        anchors.topMargin: 2
        width: parent.width - 40
        text: tag.dry ? "也许是名字记错了。" : tag.it?.subtitle ?? ""
        font.pixelSize: 13
        font.weight: Font.Medium
        color: "#6B4552"
        wrapMode: Text.Wrap
        maximumLineCount: tag.host.acts.length > 3 ? 1 : 2
        elide: Text.ElideRight
    }

    Column {
        visible: !tag.dry
        x: 14
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 34
        spacing: 1
        Repeater {
            model: Math.min(5, tag.host.acts.length)
            Item {
                id: line
                required property int index
                readonly property int at: tag.first + index
                readonly property var a: tag.host.acts[at] ?? null
                readonly property bool on: at === tag.host.act
                width: tag.width - 28
                height: 25
                Slab { visible: line.on; width: line.width - 5; height: line.height; color: "#120B0E" }
                DIcon { x: 14; anchors.verticalCenter: parent.verticalCenter; name: line.a?.icon || "play_arrow"; size: 17; color: line.on ? "#FC015A" : "#6B4552" }
                Zh { x: 40; anchors.verticalCenter: parent.verticalCenter; width: line.width - 100; elide: Text.ElideRight; text: line.a?.name ?? ""; font.pixelSize: 14; color: line.on ? "#FFFFFF" : "#3A2A32" }
                Zh { visible: line.on; anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; text: "回车"; font.pixelSize: 11; color: "#F098AE" }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: tag.host.act = line.at
                    onClicked: tag.host.runAct(line.at)
                }
            }
        }
    }
    Zh {
        x: 20
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 11
        text: tag.poured > 0 ? "点过 " + tag.poured + " 次" : ""
        font.pixelSize: 12
        color: "#D1004A"
    }
    Zh {
        visible: tag.host.acts.length > 1
        anchors.right: parent.right
        anchors.rightMargin: 20
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 11
        text: "Tab 换操作"
        font.pixelSize: 12
        font.weight: Font.Medium
        color: "#8F7480"
    }
}

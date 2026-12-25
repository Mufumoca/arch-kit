import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.DCommon.Widgets

// Skin over the collapsed DMS island. Expanded state, persistent activities and vertical bars keep the original look
Item {
    id: skin

    required property var host
    readonly property var ctl: host.islandController
    readonly property var face: host.surface
    readonly property var level: face.systemModel
    readonly property var note: face.notificationModel
    readonly property real thick: ctl.compactThickness
    // Let the expanded panel finish shrinking before covering it again
    readonly property bool settled: !ctl.expanded && face.currentVisualHeight <= thick + 10
    readonly property string kind: {
        if (!settled || host.embedded || ctl.isVertical || ctl.dotMode || ctl.freeMode || ctl.notch)
            return "";
        if (ctl.notificationActive)
            return "note";
        if (ctl.liveActive || ctl.activeActivity === "breakreminder")
            return "";
        if (ctl.systemActivityActive)
            return level.levelActivity ? "level" : "state";
        return ctl.activeActivity === "home" || ctl.activeActivity === "media" ? "home" : "";
    }
    readonly property var player: MprisController.activePlayer
    readonly property bool playing: player?.isPlaying ?? false
    readonly property int unread: NotificationService.unreadCount

    readonly property color ink: "#120B0E"
    readonly property color paper: "#F6E8ED"
    readonly property color red: "#FC015A"
    readonly property bool loud: kind === "note"
    readonly property color back: !loud ? ink : note.critical ? red : paper
    readonly property color fore: loud && !note.critical ? ink : paper

    // Set this before removal so the original island shows again
    property bool retired: false

    signal openRequested

    visible: kind !== "" && !retired
    width: faces.item ? faces.item.implicitWidth + 52 : 120
    height: thick - 4
    x: Math.round(face.currentVisualX + face.currentVisualWidth / 2 - width / 2)
    y: face.currentVisualY

    Behavior on width {
        enabled: !Theme.reduceMotion && skin.visible
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }
    Binding {
        target: skin.face
        property: "opacity"
        value: 0
        when: skin.visible
        restoreMode: Binding.RestoreBindingOrValue
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    component Zh: Text {
        color: skin.fore
        font.family: "Source Han Sans CN"
        font.weight: Font.Bold
        font.pixelSize: 14
        verticalAlignment: Text.AlignVCenter
    }
    component Num: Text {
        color: skin.fore
        font.family: "C059"
        font.weight: Font.Bold
        font.italic: true
        font.pixelSize: 24
    }
    component Cut: Rectangle {
        width: 2
        height: 18
        rotation: 11
        antialiasing: true
        color: "#F098AE"
    }

    Slab { x: 4; y: 4; width: skin.width - 4; height: skin.height; color: skin.loud && !skin.note.critical ? skin.ink : skin.loud ? skin.paper : skin.red }
    Slab { width: skin.width - 4; height: skin.height; color: skin.back }

    Loader {
        id: faces
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: 2
        sourceComponent: skin.kind === "home" ? homeFace : skin.kind === "note" ? noteFace : skin.kind === "level" ? levelFace : skin.kind === "state" ? stateFace : null
    }

    Component {
        id: homeFace
        Row {
            spacing: 14
            Num { anchors.verticalCenter: parent.verticalCenter; text: Qt.formatTime(clock.date, "HH:mm") }
            Cut { anchors.verticalCenter: parent.verticalCenter }
            Zh { anchors.verticalCenter: parent.verticalCenter; color: "#CDB3BD"; text: Qt.locale("zh_CN").toString(clock.date, "ddd d") }
            Cut { anchors.verticalCenter: parent.verticalCenter; visible: skin.playing }
            Row {
                visible: skin.playing
                spacing: 6
                anchors.verticalCenter: parent.verticalCenter
                DIcon { name: "music_note"; size: 17; color: "#F098AE"; anchors.verticalCenter: parent.verticalCenter }
                Zh { width: Math.min(implicitWidth, 170); elide: Text.ElideRight; text: MprisController.stableTitle; anchors.verticalCenter: parent.verticalCenter }
            }
            Item {
                visible: skin.unread > 0
                anchors.verticalCenter: parent.verticalCenter
                width: count.implicitWidth + 16
                height: 20
                Slab { width: parent.width - 4; height: parent.height; color: skin.red }
                Zh { id: count; anchors.centerIn: parent; text: skin.unread > 99 ? "99+" : skin.unread; font.pixelSize: 12; font.weight: Font.Black }
            }
        }
    }
    Component {
        id: noteFace
        Row {
            spacing: 10
            Zh { visible: text !== ""; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 120); elide: Text.ElideRight; font.pixelSize: 12; font.weight: Font.Medium; opacity: 0.75; text: skin.note.appName }
            Cut { visible: skin.note.appName !== ""; anchors.verticalCenter: parent.verticalCenter; color: skin.note.critical ? skin.paper : skin.red }
            Zh { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 360); elide: Text.ElideRight; font.weight: Font.Black; font.pixelSize: 15; textFormat: Text.PlainText; text: skin.note.summary }
        }
    }
    Component {
        id: levelFace
        Row {
            spacing: 14
            DIcon { anchors.verticalCenter: parent.verticalCenter; name: skin.level.iconName; size: 21; color: skin.level.muted ? "#8F7480" : skin.paper }
            Item {
                id: track
                readonly property real r: skin.level.ratio
                anchors.verticalCenter: parent.verticalCenter
                width: 160
                height: 22
                Slab { y: 7; width: parent.width; height: 8; color: "#3A2A32" }
                Slab { y: 7; width: parent.width * track.r; height: 8; color: skin.level.muted ? "#8F7480" : "#F098AE" }
                Slab { x: parent.width * track.r - 2; width: 5; height: 22; color: skin.paper }
            }
            Num { anchors.verticalCenter: parent.verticalCenter; width: 44; horizontalAlignment: Text.AlignRight; text: Math.round(skin.level.value); color: skin.level.muted ? "#8F7480" : skin.paper }
        }
    }
    Component {
        id: stateFace
        Row {
            spacing: 10
            DIcon { anchors.verticalCenter: parent.verticalCenter; name: skin.level.iconName; size: 21; color: "#F098AE" }
            Zh { anchors.verticalCenter: parent.verticalCenter; text: skin.level.title }
            Zh { visible: text !== ""; anchors.verticalCenter: parent.verticalCenter; color: "#CDB3BD"; font.weight: Font.Medium; text: skin.level.displayValue }
        }
    }

    // hoverEnabled would block DMS's expand-on-hover; wheel events are left to the original island
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (skin.kind === "note")
                return mouse.button === Qt.LeftButton ? skin.note.activate() : skin.note.dismiss();
            if (mouse.button === Qt.RightButton)
                skin.ctl.requestActivity("home", true, true);
            else
                skin.openRequested();
        }
    }
}

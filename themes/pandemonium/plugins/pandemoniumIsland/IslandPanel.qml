import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.DCommon.Widgets

// Panel opened from the island: clock, weather and this week on the left, music on the right
Item {
    id: panel

    property real t: 1
    signal originalRequested(string activity)

    width: 760
    height: 248

    readonly property color ink: "#120B0E"
    readonly property color paper: "#F6E8ED"
    readonly property color red: "#FC015A"
    readonly property real k: 0.14
    readonly property real bodyH: 236

    readonly property var player: MprisController.activePlayer
    readonly property bool hasTrack: !!player && MprisController.stableTitle !== ""
    readonly property real length: MprisController.activePlayerStableLength
    readonly property real progress: hasTrack && length > 0 ? Math.max(0, Math.min(1, player.position / length)) : 0

    function lean(y) {
        return k * (bodyH - y);
    }
    function late(i) {
        const p = Math.max(0, Math.min(1, (t - 0.18 - i * 0.07) / 0.5));
        return Math.pow(1 - p, 3) * 120;
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }
    Ref {
        service: WeatherService
    }
    Timer {
        interval: 1000
        repeat: true
        running: panel.player?.isPlaying ?? false
        triggeredOnStart: true
        onTriggered: MprisController.refreshPosition(panel.player)
    }

    component Zh: Text {
        color: panel.paper
        font.family: "Source Han Sans CN"
        font.weight: Font.Black
        font.pixelSize: 17
        textFormat: Text.PlainText
    }
    component Num: Text {
        color: panel.paper
        font.family: "C059"
        font.weight: Font.Bold
        font.italic: true
    }
    component Key: DIcon {
        id: key
        property bool usable: true
        property color tint: panel.paper
        signal clicked
        size: 32
        opacity: usable ? 1 : 0.3
        color: keyArea.containsMouse ? panel.red : tint
        MouseArea {
            id: keyArea
            anchors.fill: parent
            anchors.margins: -6
            enabled: key.usable
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: key.clicked()
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }
    Slab { x: 12; y: 12; width: 720; height: panel.bodyH; k: panel.k; color: panel.red }
    Slab { width: 720; height: panel.bodyH; k: panel.k; color: panel.ink }

    // ── Time ──
    Num {
        x: panel.lean(0) + 22 - panel.late(0)
        y: -16
        text: Qt.formatTime(clock.date, "HH:mm")
        font.pixelSize: 104
    }
    Zh {
        id: date
        x: panel.lean(140) + 40 - panel.late(1)
        y: 120
        text: Qt.locale("zh_CN").toString(clock.date, "M月d日 dddd")
    }
    Row {
        x: date.x + date.implicitWidth + 24
        y: 117
        spacing: 6
        visible: SettingsData.weatherEnabled && WeatherService.weather.available
        DIcon { name: WeatherService.getWeatherIcon(WeatherService.weather.wCode); size: 24; color: "#F098AE"; anchors.verticalCenter: parent.verticalCenter }
        Zh {
            anchors.verticalCenter: parent.verticalCenter
            font.weight: Font.Medium
            color: "#CDB3BD"
            text: WeatherService.currentTempText() + " " + WeatherService.getWeatherCondition(WeatherService.weather.wCode)
        }
        TapHandler {
            onTapped: panel.originalRequested("weather")
        }
    }
    Repeater {
        model: 7
        Item {
            id: day
            required property int index
            readonly property int offset: index - (clock.date.getDay() + 6) % 7
            readonly property date when: new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate() + offset)
            readonly property bool today: offset === 0
            x: panel.lean(190) + 30 + index * 47 - panel.late(2)
            y: 164
            width: 42
            height: 50
            Slab { visible: day.today; x: -2; width: 40; height: 50; color: panel.red }
            Zh { anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: 4; y: 2; text: "一二三四五六日"[day.index]; font.pixelSize: 11; font.weight: Font.Medium; color: day.today ? "#FFFFFF" : "#8F7480" }
            Num { anchors.horizontalCenter: parent.horizontalCenter; y: 17; text: day.when.getDate(); font.pixelSize: 23; color: day.today ? "#FFFFFF" : "#CDB3BD" }
        }
    }
    MouseArea {
        x: panel.lean(190) + 26
        y: 160
        width: 332
        height: 58
        cursorShape: Qt.PointingHandCursor
        onClicked: panel.originalRequested("home")
    }

    Rectangle { x: 424; y: 22; width: 2; height: 192; rotation: 8; color: "#3A2A32"; antialiasing: true }

    // ── Music ──
    Item {
        x: 462 + panel.late(1)
        y: panel.hasTrack ? 30 : 66
        width: 100
        height: 100
        rotation: -6
        opacity: panel.hasTrack ? 1 : 0.55
        Rectangle { x: 6; y: 6; width: 100; height: 100; color: panel.red; antialiasing: true }
        Rectangle { width: 100; height: 100; color: panel.paper; antialiasing: true }
        Rectangle { x: 4; y: 4; width: 92; height: 92; color: "#4F1643"; antialiasing: true }
        DIcon { anchors.centerIn: parent; visible: cover.status !== Image.Ready; name: "music_note"; size: 46; color: "#F098AE" }
        Image {
            id: cover
            x: 4
            y: 4
            width: 92
            height: 92
            visible: status === Image.Ready
            source: panel.hasTrack ? TrackArtService.resolvedArtUrl : ""
            sourceSize: Qt.size(256, 256)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            antialiasing: true
        }
    }
    Column {
        id: track
        x: 588 + panel.late(2)
        y: panel.hasTrack ? 34 : 66 + (100 - height) / 2
        width: 142
        spacing: 4
        Zh { visible: panel.hasTrack; text: panel.player?.isPlaying ? "正在播放" : "已暂停"; font.pixelSize: 12; font.weight: Font.Medium; color: "#8F7480" }
        Zh { width: parent.width; text: panel.hasTrack ? MprisController.stableTitle : "今晚没有音乐"; font.pixelSize: panel.hasTrack ? 21 : 18; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; lineHeight: 0.95 }
        Zh { visible: text !== ""; width: parent.width; text: panel.hasTrack ? MprisController.stableArtist : ""; font.pixelSize: 13; font.weight: Font.Medium; color: "#CDB3BD"; elide: Text.ElideRight }
    }
    Item {
        id: seek
        x: 450
        y: 146
        width: 256
        height: 30
        visible: panel.hasTrack
        Slab { y: 12; width: parent.width; height: 6; color: "#3A2A32" }
        Slab { y: 12; width: parent.width * panel.progress; height: 6; color: "#F098AE" }
        Slab { x: parent.width * panel.progress - 2; y: 5; width: 5; height: 20; color: panel.paper }
        MouseArea {
            anchors.fill: parent
            enabled: (panel.player?.canSeek ?? false) && panel.length > 0
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: mouse => panel.player.position = Math.max(0.1, Math.min(0.99, mouse.x / width) * panel.length)
        }
    }
    Row {
        x: 510
        y: 182
        spacing: 28
        visible: panel.hasTrack
        Key { name: "skip_previous"; usable: panel.player?.canGoPrevious ?? false; onClicked: MprisController.previousOrRewind() }
        Key { name: panel.player?.isPlaying ? "pause" : "play_arrow"; tint: panel.red; usable: panel.player?.canTogglePlaying ?? false; onClicked: panel.player.togglePlaying() }
        Key { name: "skip_next"; usable: panel.player?.canGoNext ?? false; onClicked: panel.player.next() }
    }
}

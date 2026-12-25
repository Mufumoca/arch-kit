import QtQuick

// Unlock transition: interleaved red and black slashes. cover 0→1 fills the screen, wipe 0→1 slides away to the desktop
Item {
    id: root

    property real cover: 0
    property real wipe: 0
    readonly property int n: 7

    clip: true

    Item {
        id: field
        anchors.centerIn: parent
        width: root.width * 1.25
        height: root.height + root.width * 0.3
        rotation: -8

        Repeater {
            model: root.n

            Rectangle {
                id: band
                required property int index
                readonly property int dir: index % 2 ? 1 : -1
                readonly property real lag: (index * 3 % root.n) / root.n * 0.35
                function ease(p) {
                    const q = Math.max(0, Math.min(1, (p - lag) / 0.65));
                    return 1 - Math.pow(1 - q, 3);
                }

                width: field.width
                height: field.height / root.n + 2
                y: index * field.height / root.n
                x: dir * (field.width + 60) * (ease(root.wipe) - (1 - ease(root.cover)))
                color: index % 2 ? "#120B0E" : "#FC015A"

                Rectangle {
                    x: band.dir > 0 ? parent.width : -width
                    width: 26
                    height: parent.height
                    color: "#F6E8ED"
                }
            }
        }
    }
}

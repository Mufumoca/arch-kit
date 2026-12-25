import QtQuick

// Eye close-up strip: the window is slanted and the image is skewed back, so the character is not distorted
Item {
    id: eyes
    property real k: 0.2
    property string mood: "sober"

    Slab { x: 7; y: 8; width: eyes.width; height: eyes.height; k: eyes.k; color: "#FC015A" }
    Slab { width: eyes.width; height: eyes.height; k: eyes.k; color: "#F6E8ED" }
    Item {
        id: win
        readonly property real slack: eyes.k * height
        x: 5
        y: 4
        width: eyes.width - 10
        height: eyes.height - 8
        clip: true
        transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -eyes.k, 0, win.slack, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }

        Image {
            source: Qt.resolvedUrl("art/femme-" + eyes.mood + ".png")
            mipmap: true
            width: (win.width + win.slack) * 1.16
            height: width * 1186 / 1300
            x: -(width - win.width - win.slack) / 2
            y: win.height / 2 - height * 0.545
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, eyes.k, 0, -win.slack, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }
    }
}

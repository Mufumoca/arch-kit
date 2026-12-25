import QtQuick

// 向右倾斜的平行四边形，k 是斜率
Rectangle {
    id: slab
    property real k: 0.2
    antialiasing: true
    transform: Matrix4x4 {
        matrix: Qt.matrix4x4(1, -slab.k, 0, slab.k * slab.height, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
    }
}

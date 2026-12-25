import QtQuick
import Quickshell

// 预览，不会真的锁屏：qs -p ~/.config/quickshell/archkit-lock/demo.qml
// 输入 fail 回车看输错效果，输入其他内容回车看解锁效果；空着按 Esc 退出
ShellRoot {
    id: root

    property string password: ""
    property string phase: "idle"
    property int failTick: 0

    Timer {
        id: auth
        interval: 700
        onTriggered: {
            const ok = root.password !== "fail";
            root.password = "";
            root.phase = ok ? "open" : "idle";
            if (!ok)
                root.failTick++;
        }
    }

    FloatingWindow {
        implicitWidth: 1280
        implicitHeight: 720
        title: "万魔殿锁屏预览"
        color: "black"

        Scene {
            id: scene
            anchors.fill: parent
            focus: true
            phase: root.phase
            length: Array.from(root.password).length
            failTick: root.failTick
            onTyped: t => root.password += t
            onBackspace: root.password = root.password.slice(0, -1)
            onClearAll: root.password ? root.password = "" : Qt.quit()
            onSubmit: {
                if (!root.password)
                    return;
                root.phase = "busy";
                auth.start();
            }
            onCovered: Qt.quit()
            Component.onCompleted: {
                forceActiveFocus();
                intro();
            }
        }
    }
}

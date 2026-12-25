import QtQuick
import Quickshell

// Preview, does not really lock: qs -p ~/.config/quickshell/archkit-lock/demo.qml
// Type fail + Enter for the wrong-password effect, anything else + Enter for the unlock; Esc on an empty field quits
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

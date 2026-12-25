import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

// Privacy screen covering the local monitors during a remote session, started by niri-display.py.
// input-guard holds the physical keyboard and mouse, so there is nothing to click here; it also reads the password and only sends the character count.
ShellRoot {
    id: root

    readonly property string virtualOutput: Quickshell.env("CURTAIN_VIRTUAL_OUTPUT") || "HDMI-A-1"
    readonly property bool previewMode: Quickshell.env("CURTAIN_PREVIEW") === "1"
    readonly property string client: Quickshell.env("CURTAIN_CLIENT") || ""
    readonly property double since: Number(Quickshell.env("CURTAIN_SINCE") || 0) * 1000

    property string phase: "active" // active | ending | lockFailed
    property int input: -1          // physical input: -1 unknown, 0 could not be blocked, 1 blocked
    property bool promptOpen: false
    property bool guardMode: false  // true: input-guard reads the password
    property int length: 0
    property string typed: ""       // only used when input-guard does not hold the keyboard
    property bool verifying: false
    property bool wrong: false
    property bool caps: false

    readonly property color ink: "#120B0E"
    readonly property color paper: "#F6E8ED"
    readonly property color muted: "#A58F98"
    readonly property color red: "#FF4D86"
    readonly property string cjk: "Source Han Sans CN"

    readonly property string sinceText: {
        if (!since)
            return "";
        const start = new Date(since);
        const sameDay = start.toDateString() === clock.date.toDateString();
        const min = Math.max(0, Math.floor((clock.date.getTime() - since) / 60000));
        const span = min < 1 ? "刚刚开始" : min < 60 ? `已 ${min} 分钟` : `已 ${Math.floor(min / 60)} 小时 ${min % 60} 分钟`;
        return Qt.formatDateTime(start, sameDay ? "HH:mm" : "M月d日 HH:mm") + " 连接 · " + span;
    }

    function openPrompt() {
        guardMode = false;
        typed = "";
        length = 0;
        wrong = false;
        promptOpen = true;
    }
    function submit() {
        if (!typed)
            return;
        wrong = false;
        verifying = true;
        verify.running = true;
    }
    function key(event) {
        event.accepted = true;
        if (previewMode) {
            if (event.key === Qt.Key_Escape)
                Qt.quit();
            return;
        }
        if (!promptOpen || guardMode || verifying)
            return;
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            submit();
            return;
        }
        if (event.key === Qt.Key_Escape) {
            typed = "";
            if (phase !== "lockFailed") {
                promptOpen = false;
                returnFocus.running = true;
            }
        } else if (event.key === Qt.Key_Backspace) {
            typed = typed.slice(0, -1);
        } else if (event.text.length > 0 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
            typed += event.text;
            wrong = false;
        }
        length = typed.length;
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    IpcHandler {
        target: "curtain"

        // While input-guard holds the keyboard this can only come from the remote side, so ignore it
        function openUnlock(): bool {
            if (root.input === 1)
                return false;
            root.openPrompt();
            return true;
        }
        function guardPrompt(length: int, status: string, caps: bool): void {
            root.guardMode = true;
            root.length = length;
            root.caps = caps;
            root.wrong = status === "wrong";
            root.verifying = status === "verifying";
            root.promptOpen = status !== "closed";
        }
        function inputState(off: bool): void {
            root.input = off ? 1 : 0;
        }
        function phase(name: string): void {
            root.phase = name;
            root.verifying = false;
            root.promptOpen = false;
            if (name === "lockFailed") {
                root.input = -1;
                root.openPrompt();
            }
        }
    }

    Process {
        id: returnFocus
        command: ["/usr/bin/python3", Quickshell.shellDir + "/../scripts/niri-display.py", "relock-input"]
    }
    Process {
        id: verify
        command: ["/usr/bin/python3", Quickshell.shellDir + "/../scripts/niri-display.py", "verify-root-disconnect"]
        stdinEnabled: true
        onStarted: {
            write(root.typed + "\n");
            root.typed = "";
            root.length = 0;
        }
        onExited: exitCode => {
            root.verifying = false;
            root.wrong = exitCode !== 0;
        }
    }

    component Label: Text {
        color: root.paper
        font.family: root.cjk
        font.pixelSize: 22
    }
    component KeyCap: Rectangle {
        property alias text: cap.text
        width: Math.max(52, cap.implicitWidth + 28)
        height: 46
        radius: 8
        color: "#2A1E23"
        border.width: 1
        border.color: "#6B5860"
        Label { id: cap; anchors.centerIn: parent; font.weight: Font.Medium }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            visible: root.previewMode || modelData.name !== root.virtualOutput
            color: root.ink

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "sunshine-remote-curtain"
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: root.previewMode || (root.promptOpen && !root.guardMode) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            anchors { top: true; bottom: true; left: true; right: true }

            Item {
                anchors.fill: parent
                focus: true
                Keys.onPressed: event => root.key(event)
            }

            // Within the Overlay layer, later notifications and volume popups cover this window;
            // niri draws popups above all normal surfaces of a layer, so the content lives in a fullscreen popup.
            PopupWindow {
                anchor.window: win
                visible: win.backingWindowVisible
                // win is still 0x0 when created; using its size causes a protocol error that kills the process
                implicitWidth: win.modelData.width
                implicitHeight: win.modelData.height
                color: root.ink

                MouseArea {
                    anchors.fill: parent
                    enabled: root.previewMode
                    onClicked: Qt.quit()
                }

                Item {
                    width: 1920
                    height: 1080
                    anchors.centerIn: parent
                    scale: Math.min(parent.width / 1920, parent.height / 1080)

                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 370
                        spacing: 18
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.phase === "active" ? "这台电脑正在被远程使用" : root.phase === "ending" ? "远程已断开" : "远程已断开，但没能锁屏"
                            font.pixelSize: 56
                            font.weight: Font.Bold
                        }
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.phase === "active" ? [root.client, root.sinceText].filter(t => t).join(" · ") : root.phase === "ending" ? "正在锁屏…" : "为了不露出桌面，这个画面会一直留着"
                            color: root.muted
                            font.pixelSize: 24
                        }
                    }

                    Row {
                        visible: root.phase === "active" && !root.promptOpen
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 590
                        spacing: 12
                        Label { anchors.verticalCenter: parent.verticalCenter; text: "要在本机使用，请按"; rightPadding: 8 }
                        KeyCap { text: "Ctrl" }
                        KeyCap { text: "Alt" }
                        KeyCap { text: "U" }
                    }

                    Column {
                        visible: root.promptOpen
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 580
                        spacing: 16
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 480
                            height: 64
                            radius: 10
                            color: "#1E1418"
                            border.width: 2
                            border.color: root.wrong ? root.red : "#6B5860"
                            clip: true
                            Label {
                                visible: root.length === 0
                                anchors.centerIn: parent
                                text: "root 密码"
                                color: root.muted
                            }
                            Row {
                                anchors.centerIn: parent
                                spacing: 10
                                Repeater {
                                    model: Math.min(root.length, 20)
                                    Rectangle { width: 12; height: 12; radius: 6; color: root.paper }
                                }
                            }
                        }
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.verifying ? "正在验证…" : root.wrong ? "密码不对，请重新输入" : root.phase === "lockFailed" ? "按 Enter 回到桌面" : "按 Enter 断开远程并回到桌面，按 Esc 取消"
                            color: root.wrong && !root.verifying ? root.red : root.muted
                        }
                        Label {
                            visible: root.caps
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "大写锁定已打开"
                        }
                    }

                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 960
                        text: root.previewMode ? "预览 · 按 Esc 或点击任意位置关闭" : root.phase !== "active" ? "" : (root.input === 1 ? "本机键盘和鼠标已停用 · " : root.input === 0 ? "本机键盘和鼠标没能停用 · " : "") + "远程断开后会自动锁屏"
                        color: root.muted
                        font.pixelSize: 20
                    }
                }
            }
        }
    }
}

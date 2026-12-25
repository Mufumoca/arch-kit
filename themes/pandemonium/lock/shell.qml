import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam

// Pandemonium lock screen, started by lock.sh. One-shot process: locks on start, exits after the unlock animation
ShellRoot {
    id: root

    property string password: ""
    property string phase: "idle"
    property int failTick: 0
    property string message: ""
    property bool capsLock: false
    property bool released: false
    property real wipe: 0
    readonly property string run: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/archkit-lock"

    function mark(name) {
        Quickshell.execDetached(["touch", run + "." + name]);
    }
    function submit() {
        if (!password || phase !== "idle")
            return;
        phase = "busy";
        if (!pam.start())
            fail("验证服务没启动，再试一次。");
    }
    function fail(text) {
        message = text;
        failTick++;
        password = "";
        phase = "idle";
    }
    function release() {
        if (released)
            return;
        released = true;
        // Drop secure first, or lock.sh --wait would take an immediate relock for already locked
        Quickshell.execDetached(["sh", "-c", 'rm -f "$1.secure"; touch "$1.released"', "sh", run]);
        lock.locked = false;
        wipeAnim.start();
    }

    PamContext {
        id: pam
        configDirectory: Quickshell.shellDir + "/pam"
        config: "archkit-lock"
        onResponseRequiredChanged: if (responseRequired) respond(root.password)
        onCompleted: result => {
            if (result === PamResult.Success) {
                root.password = "";
                root.phase = "open";
            } else {
                root.fail(result === PamResult.Error ? "验证出错了，再试一次。" : "");
            }
        }
    }

    // For unlocking from a TTY when something goes wrong; same privileges as DMS's own lock unlock
    IpcHandler {
        target: "lock"
        function unlock(): void {
            root.phase = "open";
        }
        function status(): string {
            return `${root.phase} secure=${lock.secure} fails=${root.failTick}`;
        }
    }

    WlSessionLock {
        id: lock
        locked: true

        onSecureChanged: if (secure) root.mark("secure")
        onLockedChanged: {
            // The compositor refused the lock, e.g. another locker is active
            if (!locked && !root.released) {
                root.mark("refused");
                refusedQuit.start();
            }
        }

        WlSessionLockSurface {
            color: "#120B0E"

            Scene {
                anchors.fill: parent
                focus: true
                phase: root.phase
                length: Array.from(root.password).length
                failTick: root.failTick
                message: root.message
                capsLock: root.capsLock
                onTyped: t => root.password += t
                onBackspace: root.password = Array.from(root.password).slice(0, -1).join("")
                onClearAll: root.password = ""
                onSubmit: root.submit()
                onCovered: root.release()
                Component.onCompleted: {
                    forceActiveFocus();
                    intro();
                }
            }
        }
    }

    Timer {
        id: refusedQuit
        interval: 200
        onTriggered: Qt.quit()
    }
    // Exit if the lock never engages; lock.sh retries
    Timer {
        running: !lock.secure && !root.released
        interval: 6000
        onTriggered: Qt.exit(1)
    }
    // Animations stall while the screen is off, so exit on a timer
    Timer {
        running: root.released
        interval: 2000
        onTriggered: Qt.quit()
    }
    // Unlock even if the transition has not finished
    Timer {
        running: root.phase === "open" && !root.released
        interval: 2500
        onTriggered: root.release()
    }

    SequentialAnimation {
        id: wipeAnim
        PauseAnimation { duration: 60 }
        NumberAnimation { target: root; property: "wipe"; from: 0; to: 1; duration: 620 }
        ScriptAction { script: Qt.quit() }
    }

    Variants {
        model: root.phase === "open" ? Quickshell.screens : []

        PanelWindow {
            required property var modelData
            screen: modelData
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "archkit-lock-reveal"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            Slash {
                anchors.fill: parent
                cover: 1
                wipe: root.wipe
            }
        }
    }

    Process {
        running: true
        command: ["sh", "-c", "ls -d /sys/class/leds/*::capslock 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: leds.model = text.split("\n").filter(l => l)
        }
    }
    Instantiator {
        id: leds
        model: []
        FileView {
            required property string modelData
            path: modelData + "/brightness"
            blockLoading: true
            printErrors: false
        }
    }
    Timer {
        running: leds.count > 0 && root.phase !== "open"
        interval: 400
        repeat: true
        onTriggered: {
            let on = false;
            for (let i = 0; i < leds.count; i++) {
                leds.objectAt(i).reload();
                on = on || leds.objectAt(i).text().trim() !== "0";
            }
            root.capsLock = on;
        }
    }
}

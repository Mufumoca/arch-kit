import QtQuick
import qs.Common
import qs.Services

// What the two launcher views share: colours, the selection and its actions, mouse and keyboard
Item {
    id: order

    required property var ctl
    property real t: 1
    // False when switching views, so the text typed so far is not selected
    property bool fresh: true
    // Left and Right move through the results
    property bool sideways: false
    signal closeRequested
    signal viewRequested
    signal windowRequested(int id)

    // Open windows as { id, names, title, where, here }, the most recently used first and the one in use last
    property var windows: []
    readonly property var running: windowsOf(front)
    function windowsOf(item) {
        if (item?.type !== "app")
            return [];
        const id = String(item.id).toLowerCase();
        return windows.filter(w => w.names.includes(id));
    }

    readonly property color ink: "#120B0E"
    readonly property color paper: "#F6E8ED"
    readonly property color red: "#FC015A"
    readonly property color pink: "#F098AE"
    readonly property color dim: "#8F7480"

    // What is on screen. It follows the controller once per event, after list and selection have both been updated
    property var rows: []
    property var keys: []
    property int spot: -1
    property var front: null
    property string rowsMode: ""
    // DMS empties the list while it looks for files; the last results stay until the new ones are in
    property bool holding: false
    // still: put everything in place at once, the opening animation is running anyway
    signal laid(bool fresh, bool still)
    property bool begun: false
    Component.onCompleted: sync()
    signal struck

    readonly property int total: rows.filter(e => !e.isHeader).length
    // Counts through the numbers when the total changes
    property real counted: total
    Behavior on counted {
        enabled: !Theme.reduceMotion && t === 1
        NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
    }
    // File search needs two letters
    readonly property bool idle: total === 0 && (ctl.searchQuery === "" || ctl.searchMode === "files" && ctl.searchQuery.trim().length < 2)
    readonly property bool dry: total === 0 && !idle && waited
    // A file search that fails never reports back, so stop waiting for it after a moment
    readonly property bool searching: ctl.isSearching || ctl.isFileSearching
    property bool waited: !searching
    Timer {
        id: patience
        running: searching
        interval: 1500
        onTriggered: waited = true
    }
    onSearchingChanged: {
        waited = !searching;
        Qt.callLater(sync);
    }
    onWaitedChanged: Qt.callLater(sync)
    Connections {
        target: ctl
        function onFlatModelChanged() {
            Qt.callLater(sync);
        }
        function onSelectedFlatIndexChanged() {
            Qt.callLater(sync);
        }
        function onSelectedItemChanged() {
            Qt.callLater(sync);
        }
        function onSearchQueryChanged() {
            if (!searching)
                return;
            waited = false;
            patience.restart();
        }
    }
    function sync() {
        const list = ctl.flatModel;
        holding = list.length === 0 && rows.length > 0 && searching && !waited && rowsMode === ctl.searchMode;
        if (holding)
            return;
        const fresh = list !== rows;
        if (!fresh && spot === ctl.selectedFlatIndex && front === ctl.selectedItem)
            return;
        if (fresh) {
            const seen = {};
            keys = list.map(e => {
                // Some of DMS's own entries come with an empty id, and Springs takes an empty key for a free seat
                const id = e.isHeader ? "#" + (e.sectionId ?? e.section?.title) : "=" + (e.item?.id || e.item?.name || "");
                seen[id] = (seen[id] ?? 0) + 1;
                return seen[id] > 1 ? id + "#" + seen[id] : id;
            });
            rows = list;
            rowsMode = ctl.searchMode;
        }
        spot = ctl.selectedFlatIndex;
        const other = front?.id !== ctl.selectedItem?.id;
        front = ctl.selectedItem;
        if (other) {
            act = 0;
            if (front && !Theme.reduceMotion)
                turn.restart();
        }
        const still = !begun && t < 1;
        begun = true;
        laid(fresh, still);
    }
    function search(text) {
        act = 0;
        ctl.setSearchQuery(text);
    }

    // Runs from 0 to 1 when another result is described, so its text can slide in
    property real swing: 1
    NumberAnimation { id: turn; target: order; property: "swing"; from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic }
    // The search bar swells a little on every keystroke
    property real pulse: 0
    SequentialAnimation {
        id: beat
        NumberAnimation { target: order; property: "pulse"; to: 1; duration: 55; easing.type: Easing.OutQuad }
        NumberAnimation { target: order; property: "pulse"; to: 0; duration: 260; easing.type: Easing.OutCubic }
    }
    onStruck: if (!Theme.reduceMotion) beat.restart()

    function mix(a: color, b: color, f: real): color {
        f = Math.max(0, Math.min(1, f));
        return Qt.rgba(a.r + (b.r - a.r) * f, a.g + (b.g - a.g) * f, a.b + (b.b - a.b) * f, a.a + (b.a - a.a) * f);
    }

    // F1 to F9 open the first nine results
    readonly property var quick: {
        const out = [];
        for (let i = 0; i < rows.length && out.length < 9; i++)
            if (!rows[i].isHeader)
                out.push(i);
        return out;
    }
    property int act: 0
    readonly property var acts: {
        const it = front;
        if (!it)
            return [];
        const out = it.primaryAction ? [it.primaryAction] : [];
        const other = running.find(w => !w.here);
        if (other)
            out.push({ name: running.length > 1 ? "切到最近的窗口" : "切到已开的窗口", icon: "select_window", run: () => windowRequested(other.id) });
        if (it.type === "plugin") {
            const more = PluginService.pluginInstances[it.pluginId]?.getContextMenuActions?.(it.data) ?? [];
            return out.concat((Array.isArray(more) ? more : []).map(a => ({ name: a.text || a.name || "", icon: a.icon, run: a.action })));
        }
        if (it.isCore)
            return out;
        if (it.type === "app" && SessionService.nvidiaCommand)
            out.push({ name: "用独显打开", icon: "memory", action: "launch_dgpu" });
        return out.concat(it.actions ?? []);
    }

    // Hovering selects only once the pointer really moves, not when the panel or a row slides in under it
    property point mouseAt: Qt.point(-1, -1)
    property bool mouseAwake: false
    function mouseMoved(p) {
        if (t < 1 || mouseAt.x < 0) {
            mouseAt = p;
            return false;
        }
        if (Math.abs(p.x - mouseAt.x) + Math.abs(p.y - mouseAt.y) < (mouseAwake ? 1 : 6))
            return false;
        mouseAt = p;
        mouseAwake = true;
        return true;
    }

    function late(i) {
        const p = Math.max(0, Math.min(1, (t - 0.16 - i * 0.045) / 0.45));
        return Math.pow(1 - p, 3) * 150;
    }
    // Title of the section a row belongs to
    function sectionOf(i) {
        for (; i >= 0; i--)
            if (rows[i]?.isHeader)
                return rows[i].section?.title ?? "";
        return "";
    }
    function pictureOf(item) {
        const p = item?.type === "file" && !item.data?.is_dir ? String(item.data?.path ?? "") : "";
        return /\.(png|jpe?g|webp|gif|bmp|avif)$/i.test(p) ? "file://" + p.split("/").map(encodeURIComponent).join("/") : "";
    }
    function pouredOf(item) {
        return item?.type === "app" ? (AppUsageHistoryData.appUsageRanking[item.id]?.usageCount ?? 0) : 0;
    }
    function iconOf(item) {
        const kind = item?.iconType;
        return !item ? "" : kind === "material" || kind === "nerd" ? "material:" + (item.icon || "apps") : kind === "unicode" ? "unicode:" + item.icon : item.icon || "";
    }
    function plain(text) {
        return String(text ?? "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }
    // Mark the matching characters red
    function marked(name, tint) {
        const q = ctl.searchQuery.trim();
        const at = q ? name.toLowerCase().indexOf(q.toLowerCase()) : -1;
        return at < 0 ? plain(name) : plain(name.slice(0, at)) + `<font color="${tint}">` + plain(name.slice(at, at + q.length)) + "</font>" + plain(name.slice(at + q.length));
    }
    function go(fresh) {
        sync();
        if (act > 0 && act < acts.length)
            return runAct(act);
        ctl.executeSelected(fresh);
    }
    function runAct(i) {
        sync();
        const a = acts[i];
        if (!a || !ctl.selectedItem)
            return;
        if (i === 0)
            return ctl.executeSelected(false);
        if (typeof a.run === "function") {
            a.run();
            ctl.itemExecuted();
            return;
        }
        ctl.executeAction(ctl.selectedItem, a);
    }

    function turnAct(step) {
        if (acts.length > 1)
            act = (act + step + acts.length) % acts.length;
    }
    function pressed(event, typed) {
        const c = ctl;
        const ctrl = event.modifiers & Qt.ControlModifier;
        event.accepted = true;
        // Same as DMS's defaults: Ctrl or Alt + 1 to 4 picks a category, Ctrl + Tab cycles
        if ((event.modifiers & (Qt.ControlModifier | Qt.AltModifier)) && event.key >= Qt.Key_1 && event.key <= Qt.Key_4)
            return c.setMode(["all", "apps", "files", "plugins"][event.key - Qt.Key_1]);
        if (ctrl && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab))
            return c.cycleMode(event.key === Qt.Key_Backtab);
        if (event.key >= Qt.Key_F1 && event.key <= Qt.Key_F9) {
            sync();
            const i = quick[event.key - Qt.Key_F1];
            if (i !== undefined) {
                c.selectIndex(i);
                c.executeSelected(false);
            }
            return;
        }
        switch (event.key) {
        case Qt.Key_F11:
            return viewRequested();
        case Qt.Key_Left:
            if (sideways && !event.modifiers)
                return c.selectPrevious();
            break;
        case Qt.Key_Right:
            if (sideways && !event.modifiers)
                return c.selectNext();
            break;
        case Qt.Key_Escape:
            if (act > 0)
                act = 0;
            else if (!c.collapseExpanded() && !c.clearPluginFilter())
                closeRequested();
            return;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            if (event.modifiers & Qt.ShiftModifier)
                c.pasteSelected();
            else
                go(!!ctrl);
            return;
        // The results lie side by side in fullscreen, so Up and Down are free for the actions
        case Qt.Key_Down:
            return sideways ? turnAct(1) : c.selectNext();
        case Qt.Key_Up:
            return sideways ? turnAct(-1) : c.selectPrevious();
        case Qt.Key_PageDown:
            return c.selectPageDown(8);
        case Qt.Key_PageUp:
            return c.selectPageUp(8);
        case Qt.Key_Tab:
            return turnAct(1);
        case Qt.Key_Backtab:
            return turnAct(-1);
        case Qt.Key_Backspace:
            if (typed.length === 0) {
                if (c.clearPluginFilter())
                    return;
                if (c.autoSwitchedToFiles)
                    return c.restorePreviousMode();
            }
            break;
        case Qt.Key_J:
            if (ctrl)
                return c.selectNext();
            break;
        case Qt.Key_K:
            if (ctrl)
                return c.selectPrevious();
            break;
        case Qt.Key_N:
            if (ctrl)
                return c.selectNextSection();
            break;
        case Qt.Key_P:
            if (ctrl)
                return c.selectPreviousSection();
            break;
        }
        event.accepted = false;
    }
}

import QtQuick
import qs.Common
import qs.Services

// What the two launcher views share: colours, the selection and its actions, mouse and keyboard
Item {
    required property var ctl
    property real t: 1
    // False when switching views, so the text typed so far is not selected
    property bool fresh: true
    // Left and Right move through the results
    property bool sideways: false
    signal closeRequested
    signal viewRequested

    readonly property color ink: "#120B0E"
    readonly property color paper: "#F6E8ED"
    readonly property color red: "#FC015A"
    readonly property color pink: "#F098AE"
    readonly property color dim: "#8F7480"

    readonly property var chosen: ctl.selectedItem
    readonly property int total: ctl.flatModel.filter(e => !e.isHeader).length
    readonly property bool dry: total === 0 && ctl.searchQuery !== "" && waited
    // A file search that fails never reports back, so stop waiting for it after a moment
    readonly property bool searching: ctl.isSearching || ctl.isFileSearching
    property bool waited: !searching
    Timer {
        running: searching
        interval: 1500
        onTriggered: waited = true
    }
    onSearchingChanged: waited = !searching
    // F1 to F9 open the first nine results
    readonly property var quick: {
        const out = [];
        for (let i = 0; i < ctl.flatModel.length && out.length < 9; i++)
            if (!ctl.flatModel[i].isHeader)
                out.push(i);
        return out;
    }
    property int act: 0
    readonly property var acts: {
        const it = chosen;
        if (!it)
            return [];
        const out = it.primaryAction ? [it.primaryAction] : [];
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
    onChosenChanged: act = 0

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
            if (ctl.flatModel[i]?.isHeader)
                return ctl.flatModel[i].section?.title ?? "";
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
        if (act > 0 && act < acts.length)
            return runAct(act);
        ctl.executeSelected(fresh);
    }
    function runAct(i) {
        const a = acts[i];
        if (i === 0)
            return ctl.executeSelected(false);
        if (typeof a.run === "function") {
            a.run();
            ctl.itemExecuted();
            return;
        }
        ctl.executeAction(chosen, a);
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
        case Qt.Key_Down:
            return c.selectNext();
        case Qt.Key_Up:
            return c.selectPrevious();
        case Qt.Key_PageDown:
            return c.selectPageDown(8);
        case Qt.Key_PageUp:
            return c.selectPageUp(8);
        case Qt.Key_Tab:
            if (acts.length > 1)
                act = (act + 1) % acts.length;
            return;
        case Qt.Key_Backtab:
            if (acts.length > 1)
                act = (act - 1 + acts.length) % acts.length;
            return;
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

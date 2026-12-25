import QtQuick
import qs.Common
import qs.Services
import qs.Widgets
import qs.DCommon.Widgets

// The list on the left, the label of the selected bottle on the right
Item {
    id: panel

    required property var ctl
    property real t: 1
    signal closeRequested

    width: 1040
    height: 632

    readonly property color ink: "#120B0E"
    readonly property color paper: "#F6E8ED"
    readonly property color red: "#FC015A"
    readonly property color pink: "#F098AE"
    readonly property color dim: "#8F7480"
    readonly property real k: 0.1
    readonly property real bodyH: 600
    readonly property int rowH: 48

    readonly property var chosen: ctl.selectedItem
    readonly property int total: ctl.flatModel.filter(e => !e.isHeader).length
    readonly property bool dry: total === 0 && ctl.searchQuery !== "" && waited
    // A file search that fails never reports back, so stop waiting for it after a moment
    readonly property bool searching: ctl.isSearching || ctl.isFileSearching
    property bool waited: !searching
    Timer {
        running: panel.searching
        interval: 1500
        onTriggered: panel.waited = true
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

    function lean(y) {
        return k * (bodyH - y);
    }
    function late(i) {
        const p = Math.max(0, Math.min(1, (t - 0.16 - i * 0.045) / 0.45));
        return Math.pow(1 - p, 3) * 150;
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

    component Zh: Text {
        color: panel.paper
        font.family: "Source Han Sans CN"
        font.weight: Font.Black
        font.pixelSize: 16
        textFormat: Text.PlainText
    }
    component Num: Text {
        color: panel.paper
        font.family: "C059"
        font.weight: Font.Bold
        font.italic: true
        font.pixelSize: 20
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: field.forceActiveFocus()
    }

    // ── Backing ──
    Slab { x: 12; y: 14; width: 600; height: panel.bodyH; k: panel.k; color: panel.red }
    Slab { y: 2; width: 600; height: panel.bodyH; k: panel.k; color: panel.ink }

    // ── Results ──
    ListView {
        id: list
        x: -44
        y: 128
        width: 740
        height: 398
        clip: true
        model: panel.ctl.flatModel.length
        currentIndex: panel.ctl.selectedFlatIndex
        // A new row count makes the view jump to row 0, a heading; point it at the selection again, without sliding there
        onModelChanged: {
            highlightMoveDuration = 0;
            currentIndex = Qt.binding(() => panel.ctl.selectedFlatIndex);
            forceLayout();
            highlightMoveDuration = Qt.binding(() => Theme.reduceMotion ? 0 : 110);
        }
        boundsBehavior: Flickable.StopAtBounds
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: 34
        preferredHighlightEnd: height - 28
        highlightMoveDuration: Theme.reduceMotion ? 0 : 110
        highlightResizeDuration: 0

        highlight: Item {
            id: bar
            readonly property real off: panel.lean(list.y + y - list.contentY) + 44
            visible: !!panel.chosen
            Slab { x: bar.off + 12; y: 6; width: 566; height: panel.rowH - 4; k: 0.2; color: panel.red }
            Slab { x: bar.off + 4; width: 566; height: panel.rowH - 4; k: 0.2; color: panel.paper }
        }

        delegate: Item {
            id: row
            required property int index
            readonly property var entry: panel.ctl.flatModel[index] ?? null
            readonly property bool head: entry?.isHeader ?? false
            readonly property var item: entry?.item ?? null
            readonly property bool lit: index === panel.ctl.selectedFlatIndex
            readonly property int hot: panel.quick.indexOf(index)
            width: list.width
            height: head ? 32 : panel.rowH

            Item {
                x: panel.lean(list.y + row.y - list.contentY) + 70 - panel.late(Math.max(0, Math.min(9, row.index)))
                width: 520
                height: parent.height

                Row {
                    visible: row.head
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Zh { text: row.entry?.section?.title ?? ""; font.pixelSize: 13; color: panel.pink }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 380; height: 1; color: "#3A2A32" }
                }

                AppIconRenderer {
                    id: icon
                    visible: !row.head
                    x: 6
                    y: (panel.rowH - 4 - height) / 2
                    width: row.lit ? 34 : 28
                    height: width
                    iconSize: width
                    iconValue: panel.iconOf(row.item)
                    materialIconSizeAdjustment: 4
                    iconColor: row.lit ? panel.ink : panel.paper
                    fallbackText: (row.item?.name ?? "?").charAt(0).toUpperCase()
                    fallbackBackgroundColor: panel.red
                    fallbackTextColor: "#FFFFFF"
                }
                Zh {
                    id: label
                    visible: !row.head
                    x: 54
                    y: (panel.rowH - 4 - height) / 2
                    width: Math.min(implicitWidth, 350)
                    elide: Text.ElideRight
                    textFormat: Text.StyledText
                    text: row.item ? panel.marked(row.item.name ?? "", row.lit ? "#D1004A" : "#FF5C86") : ""
                    font.pixelSize: row.lit ? 24 : 19
                    color: row.lit ? panel.ink : "#D9C3CC"
                    Behavior on font.pixelSize {
                        enabled: !Theme.reduceMotion
                        NumberAnimation { duration: 90 }
                    }
                }
                Zh {
                    visible: !row.head && row.item?.type !== "app"
                    anchors.left: label.right
                    anchors.leftMargin: 12
                    anchors.right: number.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: label.verticalCenter
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideMiddle
                    text: row.item?.subtitle ?? ""
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: row.lit ? "#6B4552" : panel.dim
                }
                Num {
                    id: number
                    visible: !row.head && row.hot >= 0
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    y: (panel.rowH - 4 - height) / 2
                    text: row.hot + 1
                    color: row.lit ? panel.red : "#6B4552"
                }
            }
            MouseArea {
                anchors.fill: parent
                enabled: !row.head
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: mouse => {
                    if (panel.mouseMoved(mapToGlobal(mouse.x, mouse.y)))
                        panel.ctl.selectIndex(row.index);
                }
                onClicked: {
                    panel.ctl.selectIndex(row.index);
                    panel.go(false);
                }
            }
        }
    }

    // Fade the bottom of the list so the last row does not look cut off
    Slab {
        x: panel.lean(526)
        y: 498
        width: 596
        height: 28
        k: panel.k
        gradient: Gradient {
            GradientStop { position: 0; color: "#00120B0E" }
            GradientStop { position: 0.8; color: "#120B0E" }
        }
    }

    // ── Nothing found ──
    Item {
        visible: panel.dry
        x: panel.lean(300) + 60
        y: 190
        Zh { text: "这儿没有这款酒。"; font.pixelSize: 34 }
        Zh { y: 56; width: 440; elide: Text.ElideRight; text: "「" + panel.ctl.searchQuery + "」没有找到"; font.pixelSize: 15; font.weight: Font.Medium; color: panel.dim }
        Zh { y: 84; text: "按 Ctrl + Tab 换个分类再找找"; font.pixelSize: 15; font.weight: Font.Medium; color: panel.dim }
    }

    // ── Search bar ──
    Item {
        x: panel.lean(70) - 40 - panel.late(0) * 1.4
        y: 34
        width: 680
        height: 74
        Slab { x: 8; y: 9; width: 672; height: 74; k: 0.2; color: panel.paper }
        Slab { width: 672; height: 74; k: 0.2; color: panel.red }
        DIcon { x: 40; anchors.verticalCenter: parent.verticalCenter; name: panel.ctl.searchMode === "files" ? "folder_open" : panel.ctl.searchMode === "plugins" ? "extension" : "search"; size: 34; color: "#FFFFFF" }
        Zh {
            visible: field.text === "" && field.preeditText === ""
            x: 92
            anchors.verticalCenter: parent.verticalCenter
            text: "今晚喝点什么？"
            font.pixelSize: 30
            color: "#FFA6C4"
        }
        TextInput {
            id: field
            x: 92
            width: 480
            anchors.verticalCenter: parent.verticalCenter
            clip: true
            focus: true
            color: "#FFFFFF"
            selectionColor: panel.ink
            selectedTextColor: "#FFFFFF"
            font.family: "Source Han Sans CN"
            font.weight: Font.Black
            font.pixelSize: 32
            cursorDelegate: Rectangle { width: 5; color: panel.ink; visible: field.cursorVisible }

            Component.onCompleted: {
                text = panel.ctl.searchQuery;
                selectAll();
                forceActiveFocus();
            }
            onTextEdited: panel.ctl.setSearchQuery(text)

            Keys.onPressed: event => {
                const c = panel.ctl;
                const ctrl = event.modifiers & Qt.ControlModifier;
                event.accepted = true;
                // Same as DMS's defaults: Ctrl or Alt + 1 to 4 picks a category, Ctrl + Tab cycles
                if ((event.modifiers & (Qt.ControlModifier | Qt.AltModifier)) && event.key >= Qt.Key_1 && event.key <= Qt.Key_4)
                    return c.setMode(["all", "apps", "files", "plugins"][event.key - Qt.Key_1]);
                if (ctrl && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab))
                    return c.cycleMode(event.key === Qt.Key_Backtab);
                if (event.key >= Qt.Key_F1 && event.key <= Qt.Key_F9) {
                    const i = panel.quick[event.key - Qt.Key_F1];
                    if (i !== undefined) {
                        c.selectIndex(i);
                        c.executeSelected(false);
                    }
                    return;
                }
                switch (event.key) {
                case Qt.Key_Escape:
                    if (panel.act > 0)
                        panel.act = 0;
                    else if (!c.collapseExpanded() && !c.clearPluginFilter())
                        panel.closeRequested();
                    return;
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    if (event.modifiers & Qt.ShiftModifier)
                        c.pasteSelected();
                    else
                        panel.go(!!ctrl);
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
                    if (panel.acts.length > 1)
                        panel.act = (panel.act + 1) % panel.acts.length;
                    return;
                case Qt.Key_Backtab:
                    if (panel.acts.length > 1)
                        panel.act = (panel.act - 1 + panel.acts.length) % panel.acts.length;
                    return;
                case Qt.Key_Backspace:
                    if (text.length === 0) {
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
        Connections {
            target: panel.ctl
            function onSearchQueryRequested(query) {
                field.text = query;
                panel.ctl.setSearchQuery(query);
            }
        }
        Num { anchors.right: parent.right; anchors.rightMargin: 34; anchors.verticalCenter: parent.verticalCenter; text: panel.total; font.pixelSize: 40; color: "#FFFFFF" }
    }

    // ── Categories ──
    Row {
        x: panel.lean(556) + 28 - panel.late(8)
        y: 544
        spacing: 2
        Repeater {
            model: [["all", "全部"], ["apps", "应用"], ["files", "文件"], ["plugins", "插件"]]
            Item {
                id: tab
                required property var modelData
                readonly property bool on: panel.ctl.searchMode === modelData[0]
                width: word.implicitWidth + 34
                height: 30
                Slab { visible: tab.on; width: tab.width - 6; height: tab.height; color: panel.red }
                Zh { id: word; anchors.centerIn: parent; text: tab.modelData[1]; color: tab.on || area.containsMouse ? "#FFFFFF" : panel.dim }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panel.ctl.setMode(tab.modelData[0])
                }
            }
        }
    }
    Zh { x: panel.lean(556) + 572 - implicitWidth; y: 551; text: "F1 – F9 直接开"; font.pixelSize: 12; font.weight: Font.Medium; color: "#6B4552" }

    // ── Label ──
    Label {
        x: 690 + panel.late(3) * 1.6
        y: 126
        rotation: 3 + panel.late(3) * 0.06
        host: panel
    }
}

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.Modules.DBar
import qs.Modules.DBar.Widgets as BarWidgets
import qs.Modules.SurfaceWidgets

// One dock on one screen: a slanted board with the icons on it and a white slab under the app in use
PanelWindow {
    id: dock

    required property var modelData
    readonly property string screenName: JSON.parse(modelData)[0]
    readonly property var found: SettingsData.getDockConfig(JSON.parse(modelData)[1])
    // The last known settings stay in use while the window is being taken down
    property var config: found
    onFoundChanged: if (found)
        config = found

    // ── What DMS's own parts want to know about the dock they belong to ──
    readonly property var hostWindow: dock
    readonly property var axis: edge
    readonly property bool editMode: false
    readonly property real effectiveBarThickness: boardH + 2 * peak
    readonly property real widgetThickness: config.iconSize
    AxisContext { id: edge; edge: "bottom" }
    SurfaceContext {
        id: context
        kind: "dock"
        host: dock
        config: Object.assign({}, dock.config, { launcherEnabled: false, showTrash: false, maxVisibleApps: 0, maxVisibleRunningApps: 0, showEditWidgetsInContextMenu: false })
    }
    // DMS's app list without its icons: pins, folders, windows, previews, menus and launching all stay there
    Loader {
        id: apps
        active: true
        visible: false
        sourceComponent: BarWidgets.AppsDock {
            surfaceContext: context
            widgetData: dock.config.widgets.find(w => w.widgetId === "appsDock") ?? null
            barConfig: context.config
            parentScreen: dock.screen
            axis: edge
            barThickness: dock.widgetThickness
            widgetThickness: dock.widgetThickness
            renderItems: false
            mixedStrip: hands
        }
    }
    readonly property bool previewing: strip?.previewOpen ?? false
    readonly property var strip: apps.item?.stripItem ?? null
    readonly property var items: (strip?.items ?? []).filter(i => ["pinned", "window", "grouped", "folder", "separator"].includes(i.type))
    readonly property bool menuOpen: apps.item?.interactionActive ?? false

    // ── Sizes, following the icon size set in DMS ──
    readonly property real k: config.iconSize / 40
    readonly property real pitch: config.iconSize + (config.itemSpacing + 8) * k
    readonly property real boardH: config.iconSize + 18 * k
    readonly property real peak: 7 * k // how far the white slab stands out above the board
    readonly property real baseline: height - 14 * k // where the icons stand
    readonly property real grow: config.magnification ? Math.max(0.05, Math.min(0.6, config.magnificationScale / 100 - 1)) : 0.12

    screen: Quickshell.screens.find(s => s.name === screenName) ?? null
    visible: !!screen && !!found
    color: "transparent"
    anchors { left: true; right: true; bottom: true }
    implicitHeight: Math.ceil(boardH + config.iconSize * grow + 74 * k)
    exclusiveZone: hides ? -1 : Math.ceil(boardH + peak + 6 * k)
    WlrLayershell.namespace: "archkit-dock"
    WlrLayershell.layer: config.useOverlayLayer ? WlrLayer.Overlay : WlrLayer.Top
    mask: Region { item: zone }

    // ── Hiding ──
    readonly property bool clever: config.smartAutoHide && CompositorService.supportsSmartDock
    readonly property bool hides: config.autoHide || clever
    readonly property bool covered: {
        if (!clever)
            return true;
        CompositorService.windowStateRevision;
        return CompositorService.windowsOverlapDock(screenName, config.position, boardH + peak + 6 * k, screen?.width ?? 0, screen?.height ?? 0);
    }
    property bool wanted: false
    readonly property bool reveal: items.length > 0 && (!hides || !covered || wanted || menuOpen || previewing || dragKey !== "")
    function peek() {
        wanted = true;
        leave.restart();
    }
    Timer {
        id: enter
        interval: 60 // so that brushing past the edge does not call it up
        onTriggered: dock.wanted = true
    }
    Timer {
        id: leave
        interval: 320
        onTriggered: if (!pointer.containsMouse)
            dock.wanted = false
    }
    onMenuOpenChanged: if (!menuOpen)
        leave.restart()
    onPreviewingChanged: if (!previewing)
        leave.restart()
    property real slide: reveal ? 0 : 1
    Behavior on slide {
        enabled: !Theme.reduceMotion
        SpringAnimation { spring: 4.2; damping: 0.4; epsilon: 0.0005 }
    }
    onRevealChanged: if (reveal) {
        arrange();
        springs.kick(pointer.containsMouse ? pointer.mouseX : width / 2);
    }

    // ── Places ──
    readonly property string focusKey: items.find(i => windowsOf(i).some(t => t.activated))?.uniqueKey ?? ""
    readonly property var urgent: NiriService.windows.filter(w => w.is_urgent).map(w => w.id)
    onItemsChanged: Qt.callLater(arrange)
    onFocusKeyChanged: Qt.callLater(arrange)
    onWidthChanged: Qt.callLater(arrange)
    onPitchChanged: Qt.callLater(arrange)

    function windowsOf(item) {
        return item.allWindows ? item.allWindows.map(w => w.toplevel).filter(t => t) : item.toplevel ? [item.toplevel] : [];
    }
    // Several windows of one app look the same on the dock, so their titles tell them apart
    function nameOf(item) {
        if (item.type === "folder")
            return item.folder.name || "文件夹";
        const name = item.coreAppData?.name || Paths.getAppName(item.appId, strip?.desktopEntries[item.appId] ?? null);
        const title = item.toplevel?.title ?? "";
        return item.type === "window" && title && title !== name && items.filter(i => i.appId === item.appId).length > 1 ? name + " · " + title : name;
    }
    function spanOf(item) {
        return item.type === "separator" ? pitch * 0.4 : pitch;
    }

    property string dragKey: ""
    property real dragAt: 0
    // While a pin is dragged the others already show where it would go
    function order() {
        const from = items.findIndex(i => i.uniqueKey === dragKey);
        if (from < 0)
            return items;
        const out = items.slice(), it = out.splice(from, 1)[0];
        out.splice(dropIndex(from), 0, it);
        return out;
    }
    function dropIndex(from) {
        const pins = items.filter(i => i.isPinned).length;
        const start = (width - items.reduce((sum, i) => sum + spanOf(i), 0)) / 2;
        return Math.max(0, Math.min(pins - 1, Math.floor((dragAt - start) / pitch)));
    }

    // Icons under the pointer grow and push the others aside. It is worked out from the places at rest,
    // where the point under the pointer stays put, so growing never changes what the pointer is on
    function plan() {
        const list = order(), total = list.reduce((sum, i) => sum + spanOf(i), 0);
        const hover = pointer.containsMouse && reveal && dragKey === "", x = pointer.mouseX;
        let rest = (width - total) / 2, at = 0, shift = NaN;
        const first = rest, rows = [];
        for (const item of list) {
            const span = spanOf(item), d = (rest + span / 2 - x) / (pitch * 1.9);
            const raise = hover && item.type !== "separator" ? Math.max(0, 1 - d * d) : 0;
            const size = span * (1 + grow * raise);
            if (isNaN(shift) && (x < rest + span || item === list[list.length - 1]))
                shift = Math.max(first, Math.min(first + total, x)) - (at + Math.max(0, Math.min(1, (x - rest) / span)) * size);
            rows.push({ item, raise, mid: at + size / 2, over: hover && x >= rest && x < rest + span });
            at += size;
            rest += span;
        }
        if (!hover)
            shift = first;
        for (const r of rows)
            r.place = r.item.uniqueKey === dragKey ? dragAt : r.mid + shift;
        return { rows, start: shift || 0, end: (shift || 0) + at };
    }
    property real from: width / 2
    property real to: width / 2
    Behavior on from { enabled: !Theme.reduceMotion && dock.slide < 0.9; SpringAnimation { spring: 5; damping: 0.55; epsilon: 0.05 } }
    Behavior on to { enabled: !Theme.reduceMotion && dock.slide < 0.9; SpringAnimation { spring: 5; damping: 0.55; epsilon: 0.05 } }
    property string overKey: ""
    property real spotAt: width / 2
    property real overAt: width / 2

    function arrange() {
        const p = plan();
        note(p);
        springs.lay(p.rows.map((r, i) => ({ key: r.item.uniqueKey, entry: r.item, flat: i, hot: -1, lit: r.item.uniqueKey === focusKey, place: r.place, raise: r.raise })), spotAt, true, !reveal && slide > 0.9);
        seating++;
    }
    function steer() {
        const p = plan(), goals = {};
        note(p);
        for (const r of p.rows)
            goals[r.item.uniqueKey] = r;
        springs.steer(goals, spotAt);
    }
    function note(p) {
        from = p.start;
        to = p.end;
        const over = p.rows.find(r => r.over && r.item.type !== "separator");
        overKey = over?.item.uniqueKey ?? "";
        overAt = over?.place ?? overAt;
        spotAt = p.rows.find(r => r.item.uniqueKey === focusKey)?.place ?? spotAt;
    }
    // Springs changes its seats in place, so this tells the bindings below to look again
    property int seating: 0
    function seatOf(key) {
        seating;
        const i = springs.all.findIndex(s => s.key === key && !s.away);
        return i < 0 ? null : seats.itemAt(i);
    }
    readonly property var overItem: items.find(i => i.uniqueKey === overKey) ?? null
    function describe() {
        return `${screenName} ${reveal ? "shown" : "hidden"} slide=${slide.toFixed(2)} apps=${items.length} focus=${focusKey || "-"} over=${overKey || "-"} places=${springs.all.filter(s => s.key && !s.away).map(s => s.place[0]).sort((a, b) => a - b).map(x => Math.round(x)).join(",")}`;
    }

    // ── Clicks do what they do in DMS's dock ──
    property var waiting: ({})
    function launch(item) {
        waiting = Object.assign({}, waiting, { [item.appId]: Date.now() });
        settle.restart();
        strip.launchApp(item.appId, item.coreAppData, strip.desktopEntries[item.appId] ?? null);
    }
    Timer {
        id: settle
        interval: 5000
        onTriggered: dock.waiting = {}
    }
    function press(item, button) {
        const windows = windowsOf(item), seat = seatOf(item.uniqueKey);
        if (button === Qt.RightButton && item.type !== "folder")
            return strip.contextMenu.showForButton(seat, item, seat.height, Paths.isDmsAppId(item.appId), strip.desktopEntries[item.appId] ?? null, screen, strip);
        if (item.type === "folder")
            return button === Qt.MiddleButton ? undefined : strip.contextMenu.showFolder(seat, screen);
        const active = windows.findIndex(t => t.activated);
        if (button === Qt.MiddleButton)
            return config.middleClickAction === "launch" || !windows.length ? launch(item) : windows[Math.max(0, active)].close();
        if (!windows.length)
            return launch(item);
        if (windows.length === 1)
            return CompositorService.toggleToplevel(windows[0]);
        CompositorService.activateToplevel(windows[(active + 1) % windows.length]);
    }

    // Stands in for the strip DMS draws its icons in, and tells which button the pointer is on
    Item {
        id: hands
        x: zone.x
        y: zone.y
        width: zone.width
        height: zone.height
        readonly property var hoveredButton: dock.reveal && dock.dragKey === "" ? dock.seatOf(dock.overKey) : null
        readonly property var model: []
        property int draggingIndex: -1
        property int targetIndex: -1
        function cancelDrag() {}
        function appSlot(i) { return i; }
        function dropIndex() { return -1; }
        function centerDropIndex() { return -1; }
    }
    // The part that takes the pointer: the board, or a thin strip at the edge while it is hidden
    Item {
        id: zone
        readonly property real pad: dock.reveal ? 24 * dock.k : 70 * dock.k
        x: dock.items.length ? dock.from - pad : 0
        y: dock.height - height
        width: dock.items.length ? dock.to - dock.from + pad * 2 : 0
        height: dock.items.length === 0 ? 0 : dock.reveal ? dock.boardH + dock.peak + 10 * dock.k : 2
    }
    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: dock.dragKey ? Qt.ClosedHandCursor : dock.overKey ? Qt.PointingHandCursor : Qt.ArrowCursor
        property var held: null
        property real heldAt: 0
        onContainsMouseChanged: {
            if (containsMouse) {
                leave.stop();
                if (!dock.wanted)
                    enter.restart();
            } else {
                enter.stop();
                leave.restart();
            }
            dock.steer();
        }
        onPositionChanged: mouse => {
            if (held?.isPinned && (pressedButtons & Qt.LeftButton) && Math.abs(mouse.x - heldAt) > 10)
                dock.dragKey = held.uniqueKey;
            if (dock.dragKey)
                dock.dragAt = mouse.x;
            dock.steer();
        }
        onPressed: mouse => {
            held = dock.overItem;
            heldAt = mouse.x;
        }
        onCanceled: {
            held = null;
            dock.dragKey = "";
            dock.arrange();
        }
        onReleased: mouse => {
            const item = held, key = dock.dragKey;
            held = null;
            if (key) {
                const at = dock.items.findIndex(i => i.uniqueKey === key), drop = dock.dropIndex(at);
                const all = dock.strip.items;
                dock.dragKey = "";
                if (at >= 0 && drop !== at)
                    dock.strip.movePinnedApp(all.indexOf(dock.items[at]), all.indexOf(dock.items[drop]));
                Qt.callLater(dock.arrange);
            } else if (item && item === dock.overItem) {
                dock.seatOf(item.uniqueKey)?.clink();
                dock.press(item, mouse.button);
            }
        }
    }

    // ── The board ──
    Item {
        id: body
        anchors.fill: parent
        visible: dock.slide < 0.995
        transform: Translate { y: dock.slide * (dock.boardH + dock.peak + 44 * dock.k) }

        readonly property real pad: 12 * dock.k
        readonly property real deck: height - dock.boardH - 6 * dock.k
        readonly property real lean: 0.2 * dock.boardH / 2 // so that the middle of the board is above the middle of the icons

        Slab { x: dock.from - body.pad - body.lean + 6 * dock.k; y: body.deck + 6 * dock.k; width: dock.to - dock.from + body.pad * 2; height: dock.boardH; color: "#FC015A" }
        Slab { x: dock.from - body.pad - body.lean; y: body.deck; width: dock.to - dock.from + body.pad * 2; height: dock.boardH; color: "#120B0E" }

        // Slides to the app in use and stretches while it is on the way
        Item {
            id: slab
            readonly property var under: dock.seatOf(dock.focusKey)
            property real come: under ? 1 : 0
            Behavior on come {
                enabled: !Theme.reduceMotion
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }
            property real grown: 1
            Binding { target: slab; property: "grown"; value: slab.under?.grown ?? 1; when: !!slab.under; restoreMode: Binding.RestoreNone }
            readonly property real rush: Math.min(1, Math.abs(dock.spotAt - springs.spot) / dock.pitch)
            readonly property real tall: (dock.boardH + dock.peak) * come + dock.config.iconSize * (grown - 1)
            readonly property real wide: (dock.pitch - 4 * dock.k) * grown * (1 + 0.22 * rush)
            visible: come > 0
            x: springs.spot - wide / 2 - 0.2 * tall / 2
            y: body.deck + dock.boardH - tall
            Slab { x: 5 * dock.k; y: 5 * dock.k; width: slab.wide; height: slab.tall; color: "#FC015A" }
            Slab { width: slab.wide; height: slab.tall; color: "#F6E8ED" }
        }

        Repeater {
            id: seats
            model: 40
            Seat { host: dock }
        }

        // Name of the app under the pointer, unless its windows are shown instead
        Item {
            id: tag
            readonly property var item: dock.overItem
            property var last: null
            onItemChanged: if (item)
                last = item
            readonly property bool on: !!item && dock.reveal && !dock.menuOpen && !dock.previewing && !dock.dragKey
            property real come: on ? 1 : 0
            Behavior on come {
                enabled: !Theme.reduceMotion
                NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
            }
            property real mid: dock.overAt
            Behavior on mid {
                enabled: !Theme.reduceMotion && tag.come > 0.2
                SpringAnimation { spring: 5; damping: 0.5; epsilon: 0.1 }
            }
            visible: come > 0
            opacity: come
            width: word.width + 40 * dock.k
            height: 28 * dock.k
            x: Math.max(8, Math.min(body.width - width - 8, mid - width / 2))
            y: dock.baseline - dock.config.iconSize * (1 + dock.grow) - height - 16 * dock.k + (1 - come) * 12
            Slab { x: 4 * dock.k; y: 4 * dock.k; width: parent.width; height: parent.height; color: "#120B0E" }
            Slab { width: parent.width; height: parent.height; color: "#FC015A" }
            Text {
                id: word
                anchors.centerIn: parent
                width: Math.min(implicitWidth, 320 * dock.k)
                elide: Text.ElideRight
                text: tag.last ? dock.nameOf(tag.last) : ""
                textFormat: Text.PlainText
                color: "#FFFFFF"
                font { family: "Source Han Sans CN"; weight: Font.Black; pixelSize: 14 * dock.k }
            }
        }
    }
    Springs {
        id: springs
        seats: seats
        low: -200
        high: dock.width + 200
        pitch: dock.pitch
        stagger: 0.03
        punch: 200 * dock.k
        pace: 1.05
    }
}

import QtQuick
import QtQuick.Shapes

// Ragged shapes from the game: a brush stroke with frayed ends, or a panel with torn edges
Shape {
    id: torn

    property bool brush: false
    property color color: "#1B181C"
    property color edge: "transparent"
    property real reach: Math.min(26, height * 0.6)
    property int seed: 1

    preferredRendererType: Shape.CurveRenderer

    function rnd(n) {
        const x = Math.sin(n * 127.1 + seed * 311.7) * 43758.5453;
        return x - Math.floor(x);
    }
    function stroke(w, h) {
        const n = Math.max(4, Math.round(h / 7)), step = h / n, out = [];
        for (let i = 0; i < n; i++)
            out.push(Qt.point(w - reach * 0.7 * rnd(i), (i + 0.25) * step), Qt.point(w - reach * (0.4 + 0.6 * rnd(i + 40)), (i + 1) * step));
        for (let i = n - 1; i >= 0; i--)
            out.push(Qt.point(reach * (0.4 + 0.6 * rnd(i + 80)), (i + 1) * step), Qt.point(reach * 0.7 * rnd(i + 120), (i + 0.25) * step));
        return out;
    }
    function sheet(w, h) {
        const out = [];
        const side = (x, y, dx, dy, len, from) => {
            const n = Math.max(2, Math.round(len / 24));
            for (let i = 0; i < n; i++) {
                const at = len * i / n, crack = rnd(from + i + 300) > 0.9 && i > 0;
                const deep = crack ? 9 + 6 * rnd(from + i + 500) : 2.6 * rnd(from + i);
                if (crack)
                    out.push(Qt.point(x + dx * (at - 6), y + dy * (at - 6)));
                out.push(Qt.point(x + dx * at - dy * deep, y + dy * at + dx * deep));
                if (crack)
                    out.push(Qt.point(x + dx * (at + 3), y + dy * (at + 3)));
            }
        };
        side(0, 0, 1, 0, w, 0);
        side(w, 0, 0, 1, h, 100);
        side(w, h, -1, 0, w, 200);
        side(0, h, 0, -1, h, 260);
        return out;
    }

    ShapePath {
        fillColor: torn.color
        strokeColor: torn.edge
        strokeWidth: torn.edge.a > 0 ? 1.5 : -1
        joinStyle: ShapePath.RoundJoin
        PathPolyline {
            path: {
                const p = torn.width < 1 || torn.height < 1 ? [] : torn.brush ? torn.stroke(torn.width, torn.height) : torn.sheet(torn.width, torn.height);
                return p.length ? p.concat([p[0]]) : p;
            }
        }
    }
}

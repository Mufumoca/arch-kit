import QtQuick
import QtQuick.Shapes
import qs.Widgets

// One card of the hand; the more often an app was opened, the more roses are lit
Item {
    id: card

    required property var host
    property var item: null
    // 0 at rest, 1 when raised
    property real glow: 0
    property int hot: -1
    property string face: ""

    readonly property int poured: host.pouredOf(item)
    readonly property int bloom: poured > 0 ? Math.min(5, 1 + Math.floor(Math.log2(poured))) : 0
    readonly property string picture: face || host.pictureOf(item)

    width: 200
    height: 290

    // Two strands of thorns wound around the edge
    function vine(phase) {
        const m = 13, w = width - 2 * m, h = height - 2 * m, all = 2 * (w + h);
        let d = "", thorns = "";
        for (let s = 0; s <= all; s += 5) {
            const off = 3 * Math.sin(s / 9 + phase);
            const p = s < w ? [m + s, m + off] : s < w + h ? [m + w - off, m + s - w] : s < 2 * w + h ? [m + 2 * w + h - s, m + h - off] : [m + off, m + all - s];
            d += (s ? "L" : "M") + p[0].toFixed(1) + " " + p[1].toFixed(1);
            if (s % 25 === 0)
                thorns += `M${p[0].toFixed(1)} ${p[1].toFixed(1)}l${phase ? 4 : -4} ${s % 50 ? 5 : -5}`;
        }
        return d + thorns;
    }
    function roses(from, to) {
        let d = "";
        for (let i = from; i < to; i++) {
            const x = 40 + i * 30, y = 38;
            for (let k = 0; k <= 5; k++) {
                const a = k * Math.PI * 0.4 - Math.PI / 2, px = (x + 10 * Math.cos(a)).toFixed(1), py = (y + 10 * Math.sin(a)).toFixed(1);
                d += k ? `A6.6 6.6 0 0 1 ${px} ${py}` : `M${px} ${py}`;
            }
            d += "Z";
        }
        return d;
    }
    function petals() {
        let d = "";
        for (let i = 0; i < 5; i++)
            d += `M${37 + i * 30} 38a3 3 0 0 1 6 0a5 5 0 0 1 -9 3a7 7 0 0 1 3 -10a8 8 0 0 1 11 5`;
        return d;
    }

    Torn { anchors.fill: parent; color: card.host.mix("#5E1024", "#A80F35", card.glow); seed: 3 }
    Rectangle { anchors.fill: parent; anchors.margins: 8; color: "#0D070B" }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: 100; centerY: 142; focalX: 100; focalY: 142; centerRadius: 92
                GradientStop { position: 0; color: card.host.mix("#70A01870", "#C0FC2A9A", card.glow) }
                GradientStop { position: 1; color: "#000D070B" }
            }
            PathSvg { path: "M10 50H190V234H10Z" }
        }
        ShapePath { strokeColor: "#7A5618"; strokeWidth: 2; fillColor: "transparent"; PathSvg { path: card.vine(0) } }
        ShapePath { strokeColor: "#C9973A"; strokeWidth: 2; fillColor: "transparent"; PathSvg { path: card.vine(Math.PI) } }
        ShapePath { strokeColor: "#1A0509"; strokeWidth: 1.5; fillColor: "#3D1A24"; PathSvg { path: card.roses(card.bloom, 5) } }
        ShapePath { strokeColor: "#1A0509"; strokeWidth: 1.5; fillColor: "#E0142F"; PathSvg { path: card.roses(0, card.bloom) } }
        ShapePath { strokeColor: "#90100408"; strokeWidth: 1.4; fillColor: "transparent"; PathSvg { path: card.petals() } }
    }

    Image {
        visible: card.picture !== ""
        x: 24
        y: 62
        width: 152
        height: 156
        source: card.picture
        sourceSize.width: 320
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        mipmap: true
    }
    AppIconRenderer {
        visible: card.picture === ""
        x: 50
        y: 90
        width: 100
        height: 100
        iconSize: 100
        iconValue: card.host.iconOf(card.item)
        iconColor: "#FFFFFF"
        fallbackText: (card.item?.name ?? "?").charAt(0).toUpperCase()
        fallbackBackgroundColor: "#F6E8ED"
        fallbackTextColor: "#FC015A"
    }
    Text {
        x: 22
        y: 220
        width: 156
        height: 48
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: card.host.marked(card.item?.name ?? "", "#FF5C86")
        textFormat: Text.StyledText
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        color: "#F6E8ED"
        font.family: "Noto Serif CJK SC"
        font.weight: Font.Black
        font.pixelSize: 17
        lineHeight: 0.86
    }
    Rectangle { anchors.fill: parent; color: "#120B0E"; opacity: 0.3 * (1 - card.glow) }

    // F1 to F9, drawn like the strengths above the game's bottles
    Text {
        visible: card.hot >= 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: -30
        text: card.hot + 1
        color: "#F7F2D2"
        style: Text.Outline
        styleColor: "#120B0E"
        font.family: "C059"
        font.weight: Font.Bold
        font.pixelSize: 36
    }
}

import QtQuick
import qs.Common

// The search text, drawn letter by letter so that each letter can move. Editing is still done by the input underneath,
// which also draws the text itself while text is selected or an input method is composing
Item {
    id: typing

    property alias field: field
    property string family
    property int size: 28
    property color color: "#FFFFFF"
    property color mark: "#120B0E"
    property real caret: 4
    property bool caretWhenEmpty: true
    property bool centered: false
    readonly property bool empty: field.text === "" && field.preeditText === ""
    // Scripts whose letters join or combine cannot be drawn one by one
    readonly property bool lettered: field.selectedText === "" && field.preeditText === "" && /^[\x20-\x7e\u00a1-\u024f\u2010-\u2027\u3000-\u30ff\u3400-\u9fff\uff01-\uffee]{0,40}$/.test(field.text)

    signal edited(string text)
    signal struck

    property var ids: []
    property string was: ""
    property int made: 0
    property bool composed: false

    // Letters before and after the edited part keep their identity, the rest are new
    function spell(jump) {
        const now = Array.from(field.text), old = Array.from(was);
        let a = 0, b = 0;
        while (a < now.length && a < old.length && now[a] === old[a])
            a++;
        while (b < now.length - a && b < old.length - a && now[now.length - 1 - b] === old[old.length - 1 - b])
            b++;
        if (field.text !== was) {
            const fresh = now.slice(a, now.length - b).map(() => "c" + ++made);
            ids = ids.slice(0, a).concat(fresh, ids.slice(old.length - b));
            was = field.text;
        }
        let pos = 0;
        const rows = now.map((ch, i) => {
            const x = field.positionToRectangle(pos).x;
            pos += ch.length;
            return { key: ids[i], entry: ch, flat: i, hot: -1, lit: false, place: x };
        });
        // Text from an input method was already on screen, so it only settles
        letters.start = composed ? 0.7 : 0.3;
        letters.lay(rows.slice(0, seats.count), field.cursorRectangle.x, true, jump === true || !lettered);
        if (field.preeditText === "")
            composed = false;
    }

    Component.onCompleted: spell(true)
    onWidthChanged: Qt.callLater(spell)

    TextInput {
        id: field
        anchors.fill: parent
        clip: true
        focus: true
        horizontalAlignment: typing.centered ? Text.AlignHCenter : Text.AlignLeft
        verticalAlignment: Text.AlignVCenter
        color: typing.lettered ? "transparent" : typing.color
        selectionColor: typing.mark
        selectedTextColor: "#FFFFFF"
        font.family: typing.family
        font.weight: Font.Black
        font.pixelSize: typing.size
        cursorDelegate: Item {}
        onTextEdited: {
            typing.edited(text);
            typing.struck();
        }
        onTextChanged: Qt.callLater(typing.spell)
        onCursorRectangleChanged: Qt.callLater(typing.spell)
        onPreeditTextChanged: {
            if (preeditText !== "") {
                typing.composed = true;
                typing.struck();
            }
            Qt.callLater(typing.spell);
        }
    }
    Item {
        anchors.fill: parent
        clip: true
        visible: typing.lettered
        Repeater {
            id: seats
            model: 48
            Text {
                id: letter
                property var entry: ""
                property int flat: -1
                property int hot: -1
                property bool lit: false
                property bool away: false
                property bool seated: false
                property real place: 0
                property real show: 0
                property real hop: 0
                property real lift: 0
                visible: seated
                text: entry
                textFormat: Text.PlainText
                font: field.font
                color: typing.color
                x: place
                y: (typing.height - height) / 2 + (1 - show) * (away ? 20 : 16)
                scale: away ? 0.6 + 0.4 * show : 0.45 + 0.55 * show
                opacity: Math.max(0, Math.min(1, show * 1.4))
            }
        }
    }
    Rectangle {
        visible: field.activeFocus && (typing.caretWhenEmpty || !typing.empty)
        x: letters.spot
        anchors.verticalCenter: parent.verticalCenter
        width: typing.caret
        height: field.cursorRectangle.height
        color: typing.mark
    }
    Springs {
        id: letters
        seats: seats
        low: -200
        high: typing.width + 200
        pitch: typing.size * 0.6
        stagger: 0.02
        pace: 1.7
    }
}

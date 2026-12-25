import QtQuick

//? One line icon. Each glyph is drawn on a 24 x 24 field.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  name   a key of `glyphs`; an unknown name draws a plain ring
//?              color  line color
//?   dispatch   (intent, payload) => void, not used by this widget
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    //? lines are SVG path data, dots are [x, y, radius]
    readonly property var glyphs: ({
        cpu: {
            lines: "M 5 5 H 19 V 19 H 5 Z M 9 9 H 15 V 15 H 9 Z M 9 2 V 5 M 15 2 V 5 M 9 19 V 22 M 15 19 V 22"
                + " M 2 9 H 5 M 2 15 H 5 M 19 9 H 22 M 19 15 H 22"
        },
        memory: {
            lines: "M 3 6 H 21 V 16 H 3 Z M 7 9 V 13 M 11 9 V 13 M 15 9 V 13 M 6 16 V 19 M 10 16 V 19 M 14 16 V 19 M 18 16 V 19"
        },
        disk: { lines: "M 3 5 H 21 V 19 H 3 Z M 3 14 H 21", dots: [[17, 16.5, 1]] },
        network: { lines: "M 3 14 H 21 V 20 H 3 Z M 12 14 V 9 M 8 9 H 16 M 8 9 V 4 H 16 V 9", dots: [[7, 17, 1]] },
        gpu: {
            lines: "M 2 6 H 19 V 18 H 2 Z M 13.5 12 A 3 3 0 1 1 7.5 12 A 3 3 0 1 1 13.5 12 M 19 9 H 22 M 19 15 H 22 M 5 18 V 20"
        },
        temperature: { lines: "M 10 13.5 V 5 A 2 2 0 0 1 14 5 V 13.5 A 4 4 0 1 1 10 13.5 Z M 12 9 V 15.5" },
        processes: { lines: "M 9 6 H 20 M 9 12 H 20 M 9 18 H 20", dots: [[4.5, 6, 1.1], [4.5, 12, 1.1], [4.5, 18, 1.1]] },
        performance: { lines: "M 3 12 L 7 12 L 10 5 L 14 19 L 17 12 L 21 12" }
    })
    readonly property var unknownGlyph: ({ lines: "M 20 12 A 8 8 0 1 1 4 12 A 8 8 0 1 1 20 12" })

    implicitWidth: root.style.iconSize
    implicitHeight: root.style.iconSize

    function previewStyle() {
        return { iconSize: 16 }
    }

    function previewData() {
        return { name: "cpu", color: "#bdc3c7" }
    }

    function glyph(name) {
        return Object.prototype.hasOwnProperty.call(root.glyphs, name) ? root.glyphs[name] : root.unknownGlyph
    }

    onStyleChanged: canvas.requestPaint()
    onModelDataChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true

        onWidthChanged: canvas.requestPaint()
        onHeightChanged: canvas.requestPaint()

        onPaint: {
            const ctx = canvas.getContext("2d")
            const shape = root.glyph(root.modelData.name)
            const side = Math.min(canvas.width, canvas.height)
            ctx.reset()
            ctx.scale(side / 24, side / 24)
            ctx.strokeStyle = root.modelData.color
            ctx.fillStyle = root.modelData.color
            ctx.lineWidth = 1.6
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            ctx.path = shape.lines
            ctx.stroke()
            for (const dot of shape.dots ?? []) {
                ctx.beginPath()
                ctx.arc(dot[0], dot[1], dot[2], 0, Math.PI * 2)
                ctx.fill()
            }
        }
    }
}

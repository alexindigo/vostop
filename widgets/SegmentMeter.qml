import QtQuick

//? Levels on a dark display, built from small segments lit from below, with
//? an optional reading under them. A single level is drawn as two columns.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  bars  [{fraction}] 0 to 1, one meter each
//?              text  reading below, may be empty
//?   dispatch   (intent, payload) => void, not used by this widget
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property var bars: root.modelData.bars ?? []
    readonly property string readingText: root.modelData.text ?? ""
    readonly property int inset: 8
    //? 2 px lit, 1 px dark
    readonly property int segmentStep: 3

    implicitWidth: Math.max(80, Math.ceil(reading.implicitWidth) + root.inset * 2,
        root.bars.length * (root.bars.length > 20 ? 5 : 8) + root.inset * 2)
    implicitHeight: 96

    function previewStyle() {
        return {
            screen: "#16191b", screenText: "#fcfcfc", chartBorder: "#3b3f44", meterOn: "#81c784", meterOff: "#3881c784",
            radiusControl: 4, borderWidth: 1, fontFamily: "Noto Sans", fontBody: 13
        }
    }

    function previewData() {
        return { bars: [{ fraction: 0.21 }], text: "21%" }
    }

    //? Any load at all lights one segment
    function litSegments(fraction, total) {
        if (!(fraction > 0))
            return 0
        return Math.min(total, Math.max(1, Math.round(fraction * total)))
    }

    //? [{x, width, fraction}] of the columns to draw
    function columns(bars, width) {
        if (bars.length === 1) {
            const column = Math.min(21, Math.max(1, Math.floor((width - 2) / 2)))
            const start = Math.round((width - column * 2 - 2) / 2)
            return [0, 1].map(i => ({ x: start + i * (column + 2), width: column, fraction: bars[0].fraction }))
        }
        const slot = bars.length > 0 ? width / bars.length : 0
        const gap = slot > 4 ? 2 : 1
        return bars.map((bar, i) => ({ x: i * slot, width: Math.max(1, slot - gap), fraction: bar.fraction }))
    }

    onStyleChanged: canvas.requestPaint()
    onModelDataChanged: canvas.requestPaint()

    Rectangle {
        anchors.fill: parent
        color: root.style.screen
        border.color: root.style.chartBorder
        border.width: root.style.borderWidth
        radius: root.style.radiusControl
    }

    Canvas {
        id: canvas
        objectName: "meter"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: reading.visible ? reading.top : parent.bottom
        anchors.margins: root.inset
        anchors.bottomMargin: reading.visible ? 4 : root.inset

        onWidthChanged: canvas.requestPaint()
        onHeightChanged: canvas.requestPaint()

        onPaint: {
            const ctx = canvas.getContext("2d")
            const total = Math.max(0, Math.floor((canvas.height + 1) / root.segmentStep))
            ctx.clearRect(0, 0, canvas.width, canvas.height)
            for (const column of root.columns(root.bars, canvas.width)) {
                const lit = root.litSegments(column.fraction, total)
                for (let i = 0; i < total; ++i) {
                    ctx.fillStyle = i < lit ? root.style.meterOn : root.style.meterOff
                    ctx.fillRect(column.x, canvas.height - i * root.segmentStep - 2, column.width, 2)
                }
            }
        }
    }

    Text {
        id: reading
        objectName: "reading"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        anchors.bottomMargin: 5
        visible: root.readingText !== ""
        horizontalAlignment: Text.AlignHCenter
        text: root.readingText
        textFormat: Text.PlainText
        color: root.style.screenText
        font.family: root.style.fontFamily
        font.pixelSize: root.style.fontBody
        font.features: ({ "tnum": 1 })
        elide: Text.ElideRight
    }
}

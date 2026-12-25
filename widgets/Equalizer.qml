import QtQuick

//? Many small levels side by side, such as the load of every core.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  values  0 to 100, one bar each
//?   dispatch   (intent, payload) => void, not used by this widget
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property int inset: 4

    implicitWidth: 160
    implicitHeight: 44

    function previewStyle() {
        return {
            screen: "#16191b", chartBorder: "#3b3f44", meterOn: "#81c784", meterOff: "#3881c784",
            radiusControl: 4, borderWidth: 1
        }
    }

    function previewData() {
        const values = []
        for (let i = 0; i < 24; ++i)
            values.push(50 + 45 * Math.sin(i * 1.7))
        return { values: values }
    }

    //? [{x, width, lit}]: equal slots, bars at most 8 px wide, lit from below
    function bars(values, width, height) {
        const count = values?.length ?? 0
        const slot = count > 0 ? width / count : 0
        const thickness = Math.min(8, Math.max(1, slot - 2))
        const result = []
        for (let i = 0; i < count; ++i) {
            const level = Math.min(Math.max(values[i], 0), 100) / 100
            result.push({ x: i * slot + (slot - thickness) / 2, width: thickness, lit: level * height })
        }
        return result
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
        anchors.fill: parent
        anchors.margins: root.inset

        onWidthChanged: canvas.requestPaint()
        onHeightChanged: canvas.requestPaint()

        onPaint: {
            const ctx = canvas.getContext("2d")
            ctx.clearRect(0, 0, canvas.width, canvas.height)
            for (const bar of root.bars(root.modelData.values, canvas.width, canvas.height)) {
                ctx.fillStyle = root.style.meterOff
                ctx.fillRect(bar.x, 0, bar.width, canvas.height)
                ctx.fillStyle = root.style.meterOn
                ctx.fillRect(bar.x, canvas.height - bar.lit, bar.width, bar.lit)
            }
        }
    }
}

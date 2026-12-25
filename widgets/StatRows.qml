pragma ComponentBehavior: Bound

import QtQuick

//? Labeled numbers. Values end on one line and units start on it, so digits
//? line up over all rows. The theme chooses the indicator in front.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  rows        [{label, value, unit, fraction?, color?, valueColor?}]
//?                          fraction 0 to 1; without it the indicator stays empty
//?              maxColumns  rows flow into this many columns where they fit
//?   dispatch   (intent, payload) => void, not used by this widget
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property var rows: root.modelData.rows ?? []
    readonly property bool classic: root.style.bevel === "classic"
    readonly property int columnGap: 16
    readonly property int partGap: 8
    readonly property int unitGap: 3
    readonly property int ringStroke: 2
    readonly property int rowGap: root.classic ? 1 : 4
    readonly property int rowPitch: Math.ceil(metrics.height) + root.rowGap

    readonly property int indicatorSize: root.indicatorWidth(root.style.statIndicator, root.rows, root.style.fontBody)
    readonly property int labelIndent: root.indicatorSize > 0 ? root.indicatorSize + root.partGap : 0
    readonly property real labelWidth: root.widest(root.rows, "label", metrics.font)
    readonly property real valueWidth: root.widest(root.rows, "value", metrics.font)
    readonly property real unitWidth: root.widest(root.rows, "unit", metrics.font)
    readonly property real unitSpace: root.unitWidth > 0 ? root.unitWidth + root.unitGap : 0
    readonly property real cellWidth: root.labelIndent + root.labelWidth + root.partGap + root.valueWidth + root.unitSpace

    readonly property int columns: root.columnsFor(root.width, root.cellWidth, root.modelData.maxColumns ?? 1, root.rows.length)
    readonly property int lines: Math.ceil(root.rows.length / root.columns)

    implicitWidth: root.cellWidth
    implicitHeight: Math.max(0, root.lines * root.rowPitch - root.rowGap)

    function previewStyle() {
        return {
            text: "#fcfcfc", text2: "#bdc3c7", track: "#3b3f44", accent: "#3daee9", strokeStrong: "#4d5157",
            fontFamily: "Noto Sans", fontBody: 13, statIndicator: "ring", bevel: "none"
        }
    }

    function previewData() {
        return {
            rows: [
                { label: "Used", value: "21.4", unit: "GiB", fraction: 0.34 },
                { label: "Available", value: "40.1", unit: "GiB", fraction: 0.64 },
                { label: "Package power", value: "18.2", unit: "W" }
            ],
            maxColumns: 1
        }
    }

    //? `font` is an input, so the widths follow the theme's font
    function widest(rows, key, font) {
        return rows.reduce((most, row) => Math.max(most, Math.ceil(metrics.advanceWidth(String(row[key] ?? "")))), 0)
    }

    //? No indicator column when no row has a scale
    function indicatorWidth(kind, rows, fontSize) {
        if (kind === "none" || !rows.some(row => row.fraction !== undefined))
            return 0
        return kind === "bar" ? 32 : kind === "swatch" ? 8 : Math.round(fontSize * 0.95)
    }

    //? Middle of the line of a ring that fills `size`; 0 when it has no room
    function ringRadius(size) {
        return Math.max(0, (size - root.ringStroke) / 2)
    }

    function columnsFor(width, cellWidth, most, count) {
        const fitting = Math.floor((width + root.columnGap) / (cellWidth + root.columnGap))
        return Math.max(1, Math.min(most, count, fitting))
    }

    //? A long value leaves its label some room
    function valueLimit(cellWidth) {
        const labelRoom = root.labelIndent + Math.min(root.labelWidth, 48) + root.partGap
        return Math.max(0, cellWidth - root.unitSpace - labelRoom)
    }

    FontMetrics {
        id: metrics
        font.family: root.style.fontFamily
        font.pixelSize: root.style.fontBody
    }

    Repeater {
        //? A count, so new data keeps the items
        model: root.rows.length

        delegate: Item {
            id: cell

            required property int index
            readonly property var row: root.rows[cell.index] ?? {}
            readonly property bool scaled: cell.row.fraction !== undefined
            readonly property real fraction: Math.min(Math.max(cell.row.fraction ?? 0, 0), 1)
            readonly property color ink: cell.row.color ?? root.style.accent

            objectName: "row" + cell.index
            width: (root.width - root.columnGap * (root.columns - 1)) / root.columns
            height: root.rowPitch - root.rowGap
            x: (cell.index % root.columns) * (width + root.columnGap)
            y: Math.floor(cell.index / root.columns) * root.rowPitch

            Accessible.role: Accessible.StaticText
            Accessible.name: label.text + " " + value.text + " " + unit.text

            Item {
                width: root.indicatorSize
                height: parent.height
                visible: cell.scaled && root.indicatorSize > 0

                Canvas {
                    id: ring
                    objectName: "ring"
                    anchors.centerIn: parent
                    width: root.indicatorSize
                    height: root.indicatorSize
                    visible: root.style.statIndicator === "ring"

                    readonly property var look: [cell.fraction, cell.ink, root.style.track]
                    onLookChanged: ring.requestPaint()
                    onVisibleChanged: ring.requestPaint()
                    onWidthChanged: ring.requestPaint()

                    onPaint: {
                        const ctx = ring.getContext("2d")
                        const middle = ring.width / 2
                        const radius = root.ringRadius(ring.width)
                        ctx.clearRect(0, 0, ring.width, ring.height)
                        //? A hidden canvas paints too, also after its column went away
                        if (radius <= 0)
                            return
                        ctx.lineWidth = root.ringStroke
                        ctx.strokeStyle = root.style.track
                        ctx.beginPath()
                        ctx.arc(middle, middle, radius, 0, Math.PI * 2)
                        ctx.stroke()
                        if (cell.fraction <= 0)
                            return
                        ctx.strokeStyle = cell.ink
                        ctx.beginPath()
                        ctx.arc(middle, middle, radius, -Math.PI / 2, Math.PI * (2 * cell.fraction - 0.5))
                        ctx.stroke()
                    }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 4
                    visible: root.style.statIndicator === "bar"
                    color: root.style.track

                    Rectangle {
                        width: parent.width * cell.fraction
                        height: parent.height
                        color: cell.ink
                    }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: width
                    visible: root.style.statIndicator === "swatch"
                    color: cell.ink
                    border.width: root.classic ? 1 : 0
                    border.color: root.style.strokeStrong
                }
            }

            Text {
                id: label
                objectName: "label"
                anchors.left: parent.left
                anchors.leftMargin: root.labelIndent
                anchors.right: value.left
                anchors.rightMargin: root.partGap
                text: cell.row.label ?? ""
                textFormat: Text.PlainText
                color: root.classic ? root.style.text : root.style.text2
                font.family: root.style.fontFamily
                font.pixelSize: root.style.fontBody
                elide: Text.ElideRight
            }
            Text {
                id: value
                objectName: "value"
                anchors.right: parent.right
                anchors.rightMargin: root.unitSpace
                width: Math.min(Math.ceil(implicitWidth), root.valueLimit(cell.width))
                horizontalAlignment: Text.AlignRight
                text: cell.row.value ?? ""
                textFormat: Text.PlainText
                color: cell.row.valueColor ?? root.style.text
                font.family: root.style.fontFamily
                font.pixelSize: root.style.fontBody
                font.features: ({ "tnum": 1 })
                elide: Text.ElideRight
            }
            Text {
                id: unit
                objectName: "unit"
                x: cell.width - root.unitWidth
                text: cell.row.unit ?? ""
                textFormat: Text.PlainText
                color: root.classic ? root.style.text : root.style.text2
                font.family: root.style.fontFamily
                font.pixelSize: root.style.fontBody
            }
        }
    }
}

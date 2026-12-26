import QtQuick

//? Line history graph, oldest sample on the left.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  samples            values from 0 to maxValue
//?              series             several sample lists, used instead of samples
//?              seriesColors       one color per series
//?              maxValue, lineColor, gridColor
//?              gridDivisions      0 turns the grid off
//?              verticalDivisions  0 turns the vertical lines off
//?              showScreen         false leaves the background to the owner
//?   dispatch   (intent, payload) => void, not used by this widget
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    implicitWidth: 320
    implicitHeight: 120

    function previewStyle() {
        return {
            screen: "#16191b", chartBorder: "#3b3f44", radiusControl: 4, borderWidth: 1,
            chartStroke: 1.5, chartGrid: "fraction"
        }
    }

    function previewData() {
        const samples = []
        for (let i = 0; i < 120; ++i)
            samples.push(35 + 20 * Math.sin(i / 9) + 10 * Math.sin(i / 3))
        return {
            samples: samples, series: [], seriesColors: [], maxValue: 100,
            lineColor: "#4fc3f7", gridColor: "#1481c784", gridDivisions: 4, verticalDivisions: 0,
            showScreen: true
        }
    }

    //? One {samples, color} per line to draw
    function traces(data) {
        const series = data.series ?? []
        if (series.length === 0)
            return [{ samples: data.samples ?? [], color: data.lineColor }]
        const colors = data.seriesColors ?? []
        const result = []
        for (let i = 0; i < series.length; ++i)
            result.push({ samples: series[i], color: colors.length > i ? colors[i] : data.lineColor })
        return result
    }

    //? Samples spread over the width, values clamped to 0..maxValue. One that
    //? is no number is drawn as 0, so it cannot break the line
    function historyPoints(samples, maxValue, width, height, stroke = 0) {
        const count = samples ? samples.length : 0
        if (count < 2 || !(maxValue > 0))
            return []
        const points = []
        const inset = Math.min(stroke, height) / 2
        for (let i = 0; i < count; ++i) {
            const value = Number.isFinite(samples[i]) ? Math.min(Math.max(samples[i], 0), maxValue) : 0
            points.push({ x: i * width / (count - 1), y: height - inset - value / maxValue * (height - 2 * inset) })
        }
        return points
    }

    //? Inner line positions: "cells" is a fixed 12 px raster, "fraction"
    //? divides the area, "none" draws nothing
    function gridLines(mode, divisions, length) {
        const lines = []
        if (mode === "none" || divisions < 1)
            return lines
        const step = mode === "cells" ? 12 : length / divisions
        for (let at = step; at < length - 0.5; at += step)
            lines.push(Math.round(at) + 0.5)
        return lines
    }

    onStyleChanged: canvas.requestPaint()
    onModelDataChanged: canvas.requestPaint()

    Rectangle {
        anchors.fill: parent
        visible: root.modelData.showScreen !== false
        color: root.style.screen
        border.color: root.style.chartBorder
        border.width: root.style.borderWidth
        radius: root.style.radiusControl
    }

    Canvas {
        id: canvas
        objectName: "chart"
        anchors.fill: parent
        anchors.margins: root.modelData.showScreen !== false ? root.style.borderWidth : 0
        antialiasing: true

        onWidthChanged: canvas.requestPaint()
        onHeightChanged: canvas.requestPaint()

        onPaint: {
            const ctx = canvas.getContext("2d")
            const data = root.modelData
            const mode = root.style.chartGrid
            ctx.clearRect(0, 0, canvas.width, canvas.height)

            ctx.strokeStyle = data.gridColor
            ctx.lineWidth = 1
            ctx.beginPath()
            for (const y of root.gridLines(mode, data.gridDivisions, canvas.height)) {
                ctx.moveTo(0, y)
                ctx.lineTo(canvas.width, y)
            }
            //? The raster is square, so its columns follow the rows
            const columns = mode === "cells" ? data.gridDivisions : data.verticalDivisions
            for (const x of root.gridLines(mode, columns, canvas.width)) {
                ctx.moveTo(x, 0)
                ctx.lineTo(x, canvas.height)
            }
            ctx.stroke()

            ctx.lineWidth = root.style.chartStroke
            for (const trace of root.traces(data)) {
                const points = root.historyPoints(trace.samples, data.maxValue, canvas.width, canvas.height, root.style.chartStroke)
                if (points.length === 0)
                    continue
                ctx.strokeStyle = trace.color
                ctx.beginPath()
                ctx.moveTo(points[0].x, points[0].y)
                for (let i = 1; i < points.length; ++i)
                    ctx.lineTo(points[i].x, points[i].y)
                ctx.stroke()
            }
        }
    }
}

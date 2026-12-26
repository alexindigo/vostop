import QtQuick
import QtTest
import Vostop

TestCase {
    id: testCase
    name: "HistoryGraphWidget"
    width: 400
    height: 300
    visible: true
    when: windowShown

    Component {
        id: hostComponent
        WidgetHost {
            width: 200
            height: 100
            widget: "HistoryGraph"
            modelData: ({
                samples: [0, 50, 100], maxValue: 100, lineColor: "#ff0000", gridColor: "#00ff00",
                gridDivisions: 4, verticalDivisions: 0
            })
        }
    }

    Component {
        id: facadeComponent
        HistoryGraph {
            width: 200
            height: 100
            samples: [1, 2, 3]
        }
    }

    SignalSpy {
        id: paints
        signalName: "paint"
    }

    function cleanup() {
        paints.target = null
        Settings.uiThemeId = "instrumental"
    }

    function widget() {
        const host = createTemporaryObject(hostComponent, testCase)
        verify(host.item, "widget loaded")
        return host.item
    }

    function test_pointsSpanTheArea() {
        const points = widget().historyPoints([0, 50, 100], 100, 200, 80)
        compare(points.length, 3)
        compare(points[0].x, 0)
        compare(points[0].y, 80)
        compare(points[1].x, 100)
        compare(points[1].y, 40)
        compare(points[2].x, 200)
        compare(points[2].y, 0)
    }

    function test_strokeStaysInsideTheChart() {
        const points = widget().historyPoints([0, 50, 100], 100, 200, 80, 3)
        compare(points.map(point => point.y), [78.5, 40, 1.5])
    }

    function test_pointsClampValues() {
        const points = widget().historyPoints([-5, 500], 100, 10, 80)
        compare(points[0].y, 80)
        compare(points[1].y, 0)
    }

    function test_pointsWithoutANumberStayAtTheBottom() {
        const points = widget().historyPoints([NaN, 50, Infinity, undefined], 100, 30, 80)
        compare(points.map(point => point.x), [0, 10, 20, 30])
        compare(points.map(point => point.y), [80, 40, 80, 80])
    }

    function test_noPointsWithoutALine_data() {
        return [
            { tag: "empty", samples: [], maxValue: 100 },
            { tag: "single", samples: [1], maxValue: 100 },
            { tag: "missing", samples: undefined, maxValue: 100 },
            { tag: "zero-scale", samples: [1, 2], maxValue: 0 }
        ]
    }

    function test_noPointsWithoutALine(data) {
        compare(widget().historyPoints(data.samples, data.maxValue, 100, 100).length, 0)
    }

    function test_seriesReplaceSamples() {
        const item = widget()
        const single = item.traces({ samples: [1, 2], lineColor: "red" })
        compare(single.length, 1)
        compare(single[0].color, "red")
        const several = item.traces({ samples: [9], series: [[1], [2]], seriesColors: ["blue"], lineColor: "red" })
        compare(several.length, 2)
        compare(several[0].color, "blue")
        compare(several[1].color, "red")
        compare(several[1].samples[0], 2)
    }

    function test_gridFollowsMode() {
        const item = widget()
        compare(item.gridLines("none", 4, 100).length, 0)
        compare(item.gridLines("fraction", 0, 100).length, 0)
        compare(item.gridLines("cells", 0, 100).length, 0)
        compare(item.gridLines("fraction", 4, 100), [25.5, 50.5, 75.5])
        compare(item.gridLines("cells", 4, 40), [12.5, 24.5, 36.5])
    }

    function test_facadePassesPanelProperties() {
        const facade = createTemporaryObject(facadeComponent, testCase)
        const host = facade.children[0]
        verify(host.item)
        const item = host.item
        compare(item.modelData.samples.length, 3)
        compare(item.modelData.maxValue, 100)
        facade.samples = [1, 2, 3, 4]
        compare(host.item, item)
        compare(item.modelData.samples.length, 4)
        compare(facade.implicitWidth, 0)
    }

    function test_looksRepaintWithoutNewSamples_data() {
        return [
            { tag: "line color", set: graph => graph.lineColor = "red" },
            { tag: "grid color", set: graph => graph.gridColor = "red" },
            { tag: "rows", set: graph => graph.gridDivisions = 7 },
            { tag: "columns", set: graph => graph.verticalDivisions = 5 },
            { tag: "scale", set: graph => graph.maxValue = 50 },
            { tag: "series colors", set: graph => graph.seriesColors = ["red", "blue"] },
            { tag: "theme", set: () => Settings.uiThemeId = "classic" }
        ]
    }

    //? A chart whose samples stand still must still follow its look
    function test_looksRepaintWithoutNewSamples(data) {
        const facade = createTemporaryObject(facadeComponent, testCase, { series: [[1, 2, 3], [3, 1, 2]] })
        const canvas = findChild(facade, "chart")
        verify(canvas)
        tryCompare(canvas, "available", true)
        paints.target = canvas
        verify(paints.valid)
        canvas.requestPaint()
        tryVerify(() => paints.count > 0 && !isPolishScheduled(canvas))
        paints.clear()
        data.set(facade)
        tryVerify(() => paints.count > 0)
        compare(Array.from(facade.samples), [1, 2, 3])
    }
}

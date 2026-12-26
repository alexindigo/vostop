import QtQuick
import QtQuick.Layouts
import QtTest
import Vostop
import Top
import "../../qml/logic/LayoutTree.js" as LayoutTree
import "../../qml/logic/Peaks.js" as Peaks
import "LayoutFixture.js" as Fixture

//? The resource panels with the live monitors. Readings differ between
//? machines, so these tests look at structure, size and identity.
TestCase {
    id: testCase
    name: "ResourcePanels"
    width: 1400
    height: 950
    visible: true
    when: windowShown

    readonly property var panels: ["CpuCard", "MemCard", "DiskCard", "NetCard", "GpuCard", "TempCard", "WinTmPerformance",
        "Meter", "History", "StatList", "CoreBars", "MountList", "IfaceList", "GpuList", "SensorList", "StatusBar",
        "ProcessList", "ProcessTable", "ProcessToolbar"]

    Component {
        id: layoutComponent
        PanelLayout {
            width: 640
            height: 480
        }
    }

    Component {
        id: frameComponent
        PanelFrame {
            id: framed
            property bool withControls: false
            width: 400
            height: 200
            title: "CPU"
            controls: Item {
                objectName: "control"
                visible: framed.withControls
                implicitWidth: 50
                implicitHeight: 20
            }
            Item {
                objectName: "body"
                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitHeight: 40
            }
        }
    }

    //? The interfaces come last in a tick, and with every tick
    SignalSpy {
        id: ticks
        target: NetIfacesModel
        signalName: "modelReset"
    }

    Component {
        id: interfacesComponent
        ListModel {
            ListElement {
                name: "test0"
                ipv4: "192.0.2.1"
                ipv6: ""
                connected: true
                linkSpeed: 0
                downSpeed: 209715200
                upSpeed: 157286400
                downTotal: 0
                upTotal: 0
            }
        }
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Unable to assign|[Bb]inding loop|recursive rearrange/)
    }

    function cleanup() {
        Resources.net.sourceModel = NetIfacesModel
        Settings.uiThemeId = "instrumental"
        Settings.uiColorScheme = "system"
    }

    function showPanel(name, props) {
        const layout = createTemporaryObject(layoutComponent, testCase, {
            tree: Fixture.node({ source: name, props: props ?? {} }) })
        const area = findPanel(layout)
        //? Widgets load when their panel is complete, and layouts take in the
        //? new sizes at the next polish, before anything is drawn
        verify(waitForPolish(testCase.Window.window))
        return { layout: layout, host: area, panel: area.panelItem }
    }

    //? The VostopPanel in a layout, once its panel is there
    function findPanel(item) {
        let found = null
        tryVerify(() => {
            found = searchPanel(item)
            return found !== null && found.panelItem !== null
        })
        return found
    }

    function searchPanel(item) {
        if (item.sourceName !== undefined && item.panelItem !== undefined)
            return item
        for (let i = 0; i < item.children.length; ++i) {
            const found = searchPanel(item.children[i])
            if (found)
                return found
        }
        return null
    }

    function hasFailure(item) {
        if (item.objectName === "errorTile" && item.visible)
            return true
        for (let i = 0; i < item.children.length; ++i) {
            if (hasFailure(item.children[i]))
                return true
        }
        return false
    }

    function test_everyPanelLoads_data() {
        return panels.map(name => ({ tag: name }))
    }

    function test_everyPanelLoads(data) {
        const shown = showPanel(data.tag, data.tag === "StatList" ? { stats: ["cpu.usage", "mem.used"] } : {})
        verify(!hasFailure(shown.layout), "no error tile")
        verify(shown.panel.implicitHeight > 0)
        verify(shown.host.minimumWidth >= 80)
        const panel = shown.panel
        for (const theme of ["classic", "graphite", "instrumental"]) {
            for (const width of [shown.layout.implicitWidth, 1200]) {
                Settings.uiThemeId = theme
                shown.layout.width = width
                compare(shown.host.panelItem, panel, "a theme keeps the panel")
                tryVerify(() => panel.height >= panel.implicitHeight - 1, 5000, theme + " at " + width)
                verify(!hasFailure(shown.layout), theme)
            }
        }
    }

    //? Beside a panel that needs its width, an error keeps enough to be read
    function test_errorsKeepTheirWidth_data() {
        return [
            { tag: "invalid node", node: { _invalid: true, _error: "node says no" }, tile: "layoutError" },
            { tag: "missing panel", node: { source: "NoSuchPanel" }, tile: "errorTile" }
        ]
    }

    function test_errorsKeepTheirWidth(data) {
        const layout = createTemporaryObject(layoutComponent, testCase, { tree: Fixture.box("rows",
            [Fixture.node(data.node), Fixture.node({ children: [], minWidth: 300 })], { gap: 10 }) })
        tryVerify(() => findChild(layout, data.tile)?.visible === true)
        const tile = findChild(layout, data.tile)
        tryCompare(layout, "minimumWidth", tile.implicitWidth + 10 + 300)
        layout.width = layout.minimumWidth
        tryCompare(tile, "width", tile.implicitWidth)
    }

    function test_frameSlots() {
        const frame = createTemporaryObject(frameComponent, testCase)
        const body = findChild(frame, "body")
        const control = findChild(frame, "control")
        const top = () => body.mapToItem(frame, 0, 0).y
        for (const theme of ["graphite", "instrumental", "classic"]) {
            Settings.uiThemeId = theme
            const groupBox = Theme.frame === "groupbox"
            frame.detail = ""
            frame.withControls = false
            tryVerify(() => top() === Theme.titleHeight + Theme.pad, 5000, theme)
            frame.detail = "A name"
            tryVerify(() => top() === Theme.titleHeight + Theme.pad + (groupBox ? Theme.rowHeight : 0), 5000, theme)
            frame.withControls = true
            tryVerify(() => top() === Theme.titleHeight + Theme.pad + (groupBox ? Theme.controlHeight : 0), 5000, theme)
            tryVerify(() => {
                const at = control.mapToItem(frame, 0, 0)
                return at.y >= 0 && at.y + control.height <= top() && Math.abs(at.x + control.width - (400 - Theme.pad)) < 1
            }, 5000, theme)
        }
    }

    function test_headerRow() {
        const card = { frame: "card", titleHeight: 36, rowHeight: 24, controlHeight: 28, pad: 12 }
        const box = Object.assign({}, card, { frame: "groupbox", titleHeight: 16 })
        compare(LayoutTree.headerRow(card, true, true), { y: 0, height: 36, extra: 0 })
        compare(LayoutTree.headerRow(box, false, false), { y: 16, height: 0, extra: 0 })
        compare(LayoutTree.headerRow(box, true, false), { y: 16, height: 24, extra: 24 })
        compare(LayoutTree.headerRow(box, true, true), { y: 16, height: 28, extra: 28 })
        compare(LayoutTree.frameInsets(box, true, 24).top, 52)
        compare(LayoutTree.frameInsets(box, false, 24).top, 12)
    }

    function test_coreToggle() {
        const shown = showPanel("CpuCard")
        const cores = findChild(shown.panel, "cores")
        const toggle = findChild(shown.panel, "coreToggle")
        verify(!cores.graphs)
        verify(findChild(cores, "coreBars").visible)
        waitForRendering(shown.layout)
        mouseClick(toggle)
        verify(cores.graphs)
        verify(!findChild(cores, "coreBars").visible)
        Settings.uiThemeId = "classic"
        verify(findChild(shown.panel, "cores").graphs, "a theme keeps the choice")
        waitForRendering(shown.layout)
        mouseClick(toggle)
        verify(!cores.graphs)
    }

    function test_statListWithCoreBars() {
        const plain = showPanel("StatList", { stats: ["cpu.usage", "cpu.load"] })
        compare(findChild(plain.panel, "cores"), null)
        const both = showPanel("StatList", { stats: ["cpu.usage", "cpu.load"], coreBars: true })
        const bars = findChild(both.panel, "coreBars")
        const rows = findChild(both.panel, "statView")
        verify(bars && bars.visible)
        tryVerify(() => rows.mapToItem(both.panel, 0, 0).y >= bars.mapToItem(both.panel, 0, bars.height).y)
        compare(rows.rows.length, 2)
        verify(both.panel.implicitHeight > plain.panel.implicitHeight)
    }

    function test_statListWithoutData() {
        const shown = showPanel("StatList", { stats: [], emptyText: "nothing here" })
        const empty = findChild(shown.panel, "emptyState")
        verify(empty.visible)
        compare(findChild(empty, "message").text, "nothing here")
    }

    //? The note is in the middle of a stretched card. With a battery the
    //? content goes back to its own height at the top
    function test_noSensorsNoteIsCentred() {
        const shown = showPanel("TempCard")
        const card = shown.panel
        const view = findChild(card, "sensorView")
        if (!view.isEmpty)
            skip("this machine has sensors or a battery")
        const message = findChild(findChild(view, "noSensors"), "message")
        const battery = findChild(view, "battery")
        const top = () => view.mapToItem(card, 0, 0).y
        for (const theme of ["graphite", "instrumental", "classic"]) {
            Settings.uiThemeId = theme
            tryVerify(() => card.height > card.implicitHeight + 50, 5000, theme + " leaves spare height")
            const middle = () => (card.insets.top + card.height - card.insets.bottom) / 2
            tryVerify(() => Math.abs(message.mapToItem(card, 0, message.height / 2).y - middle()) <= 1, 5000,
                theme + " centres the note")

            const rows = battery.rows
            battery.rows = [{ label: "Charge", value: "50", unit: "%" }]
            verify(!view.isEmpty)
            tryVerify(() => Math.abs(view.height - view.implicitHeight) <= 1 && Math.abs(top() - card.insets.top) <= 1,
                5000, theme + " keeps a battery at the top")
            battery.rows = rows
            verify(view.isEmpty)
        }
    }

    function test_historyCaptions() {
        const shown = showPanel("History", { series: ["cpu"], captions: false })
        verify(!findChild(shown.panel, "historyCaption").visible)
        compare(shown.panel.traces.length, 1)
        compare(findChild(shown.panel, "coreBars"), null)
        compare(findChild(shown.panel, "memoryBar"), null)
        verify(findChild(shown.panel, "historyGraph").height >= Theme.historyMinHeight)
    }

    function test_historyExtras() {
        const cores = showPanel("History", { series: ["cpu"], coreBars: true })
        const bars = findChild(cores.panel, "coreBars")
        const graph = findChild(cores.panel, "historyGraph")
        tryVerify(() => bars.mapToItem(cores.panel, 0, 0).y >= graph.mapToItem(cores.panel, 0, graph.height).y)
        const memory = showPanel("History", { series: ["mem", "swap"], memoryBar: true })
        tryVerify(() => findChild(memory.panel, "memoryBar").visible, 20000)
        compare(findChild(memory.panel, "memoryBar").modelData.segments.length, 3)
    }

    //? What does not fit in a panel with two lines, one text per problem
    function historyProblems(shown) {
        const panel = shown.panel
        const problems = []
        const span = item => {
            const left = item.mapToItem(shown.host, 0, 0).x
            return { left: left, right: left + item.width }
        }
        const checkInside = (name, item) => {
            const at = span(item)
            if (!item.visible || item.width <= 0 || at.left < -0.5 || at.right > shown.host.width + 0.5)
                problems.push(name + " spans " + at.left + " to " + at.right + " of " + shown.host.width)
        }
        const caption = findChild(panel, "historyCaption")
        const texts = [["legend cpu", findChild(panel, "entry0")], ["legend mem", findChild(panel, "entry1")],
            ["caption", findChild(caption, "value0")]]
        checkInside("panel", panel)
        checkInside("graph", findChild(panel, "historyGraph"))
        checkInside("core bars", findChild(panel, "coreBars"))
        for (const [name, text] of texts) {
            checkInside(name, text)
            if (text.text === "" || text.width < text.implicitWidth)
                problems.push(name + " has " + text.width + " of " + text.implicitWidth + " for '" + text.text + "'")
        }
        for (const [name, text] of texts.slice(0, 2)) {
            if (span(text).right > span(caption).left + 0.5)
                problems.push(name + " runs into the caption")
        }
        return problems
    }

    //? A framed panel in half of a wide window, and at its least width in the
    //? README's layout. The layout's props arrive after the panel was built with
    //? its own, so one line with a stretched caption becomes two lines
    function test_historyWithSeveralLinesFits_data() {
        return [{ tag: "wide", width: 684, other: 320 }, { tag: "narrow", width: 320, other: 684 }]
    }

    function test_historyWithSeveralLinesFits(data) {
        const layout = createTemporaryObject(layoutComponent, testCase, { width: data.width,
            tree: Fixture.node({ source: "History", title: "Load", props: { series: ["cpu"], coreBars: true } }) })
        const host = findPanel(layout)
        const shown = { layout: layout, host: host, panel: host.panelItem }
        const settle = () => verify(waitForPolish(testCase.Window.window))
        settle()
        const detail = findChild(findChild(shown.panel, "historyCaption"), "detail")
        verify(detail.text !== "" && detail.width > 0, "one line has its name in the caption")

        shown.panel.series = ["cpu", "mem"]
        settle()
        compare(shown.panel.traces.length, 2)
        compare(historyProblems(shown), [])
        layout.width = data.other
        settle()
        compare(historyProblems(shown), [], "at " + data.other)
        layout.width = data.width
        settle()
        compare(historyProblems(shown), [], "back at " + data.width)
    }

    function test_ifaceTotals() {
        verify(!findChild(showPanel("IfaceList").panel, "netTotal").visible)
        const shown = showPanel("IfaceList", { arrangement: "stacked", totals: true })
        tryCompare(findChild(shown.panel, "netTotal"), "visible", Resources.net.count > 0)
    }

    function test_statusBarProps() {
        const shown = showPanel("StatusBar", { cells: ["proc.count", "cpu.usage"] })
        const bar = findChild(shown.panel, "statusBar")
        tryVerify(() => findChild(bar, "cell1") !== null)
        verify(findChild(findChild(bar, "cell1"), "text").text.startsWith("CPU Usage: "))
    }

    //? Text sizes no longer follow the window
    function test_performancePageKeepsItsType() {
        const shown = showPanel("WinTmPerformance")
        const label = () => findChild(findChild(shown.panel, "group-memory"), "title")
        shown.layout.width = 1300
        const size = label().font.pixelSize
        shown.layout.width = 400
        compare(label().font.pixelSize, size)
        const cpu = findChild(shown.panel, "cpuMeter")
        const mem = findChild(shown.panel, "memMeter")
        tryVerify(() => Math.abs(cpu.width - mem.width) < 1 && cpu.width <= 201)
    }

    //? A whole tick, from the processor to the interfaces. The first to end
    //? may have begun earlier
    function waitForTick() {
        verify(ticks.valid)
        const start = ticks.count
        tryVerify(() => ticks.count >= start + 2, 20000)
    }

    //? A reading counts when it arrives and when it is there already, and a
    //? slower one later leaves its peak
    function test_networkPeaks() {
        const model = createTemporaryObject(interfacesComponent, testCase)
        Resources.net.sourceModel = model
        compare(Resources.net.count, 1)
        compare(Peaks.peakOf(Resources.peaks, "net.down.test0"), 209715200)
        compare(Peaks.peakOf(Resources.peaks, "net.up.test0"), 157286400)
        Resources.peaks = {}
        Resources.observeNetwork()
        compare(Peaks.peakOf(Resources.peaks, "net.down.test0"), 209715200)
        model.setProperty(0, "downSpeed", 52428800)
        compare(Resources.net.rows[0].downSpeed, 52428800)
        compare(Peaks.peakOf(Resources.peaks, "net.down.test0"), 209715200)
    }

    function test_diskPeaks() {
        waitForTick()
        Resources.peaks = {}
        Resources.observeDisk()
        const rates = Peaks.diskRates(DiskMonitor.mounts)
        for (const name in rates)
            compare(Peaks.peakOf(Resources.peaks, name), Math.max(Peaks.floor, rates[name]), name)
    }

    //? A tick must not build charts and rows anew
    function test_ticksKeepItems() {
        const shown = showPanel("CpuCard")
        const graph = findChild(shown.panel, "historyGraph")
        const bars = findChild(shown.panel, "coreBars").item
        verify(graph && bars)
        waitForTick()
        compare(findChild(shown.panel, "historyGraph"), graph)
        compare(findChild(shown.panel, "coreBars").item, bars)
    }

    //? The shipped file at both ends of the width range
    function test_dashboardReflows() {
        tryVerify(() => Catalogue.layouts.some(entry => entry.name === "dashboard"))
        Settings.uiLayoutId = "dashboard"
        compare(PanelLayoutBackend.activeId, "dashboard")
        const layout = createTemporaryObject(layoutComponent, testCase, { width: 1400, height: 950, inset: 8 })
        const cards = () => ["coreToggle", "coreTemperatures"].map(name => findChild(layout, name))
        tryVerify(() => cards().every(item => item !== null))
        const left = () => cards().map(item => Math.floor(item.mapToItem(layout, 0, 0).x / 460))
        tryVerify(() => left()[0] === 0 && left()[1] === 2, 5000, "CPU in the first column, sensors in the third")
        verify(!hasFailure(layout))
        layout.width = 640
        layout.height = 900
        const scroller = findChild(layout, "layoutScroller")
        tryVerify(() => scroller.contentHeight > layout.height && scroller.contentWidth <= layout.width)
        tryVerify(() => layout.implicitWidth <= 640)
        Settings.uiLayoutId = "auto"
    }
}

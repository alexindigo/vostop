import QtQuick
import QtTest
import Vostop
import VostopTest
import Top
import "../../qml/logic/Menus.js" as Menus
import "../../qml/logic/Presets.js" as Presets

//? The three shipped layouts from their files, with the live panels: every
//? theme and scheme, wide and narrow, on every page
Item {
    id: scene
    width: 1400
    height: 950

    PanelLayout {
        id: layout
        width: 1400
        height: 950
        inset: 8
    }

    Component {
        id: windowComponent
        Main {}
    }

    //? The interfaces come after the processes in a tick, and with every tick
    SignalSpy {
        id: ticks
        target: NetIfacesModel
        signalName: "modelReset"
    }

    TestCase {
        id: testCase
        name: "Examples"
        when: windowShown

        readonly property int usualInterval: 1000
        //? Longer than any test run
        readonly property int heldInterval: 3600000
        readonly property string legacy: "{ \"source\": \"MemCard\" }\n"
        readonly property var themes: ["classic", "graphite", "instrumental"]
        readonly property var schemes: ["light", "dark"]
        readonly property var sizes: [[1400, 950], [640, 900]]

        function initTestCase() {
            verify(ticks.valid)
            Settings.pollIntervalMs = usualInterval
            tryVerify(() => Presets.shippedPresets().every(preset =>
                Catalogue.layouts.some(entry => entry.name === preset.layout)))
            tryVerify(() => ProcView.list("all").processCount > 1, 20000)
        }

        function init() {
            failOnWarning(/TypeError|ReferenceError|Unable to assign|[Bb]inding loop|recursive rearrange|no such|ignored/)
            PageState.selected = Object.create(null)
            ProcView.grouped = false
            ProcView.filter = ""
            ProcView.sortBy("cpu", true)
            ProcessModel.selectedPid = 0
            layout.width = 1400
            layout.height = 950
        }

        function cleanup() {
            Settings.uiLayoutId = "auto"
            Settings.uiThemeId = "instrumental"
            Settings.uiColorScheme = "system"
            Settings.pauseProcList = false
            Settings.pollIntervalMs = usualInterval
            ProcessModel.selectedPid = 0
            for (const category of [0, 1, 2])
                ProcView.setSectionCollapsed(category, false)
            ProcView.setSectionFilter(1, "")
        }

        //? The last cleanup returns to Automatic and starts loading its panels.
        //? Let that page finish before Quick Test tears down the engine.
        function cleanupTestCase() {
            settle()
        }

        function open(name) {
            Settings.uiLayoutId = name
            compare(PanelLayoutBackend.shownName, name)
            settle()
        }

        //? Every item below that is shown
        function visit(item, action) {
            for (let i = 0; i < item.children.length; ++i) {
                const child = item.children[i]
                if (child.visible) {
                    action(child)
                    visit(child, action)
                }
            }
        }

        function collect(accept) {
            const found = []
            visit(layout, item => {
                if (accept(item))
                    found.push(item)
            })
            return found
        }

        //? All panels of the current page are there
        function settle() {
            tryVerify(() => {
                const panels = collect(item => item.sourceName !== undefined && item.panelItem !== undefined)
                return panels.length > 0 && panels.every(panel => panel.panelItem !== null)
            }, 10000)
        }

        //? Layouts take up new sizes when they are polished. Until then every
        //? item still has the height of the theme or window size before
        function polish(context) {
            verify(waitForPolish(testCase.Window.window), context)
        }

        //? Pauses the process list and then holds the readings. The first tick
        //? to arrive may have begun before the pause. The pause alone keeps the
        //? processes, but one that exits still changes its state and section
        function holdProcesses() {
            wait(0)
            Settings.pauseProcList = true
            const start = ticks.count
            tryVerify(() => ticks.count >= start + 2, 20000, "a tick that began after the pause")
            Settings.pollIntervalMs = heldInterval
        }

        function failures() {
            return collect(item => item.objectName === "errorTile" || item.objectName === "layoutError").map(tile => tile.title + " " + tile.message)
        }

        //? Widgets that reach over the edge of the layout. What the table
        //? scrolls sideways is inside its widget
        function overflowing() {
            const wide = []
            visit(layout, item => {
                if (item.widget === undefined || item.modelData === undefined)
                    return
                const left = item.mapToItem(layout, 0, 0).x
                if (left < -0.5 || left + item.width > layout.width + 0.5)
                    wide.push(item.widget + " " + left + " + " + item.width)
            })
            return wide
        }

        //? Controls that got less than they need, or lie outside their owner
        function squeezed() {
            const tight = []
            visit(layout, item => {
                if (["Button", "Choice", "Toggle", "SpinBox"].includes(item.widget) && item.width < item.implicitWidth - 0.5)
                    tight.push(item.widget + " " + item.width + " of " + item.implicitWidth)
                if (item.isLayoutCell === true && item.height < item.minimumHeight - 1)
                    tight.push("cell " + (item.node?.source ?? item.kind) + " " + item.height + " of " + item.minimumHeight)
            })
            return tight
        }

        function checkFit(context) {
            const scroller = findChild(layout, "layoutScroller")
            tryVerify(() => layout.minimumWidth <= layout.width, 5000, context + ": least width " + layout.minimumWidth)
            tryVerify(() => overflowing().length === 0, 5000, context + ": " + overflowing())
            tryVerify(() => squeezed().length === 0, 5000, context + ": " + squeezed())
            compare(scroller.contentWidth, layout.width, context)
            compare(failures(), [], context)
        }

        function groupOf(name) {
            return { "task-manager": "tm", "activity-monitor": "am", dashboard: "" }[name]
        }

        function test_everyPairOnEveryPage_data() {
            return Presets.shippedPresets().map(preset => ({ tag: preset.layout }))
        }

        function test_everyPairOnEveryPage(data) {
            open(data.tag)
            const group = groupOf(data.tag)
            const count = Math.max(1, PageState.pages(group).length)
            for (let step = 0; step < count; ++step) {
                //? Starts with the page the layout chose
                if (step > 0)
                    AppActions.dispatch("page.select", { group: group, index: (PageState.currentIndex(group) + 1) % count })
                settle()
                for (const theme of themes) {
                    for (const scheme of schemes) {
                        Settings.uiThemeId = theme
                        Settings.uiColorScheme = scheme
                        for (const size of sizes) {
                            layout.width = size[0]
                            layout.height = size[1]
                            checkFit([data.tag, step, theme, scheme, size[0]].join(" "))
                        }
                    }
                }
            }
        }

        //? With a process selected its details take part as well
        function test_detailsFit_data() {
            return [{ tag: "task-manager", page: 1 }, { tag: "activity-monitor", page: 0 }, { tag: "dashboard", page: 0 }]
        }

        function test_detailsFit(data) {
            open(data.tag)
            AppActions.dispatch("page.select", { group: groupOf(data.tag), index: data.page })
            settle()
            ProcView.moveSelection("all", 1)
            tryVerify(() => findChild(layout, "niceBox")?.visible === true)
            for (const theme of themes) {
                Settings.uiThemeId = theme
                for (const size of sizes) {
                    layout.width = size[0]
                    layout.height = size[1]
                    checkFit([data.tag, theme, size[0]].join(" "))
                }
            }
        }

        function test_taskManagerStartsOnPerformance() {
            open("task-manager")
            compare(PageState.pages("tm").map(page => page.title), ["Applications", "Processes", "Performance"])
            compare(PageState.currentIndex("tm"), 2)
            verify(findChild(layout, "historyGraph") !== null)
            compare(findChild(layout, "processTable"), null)
            AppActions.dispatch("page.select", { group: "tm", index: 0 })
            //? Never seen with the panel's defaults instead of the layout's props
            tryVerify(() => findChild(layout, "processTable")?.visible === true)
            compare(findChild(layout, "processTable").parent.view, "apps")
            AppActions.dispatch("page.select", { group: "tm", index: 1 })
            tryVerify(() => {
                const table = findChild(layout, "processTable")
                return table?.visible === true && table.parent.view === "all"
            })
            Settings.uiThemeId = "classic"
            compare(PageState.currentIndex("tm"), 1)
        }

        function test_performanceColumnsAlign() {
            open("task-manager")
            for (const theme of themes) {
                Settings.uiThemeId = theme
                for (const size of sizes) {
                    layout.width = size[0]
                    layout.height = size[1]
                    const context = theme + " " + size[0]
                    polish(context)
                    const meters = cellsAt(["Meter"])
                    const histories = cellsAt(["History"])
                    compare(meters.length, 2)
                    compare(histories.length, 2)
                    compare(histories[0].x, histories[1].x, context)
                    for (let i = 0; i < 2; ++i)
                        compare(meters[i].y, histories[i].y, context)
                }
            }
        }

        function test_menusHaveKnownActions() {
            open("task-manager")
            const menus = findChild(layout, "menuBar").parent.menus
            compare(menus.map(menu => menu.title), ["File", "Options", "View"])
            compare(Menus.unknownActions(menus, AppActions), [])
        }

        function test_tableGetsTheRemainingHeight() {
            for (const theme of themes) {
                Settings.uiThemeId = theme
                open("activity-monitor")
                const table = () => findChild(layout, "processTable")
                polish(theme)
                tryVerify(() => table().height > layout.height / 3, 5000, theme)
                const high = table().height
                layout.height = 1150
                tryVerify(() => Math.abs(table().height - high - 200) <= 1, 5000, theme)
                layout.height = 950
            }
        }

        function cellsOf(sources) {
            return collect(item => item.isLayoutCell === true && sources.includes(item.node?.source))
        }

        function cellsAt(sources) {
            return cellsOf(sources).map(item => item.mapToItem(layout, 0, 0))
        }

        //? Top and bottom of an item in the layout
        function spanOf(item) {
            const top = item.mapToItem(layout, 0, 0).y
            return { top: top, bottom: top + item.height }
        }

        //? Whether tabs and controls are beside each other. Their heights
        //? differ, so their tops may as well
        function controlsShareLine() {
            const tabs = spanOf(cellsOf(["PageTabs"])[0])
            const toolbar = spanOf(cellsOf(["ProcessToolbar"])[0])
            return tabs.top < toolbar.bottom && toolbar.top < tabs.bottom
        }

        //? What is wrong with the height of the strip above the table, empty
        //? when it is just what heading, tabs and controls need
        function stripProblem(wide) {
            const strip = collect(item => item.isLayoutCell === true && item.flow === "grid")[0]
            const [heading, tabs, toolbar, table] = ["Heading", "PageTabs", "ProcessToolbar", "ProcessTable"]
                .map(source => cellsOf([source])[0])
            if (!strip || !heading || !tabs || !toolbar || !table)
                return "not all there"
            if (controlsShareLine() !== wide)
                return wide ? "wrapped" : "not wrapped"
            const upper = Math.ceil(Math.max(heading.implicitHeight, tabs.implicitHeight))
            const lower = Math.ceil(toolbar.implicitHeight)
            const needed = wide ? Math.max(upper, lower) : upper + strip.gap + lower
            if (upper <= 0 || lower <= 0 || Math.abs(strip.height - needed) > 1)
                return "strip " + strip.height + ", needs " + needed
            const edges = spanOf(strip)
            for (const cell of [heading, tabs, toolbar]) {
                const span = spanOf(cell)
                if (cell.height < cell.implicitHeight - 1 || span.top < edges.top - 1 || span.bottom > edges.bottom + 1)
                    return cell.node.source + " does not fit: " + JSON.stringify(span) + " in " + JSON.stringify(edges)
            }
            const space = spanOf(table).top - edges.bottom
            return Math.abs(space - layout.tree.gap) <= 1 ? "" : "space above the table " + space
        }

        //? The table gets all height that heading, tabs and controls do not need
        function test_controlStripKeepsItsNaturalHeight() {
            open("activity-monitor")
            for (const theme of themes) {
                Settings.uiThemeId = theme
                for (const size of sizes) {
                    layout.width = size[0]
                    layout.height = size[1]
                    const wide = size[0] === 1400
                    tryVerify(() => stripProblem(wide) === "", 5000, theme + " " + size[0] + ": " + stripProblem(wide))
                }
            }
        }

        function test_cardsAndSummaryWrap() {
            open("dashboard")
            const cards = ["CpuCard", "MemCard", "DiskCard", "NetCard", "GpuCard", "TempCard"]
            const columns = () => new Set(cellsAt(cards).map(at => Math.round(at.x))).size
            tryVerify(() => cellsAt(cards).length === 6 && columns() === 3)
            layout.width = 640
            tryVerify(() => columns() === 1)
            layout.width = 1400
            open("activity-monitor")
            const stats = () => cellsAt(["StatList"])
            tryVerify(() => controlsShareLine() && stats().length === 2, 5000, "one line of controls")
            layout.width = 640
            tryVerify(() => !controlsShareLine())
            tryVerify(() => stats()[0].y === stats()[1].y && stats()[0].y > cellsAt(["History"])[0].y,
                5000, "the chart above, the numbers side by side")
        }

        //? Heading, tabs and controls lie on one center line
        function test_headerIsAligned() {
            open("activity-monitor")
            for (const theme of themes) {
                Settings.uiThemeId = theme
                const center = name => {
                    const item = findChild(layout, name)
                    return item.mapToItem(layout, 0, item.height / 2).y
                }
                tryVerify(() => Math.abs(center("tab0") - center("toolbarEndTask")) <= 1, 5000, theme)
            }
        }

        function test_summaryPagesSort() {
            open("activity-monitor")
            const table = findChild(layout, "processTable").item
            AppActions.dispatch("page.select", { group: "am", index: 1 })
            compare(ProcView.sortKey, "memory")
            AppActions.dispatch("proc.sort", "name")
            AppActions.dispatch("page.select", { group: "am", index: 2 })
            compare(ProcView.sortKey, "name", "only CPU and Memory have a matching column")
            AppActions.dispatch("page.select", { group: "am", index: 0 })
            compare(ProcView.sortKey, "cpu")
            compare(findChild(layout, "processTable").item, table, "the table stays")
        }

        //? Row at the top of the list, by process or section
        function anchor(rows) {
            const item = rows.itemAt(1, rows.contentY + 1)
            return item ? item.objectName : ""
        }

        function test_themesKeepTheWholeState() {
            open("activity-monitor")
            AppActions.dispatch("page.select", { group: "am", index: 1 })
            settle()
            //? A fixed order and a fixed set of processes
            holdProcesses()
            ProcView.grouped = true
            ProcView.sortBy("pid", false)
            ProcView.setSectionCollapsed(0, true)
            ProcView.sortSection(2, "name", false)
            const table = findChild(layout, "processTable")
            const rows = findChild(table, "rows")
            tryVerify(() => rows.contentHeight > rows.height * 1.5)
            const keys = findChild(table, "keys")
            keys.forceActiveFocus()
            keyClick(Qt.Key_Down)
            const pid = ProcessModel.selectedPid
            verify(pid > 0)
            rows.contentY = Math.floor((rows.contentHeight - rows.height) / 2)
            waitForRendering(layout)
            const top = anchor(rows)
            verify(top !== "")
            const sections = JSON.stringify(ProcView.sections)
            const tree = PanelLayoutBackend.tree
            for (const theme of ["classic", "graphite", "instrumental", "classic"]) {
                for (const scheme of schemes) {
                    Settings.uiThemeId = theme
                    Settings.uiColorScheme = scheme
                    const context = theme + " " + scheme
                    waitForRendering(layout)
                    compare(findChild(layout, "processTable"), table, context)
                    compare(findChild(table, "rows"), rows, context)
                    compare(PageState.currentIndex("am"), 1, context)
                    compare(ProcessModel.selectedPid, pid, context)
                    verify(keys.activeFocus, context)
                    verify(ProcView.grouped, context)
                    compare(JSON.stringify(ProcView.sections), sections, context)
                    compare(PanelLayoutBackend.tree, tree, context)
                    tryVerify(() => anchor(rows) === top, 5000, context + ": " + anchor(rows) + ", was " + top)
                }
            }
        }

        //? The real window, not only what is in it
        function test_windowCanBeNarrow_data() {
            return Presets.shippedPresets().map(preset => ({ tag: preset.layout, theme: preset.theme }))
        }

        function test_windowCanBeNarrow(data) {
            Settings.uiThemeId = data.theme
            Settings.uiLayoutId = data.tag
            const window = createTemporaryObject(windowComponent, null, { width: 640, height: 900 })
            verify(window)
            for (let index = 0; index < Math.max(1, PageState.pages(groupOf(data.tag)).length); ++index) {
                AppActions.dispatch("page.select", { group: groupOf(data.tag), index: index })
                settle()
                tryVerify(() => layout.minimumWidth > 100 && Math.abs(window.minimumWidth - layout.minimumWidth) < 1,
                    10000, "page " + index)
                verify(window.minimumWidth <= 640, "page " + index + ": " + window.minimumWidth)
            }
            window.width = 640
            tryCompare(window, "width", 640)
        }

        function test_exitClosesTheWindow() {
            const window = createTemporaryObject(windowComponent, null)
            tryCompare(window, "visible", true)
            AppActions.dispatch("app.quit")
            tryCompare(window, "visible", false)
        }

        //? Choosing layouts and themes never touches the user's own file
        function test_ownLayoutFileStaysAsItIs() {
            verify(ConfigFiles.save("layout.json", legacy))
            tryCompare(PanelLayoutBackend, "shownName", "layout.json")
            for (const preset of Presets.shippedPresets()) {
                Presets.applyPreset(preset, Settings)
                compare(PanelLayoutBackend.shownName, preset.layout)
                compare(ConfigFiles.read("layout.json"), legacy)
            }
            Settings.uiLayoutId = "auto"
            compare(PanelLayoutBackend.shownName, "layout.json")
            compare(ConfigFiles.read("layout.json"), legacy)
            verify(ConfigFiles.remove("layout.json"))
            tryCompare(PanelLayoutBackend, "shownName", "dashboard")
        }
    }
}

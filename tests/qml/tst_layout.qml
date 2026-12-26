import QtQuick
import QtTest
import Vostop
import VostopTest
import "../../qml/logic/LayoutTree.js" as LayoutTree
import "../../qml/logic/PanelProps.js" as PanelProps
import "LayoutFixture.js" as Fixture

TestCase {
    id: testCase
    name: "PanelLayout"
    width: 800
    height: 700
    visible: true
    when: windowShown

    //? Content area with the inset taken off: 600 x 400
    Component {
        id: layoutComponent
        PanelLayout {
            width: 616
            height: 416
            inset: 8
        }
    }

    Component {
        id: windowComponent
        Main {}
    }

    Component {
        id: declaringComponent
        Item {
            property string label: "default"
            property int count: 7
            property bool flag: true
            property var anything: "default"
            readonly property int fixed: 1
        }
    }

    Item { id: plainItem }

    //? What a container of cells holds: cells, shown or not, and other items
    Item {
        id: mixedItems
        Item {
            readonly property bool isLayoutCell: true
            property bool takesSpace: true
        }
        Item {
            readonly property bool isLayoutCell: true
            property bool takesSpace: false
        }
        Item {
            readonly property bool isLayoutCell: false
            property bool takesSpace: true
        }
        Item { property bool takesSpace: true }
        Repeater { model: 0 }
    }

    function initTestCase() {
        verify(ConfigFiles.save("panels/Probe.qml", Fixture.probeSource))
        tryVerify(() => String(Catalogue.sourceUrl("panels", "Probe")) !== "")
    }

    function cleanup() {
        Settings.uiThemeId = "instrumental"
        Settings.uiLayoutId = "auto"
        if (ConfigFiles.read("layouts/window-test.json") !== "")
            ConfigFiles.remove("layouts/window-test.json")
    }

    function show(tree) {
        return createTemporaryObject(layoutComponent, testCase, { tree: tree })
    }

    function probe(layout, label) {
        tryVerify(() => findChild(layout, "probe-" + label) !== null)
        return findChild(layout, "probe-" + label)
    }

    //? Runs the checks while the shared Frame.qml is malformed. A failed check
    //? must not leave it broken for the tests after it
    function withBrokenFrame(frame, whileBroken) {
        const original = ConfigFiles.read("widgets/Frame.qml")
        verify(original !== "")
        ignoreWarning(/Frame\.qml/)
        try {
            verify(ConfigFiles.save("widgets/Frame.qml", "import QtQuick\nItem {\n"))
            tryVerify(() => frame.failed)
            whileBroken()
        } finally {
            verify(ConfigFiles.save("widgets/Frame.qml", original))
            compare(ConfigFiles.read("widgets/Frame.qml"), original)
            tryVerify(() => !frame.failed)
        }
    }

    //? Position and size inside the content area
    function box(layout, item) {
        const at = item.mapToItem(layout, 0, 0)
        const scroller = findChild(layout, "layoutScroller")
        return { x: at.x - layout.inset, y: at.y - layout.inset + scroller.contentY, width: item.width, height: item.height }
    }

    function test_cellSizing() {
        compare(LayoutTree.cellSizing({ grow: 2 }, "rows"), { fillWidth: true, fillHeight: true, width: 200, height: -1 })
        compare(LayoutTree.cellSizing({ grow: 0 }, "rows"), { fillWidth: false, fillHeight: true, width: -1, height: -1 })
        compare(LayoutTree.cellSizing({ grow: 2 }, "cols"), { fillWidth: true, fillHeight: true, width: -1, height: 200 })
        compare(LayoutTree.cellSizing({ grow: 0 }, "cols"), { fillWidth: true, fillHeight: false, width: -1, height: -1 })
        compare(LayoutTree.cellSizing({ grow: 0 }, "page"), { fillWidth: true, fillHeight: true, width: -1, height: -1 })
    }

    function test_gridColumns_data() {
        return [
            { tag: "exact fit", available: 620, cell: 200, gap: 10, most: 3, cells: 6, columns: 3 },
            { tag: "one pixel short", available: 619, cell: 200, gap: 10, most: 3, cells: 6, columns: 2 },
            { tag: "narrower than a cell", available: 50, cell: 200, gap: 10, most: 3, cells: 6, columns: 1 },
            { tag: "limited", available: 5000, cell: 200, gap: 10, most: 3, cells: 6, columns: 3 },
            { tag: "fewer cells", available: 5000, cell: 200, gap: 10, most: 3, cells: 2, columns: 2 },
            { tag: "no cells", available: 5000, cell: 200, gap: 10, most: 3, cells: 0, columns: 1 }
        ]
    }

    function test_gridColumns(data) {
        compare(LayoutTree.gridColumns(data.available, data.cell, data.gap, data.most, data.cells), data.columns)
    }

    function test_sizeSums() {
        compare(LayoutTree.stacked([10, 20, 30], 5), 70)
        compare(LayoutTree.stacked([], 5), 0)
        compare(LayoutTree.largest([10, 30, 20]), 30)
        compare(LayoutTree.largest([]), 0)
        compare(LayoutTree.gridCellWidth([]), 100)
        compare(LayoutTree.gridCellWidth([40, 220]), 220)
    }

    function test_nodeKinds() {
        compare(LayoutTree.nodeKind({ _invalid: true, source: "A" }), "error")
        compare(LayoutTree.nodeKind({ source: "A" }), "panel")
        compare(LayoutTree.nodeKind({ children: [] }), "children")
        compare(LayoutTree.nodeKind({ pages: [{}] }), "pages")
        compare(LayoutTree.nodeKind({ _empty: true }), "empty")
        compare(LayoutTree.nodeKind(undefined), "empty")
    }

    function test_cellsAmongOtherItems() {
        const items = Array.from(mixedItems.children)
        compare(items.map(item => LayoutTree.isCell(item)), [true, true, false, false, false])
        const shown = LayoutTree.shownCells(mixedItems.children)
        compare(shown.length, 1)
        compare(shown[0], items[0])
    }

    function test_insetsFollowTheTheme() {
        const style = { pad: 10, gap: 6, titleHeight: 30, controlHeight: 20, iconSize: 16, tabs: "raised" }
        compare(LayoutTree.frameInsets(style, true).top, 40)
        compare(LayoutTree.frameInsets(style, false).top, 10)
        compare(LayoutTree.iconSpace(style, ""), 0)
        compare(LayoutTree.iconSpace(style, "cpu"), 21)
        compare(LayoutTree.pageInsets(style, "none").top, 0)
        compare(LayoutTree.pageInsets(style, "top"), { left: 10, top: 30, right: 10, bottom: 10 })
        compare(LayoutTree.pageInsets(Object.assign({}, style, { tabs: "segmented" }), "top"),
            { left: 0, top: 26, right: 0, bottom: 0 })
    }

    function test_propsKeepFalseyValues() {
        const panel = createTemporaryObject(declaringComponent, testCase)
        const result = PanelProps.applyPanelProps(panel,
            { label: "", count: 0, flag: false, anything: null }, plainItem)
        compare(result.applied.length, 4)
        compare(result.ignored.length, 0)
        compare(panel.label, "")
        compare(panel.count, 0)
        compare(panel.flag, false)
        compare(panel.anything, null)
    }

    function test_propsOnlyReachDeclaredProperties() {
        const panel = createTemporaryObject(declaringComponent, testCase)
        const result = PanelProps.applyPanelProps(panel,
            { typo: 1, visible: false, width: 5, fixed: 2, label: "set" }, plainItem)
        compare(result.applied, ["label"])
        compare(result.ignored.map(entry => entry.name).sort(), ["fixed", "typo", "visible", "width"])
        compare(panel.visible, true)
        compare(panel.fixed, 1)
        compare(PanelProps.applyPanelProps(panel, undefined, plainItem).applied.length, 0)
    }

    function test_layoutSetsProps() {
        ignoreWarning(/layout props of Probe: ignored typo/)
        const layout = show(Fixture.probe("a", { count: 0, flag: false, typo: 3 }))
        const panel = probe(layout, "a")
        compare(panel.count, 0)
        compare(panel.flag, false)
    }

    function test_removedPropReturnsToDefault() {
        const layout = show(Fixture.probe("a", { count: 3 }))
        compare(probe(layout, "a").count, 3)
        layout.tree = Fixture.probe("b", {})
        compare(probe(layout, "b").count, 7)
    }

    function test_rowSharesTheWidth() {
        const layout = show(Fixture.box("rows", [Fixture.probe("a"), Fixture.probe("b", {}, { grow: 2 })], { gap: 10 }))
        const a = probe(layout, "a")
        const b = probe(layout, "b")
        tryVerify(() => Math.abs(a.width + b.width + 10 - 600) < 1)
        verify(b.width > a.width)
        compare(box(layout, a).x, 0)
        fuzzyCompare(box(layout, b).x, a.width + 10, 1)
        compare(a.height, 400)
        compare(b.height, 400)
    }

    function test_growZeroKeepsItsOwnSize() {
        const layout = show(Fixture.box("cols", [
            Fixture.probe("bar", { contentHeight: 40 }, { grow: 0 }), Fixture.probe("rest")], { gap: 10 }))
        const bar = probe(layout, "bar")
        const rest = probe(layout, "rest")
        tryCompare(bar, "height", 40)
        tryCompare(rest, "height", 350)
        compare(bar.width, 600)
        compare(box(layout, rest).y, 50)
    }

    function test_cellsWithoutGrowStayTogether() {
        const layout = show(Fixture.box("cols", [
            Fixture.probe("a", { contentHeight: 40 }, { grow: 0 }),
            Fixture.probe("b", { contentHeight: 30 }, { grow: 0 })], { gap: 10 }))
        const a = probe(layout, "a")
        const b = probe(layout, "b")
        tryCompare(b, "height", 30)
        tryVerify(() => box(layout, a).y === 0 && box(layout, b).y === 50)
    }

    function test_hiddenPanelGivesItsPlace() {
        const layout = show(Fixture.box("cols", [
            Fixture.probe("main"),
            Fixture.box("rows", [Fixture.probe("detail", { contentHeight: 60 })], { grow: 0 })], { gap: 10 }))
        const main = probe(layout, "main")
        const detail = probe(layout, "detail")
        tryVerify(() => main.height < 400)
        detail.takesSpace = false
        tryCompare(main, "height", 400)
        detail.takesSpace = true
        tryVerify(() => main.height < 400)
    }

    function test_gridReflowsWithEqualColumns() {
        const cells = [Fixture.probe("a", { minimumWidth: 180 }), Fixture.probe("b", { minimumWidth: 120 }),
            Fixture.probe("c"), Fixture.probe("d")]
        const layout = show(Fixture.box("grid", cells, { gap: 10, maxColumns: 3 }))
        const items = ["a", "b", "c", "d"].map(label => probe(layout, label))
        const columns = () => new Set(items.map(item => Math.round(box(layout, item).x))).size
        const equal = () => items.every(item => Math.abs(item.width - items[0].width) <= 1)
        tryVerify(() => columns() === 3 && equal())
        layout.width = 416
        tryVerify(() => columns() === 2 && equal())
        layout.width = 316
        tryVerify(() => columns() === 1 && equal())
        compare(items[0].width, 300)
        layout.width = 616
        tryVerify(() => columns() === 3)
        compare(items[0], probe(layout, "a"), "reflow keeps the panels")
        compare(layout.implicitWidth, 180 + 16)
    }

    function test_onlyWhatDoesNotFitScrolls() {
        const layout = show(Fixture.box("cols", [
            Fixture.probe("a", { contentHeight: 150 }), Fixture.probe("b", {}, { minHeight: 200 })], { gap: 10 }))
        const scroller = findChild(layout, "layoutScroller")
        const a = probe(layout, "a")
        tryVerify(() => a.height >= 150)
        compare(scroller.contentHeight, layout.height)
        verify(!scroller.interactive)
        const width = a.width

        layout.height = 216
        tryCompare(scroller, "contentHeight", 150 + 10 + 200 + 16)
        verify(scroller.interactive)
        tryCompare(a, "height", 150)
        tryCompare(probe(layout, "b"), "height", 200)
        compare(a.width, width, "the scroll bar takes no width")
        const bar = findChild(layout, "layoutScrollBar")
        verify(bar.width <= layout.inset)
        tryVerify(() => bar.visible && bar.contentItem.opacity > 0, 5000, "overflow is visible before scrolling")

        scroller.contentY = scroller.contentHeight - scroller.height
        layout.height = 416
        tryCompare(scroller, "contentY", 0)
        tryCompare(bar, "visible", false)
    }

    function test_nestedMinimumsReachTheWindow() {
        const layout = show(Fixture.box("cols", [Fixture.box("rows", [
            Fixture.probe("a", { minimumWidth: 250 }), Fixture.probe("b", {}, { minWidth: 300 })], { gap: 10 })]))
        probe(layout, "a")
        tryCompare(layout, "implicitWidth", 250 + 10 + 300 + 16)
    }

    //? What a cell would like must not keep the window wide, but a cell that
    //? keeps its own size cannot give way
    function test_minimumWidthIsNotThePreferredOne() {
        const layout = show(Fixture.box("cols", [
            Fixture.probe("a", { contentWidth: 900, minimumWidth: 200 }, { grow: 0 }),
            Fixture.box("rows", [Fixture.probe("b", { contentWidth: 120 }, { grow: 0 }),
                Fixture.probe("c", { contentWidth: 700, minimumWidth: 150 })], { gap: 10 })]))
        const last = probe(layout, "c")
        tryCompare(layout, "minimumWidth", 120 + 10 + 150 + 16)
        //? The bottom row can set the minimum before the wide panel
        //? above it has loaded and the grid has its preferred width.
        tryCompare(layout, "implicitWidth", 900 + 16)
        layout.width = layout.minimumWidth
        tryCompare(last, "width", 150)
        compare(probe(layout, "a").width, 280)
        compare(probe(layout, "b").width, 120)
    }

    function test_revealedY_data() {
        return [
            { tag: "in view", y: 50, view: 100, content: 400, top: 60, height: 30, result: 50 },
            { tag: "below", y: 0, view: 100, content: 400, top: 150, height: 30, result: 80 },
            { tag: "above", y: 200, view: 100, content: 400, top: 150, height: 30, result: 150 },
            { tag: "higher than the view", y: 0, view: 100, content: 400, top: 150, height: 200, result: 150 },
            { tag: "at the end", y: 0, view: 100, content: 160, top: 150, height: 200, result: 60 },
            { tag: "nothing to scroll", y: 0, view: 100, content: 80, top: 10, height: 20, result: 0 }
        ]
    }

    function test_revealedY(data) {
        compare(LayoutTree.revealedY(data.y, data.view, data.content, data.top, data.height), data.result)
    }

    //? The panel with the keyboard comes into view as a whole. Of one that is
    //? higher than the view, the item with the keyboard counts
    function test_focusRevealsThePanel() {
        const layout = show(Fixture.box("cols", [
            Fixture.probe("top", { contentHeight: 300 }, { grow: 0 }),
            Fixture.box("rows", [Fixture.probe("low", { contentHeight: 200 })], { grow: 0 }),
            Fixture.probe("tall", { contentHeight: 900 }, { grow: 0 })]))
        const scroller = findChild(layout, "layoutScroller")
        const low = probe(layout, "low")
        const tall = probe(layout, "tall")
        tryCompare(scroller, "contentHeight", 300 + 200 + 900 + 16)

        low.forceActiveFocus()
        verify(low.activeFocus)
        const area = layout.focusArea()
        verify(LayoutTree.isCell(area))
        compare(area.node.props.label, "low", "the panel, not the row around it")
        layout.revealFocus()
        compare(scroller.contentY, 8 + 300 + 200 - layout.height)

        //? The selected panel can grow when a delayed reply fills another line.
        low.contentHeight = 240
        tryCompare(scroller, "contentY", 8 + 300 + 240 - layout.height)
        compare(low.mapToItem(layout, 0, low.height).y, layout.height)

        tall.forceActiveFocus()
        compare(layout.focusArea(), tall)
        low.contentHeight = 260
        tryCompare(low, "height", 260)
        verify(waitForPolish(testCase.Window.window))
        compare(scroller.contentY, 8 + 300 + 240 - layout.height, "the previous panel no longer owns the scroll")

        testCase.forceActiveFocus()
        compare(layout.focusArea(), null, "the keyboard is elsewhere")
    }

    //? The arrangement of the built-in tree, with panels that declare nothing
    function test_defaultArrangementKeepsItsMinimum() {
        const row = labels => Fixture.box("rows", labels.map(label => Fixture.probe(label)), { gap: 8 })
        const layout = show(Fixture.box("cols", [row(["a", "b", "c"]), row(["d", "e", "f"]),
            Fixture.probe("g", {}, { grow: 2, minHeight: 320 })], { gap: 8 }))
        probe(layout, "g")
        tryCompare(layout, "implicitWidth", 316 + 16)
        compare(layout.implicitHeight, 536 + 16)
    }

    function test_errorsStayVisible() {
        const layout = show(Fixture.box("cols", [
            Fixture.node({ _invalid: true, _error: "node says no" }),
            Fixture.node({ source: "NoSuchPanel", grow: 0 }),
            Fixture.probe("ok")]))
        probe(layout, "ok")
        const invalid = findChild(layout, "layoutError")
        compare(invalid.message, "node says no")
        verify(invalid.height >= invalid.implicitHeight)
        tryVerify(() => {
            const tiles = [findChild(layout, "errorTile")]
            return tiles[0] && tiles[0].visible && tiles[0].height >= 80 && tiles[0].width === 600
        })
    }

    function test_fixedPanelReservesItsTitle() {
        const layout = show(Fixture.box("rows", [
            Fixture.probe("meter", { contentWidth: 80 }, { grow: 0, title: "Mem Usage" }),
            Fixture.probe("chart")]))
        probe(layout, "meter")
        const title = findChild(findChild(layout, "frame"), "title")
        for (const theme of ["classic", "graphite", "instrumental"]) {
            Settings.uiThemeId = theme
            verify(waitForPolish(testCase.Window.window))
            verify(!title.truncated && title.width >= title.implicitWidth, theme)
            verify(probe(layout, "chart").width > 400, theme)
        }
    }

    function test_framedPanelInEveryTheme() {
        const layout = show(Fixture.probe("a", { contentHeight: 50 }, { title: "Memory", icon: "memory" }))
        const panel = probe(layout, "a")
        const frame = findChild(layout, "frame")
        for (const theme of ["classic", "graphite", "instrumental"]) {
            Settings.uiThemeId = theme
            const insets = LayoutTree.frameInsets(Theme.tokens, true)
            tryVerify(() => box(layout, panel).x === insets.left && box(layout, panel).y === insets.top)
            //? The frame moves its content at once, the column in it sizes the
            //? panel at the next polish
            tryCompare(panel, "width", 600 - insets.left - insets.right)
            tryCompare(panel, "height", 400 - insets.top - insets.bottom)
            compare(probe(layout, "a"), panel, "a theme keeps the panel")
            const title = findChild(frame, "title")
            compare(title.text, "Memory")
            const at = title.mapToItem(frame, 0, 0)
            verify(at.y >= 0 && at.y + title.height <= insets.top, "the title stays above the content")
        }
    }

    function test_brokenFrameShowsItsError() {
        const layout = show(Fixture.probe("a", {}, { title: "Memory" }))
        const panel = probe(layout, "a")
        const frame = findChild(layout, "frame")
        withBrokenFrame(frame, () => verify(!panel.visible))
        tryVerify(() => !frame.failed && panel.visible)
        compare(probe(layout, "a"), panel)
    }

    //? Where the content alone is lower than the error, the error gets its height
    function test_brokenCompactFrameHasRoomForItsError() {
        Settings.uiThemeId = "classic"
        const layout = show(Fixture.box("cols", [
            Fixture.probe("a", { contentHeight: 10 }, { title: "Memory", grow: 0 }), Fixture.probe("rest")]))
        const panel = probe(layout, "a")
        const rest = probe(layout, "rest")
        const frame = findChild(layout, "frame")
        const insets = LayoutTree.frameInsets(Theme.tokens, true)
        const compact = 10 + insets.top + insets.bottom
        tryCompare(frame, "height", compact)
        const tile = findChild(frame, "errorTile")
        verify(compact < tile.implicitHeight)
        withBrokenFrame(frame, () => {
            tryCompare(tile, "height", tile.implicitHeight)
            tryCompare(rest, "height", 400 - tile.implicitHeight)
            verify(tile.visible && !panel.visible)
        })
        tryVerify(() => !frame.failed && panel.visible)
        tryCompare(frame, "height", compact)
    }

    function test_windowHoldsLayoutAndFooter_data() {
        return [
            { tag: "empty layout", node: { children: [] }, layoutWidth: 16 },
            { tag: "wide layout", node: { children: [], minWidth: 500 }, layoutWidth: 516 }
        ]
    }

    //? At its least width the real window still shows the way to the settings
    function test_windowHoldsLayoutAndFooter(data) {
        verify(ConfigFiles.save("layouts/window-test.json", JSON.stringify(data.node)))
        tryVerify(() => Catalogue.layouts.some(entry => entry.name === "window-test"))
        Settings.uiLayoutId = "window-test"
        tryCompare(PanelLayoutBackend, "shownName", "window-test")
        const window = createTemporaryObject(windowComponent, null)
        verify(window)
        const footer = window.footer
        const button = findChild(footer, "settingsButton")
        const label = findChild(footer, "problemLabel")
        verify(button && label)
        const least = Math.ceil(Math.max(data.layoutWidth, 8 + 8 + button.implicitWidth + 8))
        tryCompare(window, "minimumWidth", least)
        window.width = window.minimumWidth
        tryCompare(window, "width", least)
        tryCompare(footer, "width", least)

        //? A problem to tell about does not make the window wider
        Settings.uiThemeId = "future-x"
        tryVerify(() => label.text !== "")
        verify(waitForPolish(window))
        compare(window.minimumWidth, least)
        verify(button.width >= button.implicitWidth)
        verify(button.x >= label.x + label.width + footer.spacing - 0.5)
        verify(button.x + button.width <= footer.width - 8 + 0.5)
        verify(findChild(window, "preferences").width > 0)
    }

    function test_headingPanel() {
        const layout = show(Fixture.box("cols", [Fixture.node({ source: "Heading", grow: 0,
            props: { title: "System Monitor", subtitle: "" } }), Fixture.probe("a")]))
        const rest = probe(layout, "a")
        tryVerify(() => rest.height > 300 && rest.height < 400)
        const single = rest.height
        layout.tree = Fixture.box("cols", [Fixture.node({ source: "Heading", grow: 0,
            props: { title: "System Monitor", subtitle: "All processes" } }), Fixture.probe("b")])
        const below = probe(layout, "b")
        tryVerify(() => below.height > 300 && below.height < single)
    }
}

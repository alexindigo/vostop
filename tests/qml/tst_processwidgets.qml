import QtQuick
import QtTest
import Vostop
import "../../qml/logic/ProcText.js" as ProcText
import "ProcessFixture.js" as Fixture

//? The process table and the controls on their own data
TestCase {
    id: testCase
    name: "ProcessWidgets"
    width: 1400
    height: 700
    visible: true
    when: windowShown

    property var intents: []
    property var categories: []

    Component {
        id: hostComponent
        WidgetHost {
            dispatch: (intent, payload) => testCase.intents.push([intent, payload])
        }
    }

    Component {
        id: modelComponent
        ListModel {}
    }

    Component {
        id: controlsComponent
        Row {
            property int category: -1
            objectName: "controls-" + category
            onCategoryChanged: testCase.categories.push(category)
            TextInput {
                objectName: "typed"
                width: 80
                height: 20
            }
        }
    }

    Component {
        id: windowComponent
        Window {
            width: 320
            height: 240
            visible: true
            WidgetHost {
                objectName: "windowHost"
                width: 200
                height: 28
                widget: "Choice"
            }
        }
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Unable to assign|[Bb]inding loop/)
        intents = []
        categories = []
    }

    function cleanup() {
        Settings.uiThemeId = "instrumental"
        Settings.uiColorScheme = "system"
    }

    //? Two sections with `count` processes each
    function groupedModel(count) {
        const model = createTemporaryObject(modelComponent, testCase)
        for (const category of [0, 1]) {
            model.append(Fixture.heading(category))
            for (let i = 1; i <= count; ++i)
                model.append(Fixture.process(category * 1000 + i, category))
        }
        return model
    }

    function rowOf(model, pid) {
        for (let row = 0; row < model.count; ++row) {
            if (!model.get(row).isHeader && model.get(row).pid === pid)
                return row
        }
        return -1
    }

    function tableData(model, changes) {
        const second = model.count / 2
        return Object.assign({
            rows: model, columns: ProcText.columns([], false), cellText: ProcText.cellText, sortKey: "cpu", sortDescending: true,
            selectedPid: 0, rowOf: pid => rowOf(model, pid), sectionControls: controlsComponent, message: "",
            sections: [{ category: 0, title: "Apps", row: 0, collapsed: false }, { category: 1, title: "Background", row: second, collapsed: false }]
        }, changes)
    }

    function showTable(model, changes, width) {
        const host = createTemporaryObject(hostComponent, testCase, {
            widget: "ProcessTable", width: width ?? 1300, height: 400, modelData: tableData(model, changes) })
        verify(host.item)
        waitForRendering(host)
        return host
    }

    function forEachTheme(check) {
        for (const theme of ["classic", "graphite", "instrumental"]) {
            for (const scheme of ["light", "dark"]) {
                Settings.uiThemeId = theme
                Settings.uiColorScheme = scheme
                check(theme + " " + scheme)
            }
        }
    }

    function show(widget, modelData) {
        const host = createTemporaryObject(hostComponent, testCase, { widget: widget, modelData: modelData })
        verify(host.item, widget)
        host.width = host.implicitWidth
        host.height = host.implicitHeight
        waitForRendering(host)
        return host
    }

    function test_previewStandsAlone() {
        const host = createTemporaryObject(hostComponent, testCase, { widget: "ProcessTable", width: 600, height: 300,
            modelData: { rows: null, columns: [], sections: [] } })
        const table = host.item
        for (const widget of [table, show("Choice", {}).item]) {
            for (const token of Object.keys(widget.previewStyle()))
                verify(token in Theme.tokens, token)
        }
        table.modelData = table.previewData()
        tryVerify(() => findChild(table, "process-4182") !== null)
        verify(findChild(table, "heading-1") !== null)
    }

    function test_headerAndCellsShareTheirEdges() {
        const host = showTable(groupedModel(3))
        forEachTheme(theme => {
            tryVerify(() => findChild(host, "process-1") !== null, 5000, theme)
            const row = findChild(host, "process-1")
            for (const column of ProcText.columns([], false)) {
                const title = findChild(host, "title-" + column.id)
                const cell = findChild(row, "cell-" + column.id)
                compare(cell.mapToItem(host, 0, 0).x, title.mapToItem(host, 0, 0).x, theme + " " + column.id)
                compare(cell.width, title.width, theme + " " + column.id)
            }
            verify(!host.item.overflows, theme)
        })
    }

    function test_spareWidthGoesToText() {
        const host = showTable(groupedModel(3), {}, 1300)
        const widthOf = id => findChild(host, "title-" + id).width
        const pid = widthOf("pid")
        const name = widthOf("name")
        const user = widthOf("user")
        compare(host.item.tableWidth, Math.floor(findChild(host, "sideways").width))
        host.width = 1000
        compare(widthOf("pid"), pid)
        verify(widthOf("name") < name && widthOf("user") < user)
    }

    function test_fitWidths() {
        const table = showTable(groupedModel(1)).item
        const columns = [{ grow: 3 }, {}, { grow: 1 }]
        compare(table.fitWidths([100, 50, 60], columns, 311), [176, 50, 85])
        compare(table.fitWidths([100, 50, 60], columns, 200), [100, 50, 60])
        compare(table.fitWidths([100], [{}], 200), [100])
    }

    //? Nothing is cut in a narrow window: the table scrolls, header and rows
    //? together, and the headings stay
    function test_narrowTableScrollsSideways() {
        const host = showTable(groupedModel(3), {}, 360)
        const sideways = findChild(host, "sideways")
        verify(host.item.overflows)
        verify(sideways.contentWidth > sideways.width)
        const ppid = findChild(host, "title-ppid")
        ppid.forceActiveFocus()
        const right = ppid.mapToItem(host, ppid.width, 0).x
        verify(right <= sideways.width + 2, "a column with the focus comes into view")
        const cell = findChild(findChild(host, "process-1"), "cell-ppid")
        compare(cell.mapToItem(host, 0, 0).x, ppid.mapToItem(host, 0, 0).x)
        verify(findChild(host, "heading-0").mapToItem(host, 0, 0).x >= 0)
        for (const column of ProcText.columns([], false)) {
            const text = findChild(findChild(host, "title-" + column.id), "text")
            verify(!text.truncated, column.id)
        }
    }

    //? A table too narrow for its columns, sorted by the number after the name
    function showCutTable(changes) {
        const model = groupedModel(1)
        model.setProperty(1, "ppid", 4194304)
        const columns = ProcText.columns(["name", "ppid", "memory", "read", "write"], false)
            .map(column => column.id === "ppid" ? Object.assign({}, column, changes) : column)
        return showTable(model, { columns: columns, sortKey: "ppid" }, 160)
    }

    //? What a title takes with its sort mark, measured on the title itself
    function titleRoom(host) {
        return host.item.cellPadding + Math.ceil(findChild(findChild(host, "title-ppid"), "text").implicitWidth)
            + host.item.glyphSize + 4
    }

    //? Leaves `visible` pixels of the column inside one edge of the view
    function cutColumn(host, cell, edge, visible) {
        const view = findChild(host, "sideways")
        view.contentX = 0
        host.width += cell.x + visible - view.width
        compare(view.width, cell.x + visible)
        if (edge === "left")
            view.contentX = cell.x + cell.width - visible
        verify(host.item.overflows)
    }

    function test_partialNumberNeverLooksLikeAnotherPid() {
        //? A short label, so there is room for the title but not for the number
        const host = showCutTable({ label: "ID", sample: "0000000000" })
        const view = findChild(host, "sideways")
        const cell = findChild(findChild(host, "process-1"), "cell-ppid")
        const value = findChild(cell, "text")
        const partial = titleRoom(host) + 1
        for (const edge of ["right", "left"]) {
            cutColumn(host, cell, edge, partial)
            tryCompare(value, "truncated", true, undefined, edge + ": a cut number must be marked")
            verify(value.visible, edge)
            compare(value.elide, edge === "left" ? Text.ElideLeft : Text.ElideRight)
            verify(value.mapToItem(view, 0, 0).x >= 0, edge)
            verify(value.mapToItem(view, value.width, 0).x <= view.width, edge)
            cutColumn(host, cell, edge, cell.width)
            tryCompare(value, "truncated", false, undefined, edge + ": whole again")
            compare(value.text, "4194304")
        }
    }

    function test_cutColumnShowsNumbersOnlyWithTheirTitle() {
        forEachTheme(theme => {
            const host = showCutTable({})
            const view = findChild(host, "sideways")
            const title = findChild(host, "title-ppid")
            const label = findChild(title, "text")
            const mark = findChild(title, "sortMark")
            const cell = findChild(findChild(host, "process-1"), "cell-ppid")
            const value = findChild(cell, "text")
            const padding = host.item.cellPadding
            const enough = titleRoom(host)
            for (const edge of ["right", "left"]) {
                for (const visible of [cell.width, enough + 1, enough - 2, padding + 7, 1]) {
                    const where = [theme, edge, visible].join(" ")
                    cutColumn(host, cell, edge, visible)
                    const shown = visible >= enough
                    compare(label.visible, shown, where + " title")
                    compare(mark.visible, shown, where + " sort mark")
                    compare(value.visible, shown, where + " number")
                    if (!shown)
                        continue
                    const end = value.mapToItem(view, value.width, 0).x
                    compare(mark.mapToItem(view, mark.width, 0).x, end, where + " shared edge")
                    verify(!label.truncated, where + " whole title")
                    verify(label.mapToItem(view, 0, 0).x >= 0, where)
                    verify(end <= view.width, where)
                    if (visible === cell.width || edge === "left")
                        compare(value.x + value.width, cell.width - padding, where + " natural place")
                }
            }
        })
    }

    function test_keysOnlyWithTheListFocused() {
        const host = showTable(groupedModel(3), { selectedPid: 1 })
        findChild(host, "typed").forceActiveFocus()
        for (const key of [Qt.Key_Up, Qt.Key_Down, Qt.Key_Slash, Qt.Key_K])
            keyClick(key)
        compare(intents, [], "typing in a heading")
        compare(findChild(host, "typed").text, "/k")
        findChild(host, "title-cpu").forceActiveFocus()
        for (const key of [Qt.Key_Up, Qt.Key_Down, Qt.Key_Slash, Qt.Key_K])
            keyClick(key)
        compare(intents, [], "a column title")
        host.focusContent()
        findChild(host, "keys").forceActiveFocus()
        keyClick(Qt.Key_Up)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Slash)
        keyClick(Qt.Key_K)
        keyClick(Qt.Key_K, Qt.ControlModifier)
        compare(intents, [["move", -1], ["move", 1], ["search", undefined], ["endTask", undefined]])
    }

    function test_clicksChooseAndTakeTheFocus() {
        const host = showTable(groupedModel(3))
        mouseClick(findChild(host, "process-2"))
        compare(intents, [["select", Fixture.identity(2)]])
        verify(findChild(host, "keys").activeFocus)
        mouseClick(findChild(host, "title-memory"))
        compare(intents[1], ["sort", "memory"])
        findChild(host, "title-user").forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(intents[2], ["sort", "user"])
        const toggle = findChild(findChild(host, "heading-1"), "toggle")
        mouseClick(toggle)
        compare(intents[3], ["section.toggle", 1])
        toggle.forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(intents[4], ["section.toggle", 1])
        compare(intents.length, 5)
    }

    //? The row under the pointer can become another process while it is down
    function test_clickMeansThePressedProcess() {
        const model = groupedModel(3)
        const host = showTable(model)
        const row = findChild(host, "process-2")
        mousePress(row)
        model.setProperty(2, "pid", 99)
        model.setProperty(2, "identity", Fixture.identity(99))
        mouseRelease(row)
        compare(intents, [["select", Fixture.identity(2)]])
    }

    //? A new process can get the id of the one that was pressed
    function test_clickIsNotForANewProcessWithTheSameId() {
        const model = groupedModel(3)
        const host = showTable(model)
        const row = findChild(host, "process-2")
        mousePress(row)
        model.setProperty(2, "identity", "2:999")
        mouseRelease(row)
        compare(intents, [["select", Fixture.identity(2)]])
        row.Accessible.pressAction()
        compare(intents[1], ["select", "2:999"])
    }

    function test_headingStaysInViewAndIsPushed() {
        const host = showTable(groupedModel(40))
        const list = findChild(host, "rows")
        const first = findChild(host, "heading-0")
        const second = findChild(host, "heading-1")
        compare(first.y, 0)
        verify(second.y >= list.height)
        list.contentY = 300
        tryCompare(first, "y", 0)
        list.positionViewAtIndex(41, ListView.Beginning)
        list.contentY -= 10
        tryCompare(second, "y", 10)
        compare(first.y, 10 - first.height)
        list.positionViewAtEnd()
        tryCompare(second, "y", 0)
        compare(first.y, -first.height)
    }

    function test_stickyY() {
        const table = showTable(groupedModel(1)).item
        compare(table.stickyY(50, Number.MAX_VALUE, 30, 400), 50)
        compare(table.stickyY(-50, 200, 30, 400), 0)
        compare(table.stickyY(-50, 20, 30, 400), -10)
        compare(table.stickyY(-Number.MAX_VALUE, -Number.MAX_VALUE, 30, 400), -30)
        compare(table.stickyY(Number.MAX_VALUE, Number.MAX_VALUE, 30, 400), 400)
    }

    function test_typingSurvivesChanges() {
        const model = groupedModel(40)
        const host = showTable(model)
        const typed = findChild(findChild(host, "heading-0"), "typed")
        typed.forceActiveFocus()
        keyClick(Qt.Key_A)
        model.remove(1, 30)
        host.modelData = tableData(model, { sections: [{ category: 0, title: "Apps (10)", row: 0, collapsed: false },
            { category: 1, title: "Background", row: 11, collapsed: false }] })
        Settings.uiThemeId = "classic"
        findChild(host, "rows").positionViewAtEnd()
        waitForRendering(host)
        verify(typed.activeFocus)
        keyClick(Qt.Key_B)
        compare(typed.text, "ab")
    }

    //? A collector tick may replace the tail before the first layout.
    //? Those new rows must not become the starting viewport.
    function test_firstTickKeepsTheTop() {
        const model = createTemporaryObject(modelComponent, testCase)
        for (let i = 1; i <= 100; ++i)
            model.append(Fixture.process(i, 0))
        const host = createTemporaryObject(hostComponent, testCase, {
            widget: "ProcessTable", width: 0, height: 0, modelData: tableData(model, { sections: [], columns: [] }) })
        const list = findChild(host, "rows")
        host.modelData = tableData(model, { sections: [] })
        host.width = 1300
        host.height = 400
        model.remove(90, 10)
        for (let i = 101; i <= 110; ++i)
            model.append(Fixture.process(i, 0))
        waitForRendering(host)
        tryCompare(list, "count", 100)
        tryVerify(() => list.indexAt(1, list.contentY + 1) === 0)
    }

    function test_changesKeepRowsAndPlace() {
        const model = groupedModel(40)
        const host = showTable(model)
        const list = findChild(host, "rows")
        list.positionViewAtIndex(20, ListView.Beginning)
        waitForRendering(host)
        const row = findChild(host, "process-22")
        const place = list.contentY
        model.setProperty(22, "cpuPct", 55)
        host.modelData = tableData(model, { selectedPid: 22 })
        compare(findChild(host, "process-22"), row)
        compare(findChild(findChild(row, "cell-cpu"), "text").text, "55.0")
        verify(row.selected)
        compare(list.contentY, place)
        for (const theme of ["classic", "graphite", "instrumental"]) {
            Settings.uiThemeId = theme
            tryVerify(() => list.indexAt(1, list.contentY + 1) === 20, 5000, theme)
        }
        Settings.uiColorScheme = "light"
        compare(list.indexAt(1, list.contentY + 1), 20)
    }

    function test_keyboardRevealsTheSelection() {
        const model = groupedModel(40)
        const host = showTable(model)
        const list = findChild(host, "rows")
        host.dispatch = (intent, payload) => host.modelData = tableData(model, { selectedPid: 1030 })
        findChild(host, "keys").forceActiveFocus()
        keyClick(Qt.Key_Down)
        const row = () => findChild(host, "process-1030")
        tryVerify(() => row() !== null && row().y >= list.contentY && row().y + row().height <= list.contentY + list.height + 0.5)
        host.dispatch = (intent, payload) => host.modelData = tableData(model, { selectedPid: 1002 })
        keyClick(Qt.Key_Up)
        const upper = findChild(host, "process-1002")
        verify(upper.y - list.contentY >= findChild(host, "heading-1").height - 0.5, "not behind the heading")
    }

    function test_revealKeepsClearOfTheHeading() {
        const model = groupedModel(40)
        const host = showTable(model)
        const table = host.item
        const list = findChild(host, "rows")
        verify(table.isHeading(0) && table.isHeading(41))
        verify(!table.isHeading(1) && !table.isHeading(42))
        list.positionViewAtEnd()
        table.reveal(42)
        fuzzyCompare(list.itemAtIndex(42).y - list.contentY, table.sectionHeight, 0.5)
        list.positionViewAtEnd()
        table.reveal(41)
        fuzzyCompare(list.itemAtIndex(41).y, list.contentY, 0.5, "a heading needs no room for itself")
        host.modelData = tableData(model, { sections: [] })
        verify(!table.isHeading(41))
        list.positionViewAtEnd()
        table.reveal(42)
        fuzzyCompare(list.itemAtIndex(42).y, list.contentY, 0.5, "a flat list has no heading at the top")
    }

    //? The same controls follow another category and never see a missing one
    function test_sectionControlsFollowTheirCategory() {
        const model = groupedModel(3)
        const host = showTable(model)
        const controls = findChild(findChild(host, "heading-0"), "sectionControls").item
        compare(controls.category, 0)
        compare(findChild(findChild(host, "heading-1"), "sectionControls").item.category, 1)
        const typed = findChild(controls, "typed")
        typed.forceActiveFocus()
        keyClick(Qt.Key_A)
        host.modelData = tableData(model, { sections: [{ category: 2, title: "System", row: 0, collapsed: false },
            { category: 1, title: "Background", row: 4, collapsed: false }] })
        compare(findChild(findChild(host, "heading-2"), "sectionControls").item, controls)
        compare(controls.category, 2)
        verify(typed.activeFocus)
        keyClick(Qt.Key_B)
        compare(typed.text, "ab")
        compare(intents, [])
        categories = []
        host.modelData = tableData(model, { sections: [] })
        waitForRendering(host)
        compare(categories, [], "removed sections change no category")
    }

    function test_messageShowsBelowTheHeadings() {
        const host = showTable(groupedModel(0), { message: "no matching processes" })
        const message = findChild(host, "message")
        verify(message.visible)
        const heading = findChild(host, "heading-1")
        verify(message.mapToItem(host, 0, 0).y >= heading.mapToItem(host, 0, heading.height).y)
    }

    function test_heatSteps() {
        const table = showTable(groupedModel(1)).item
        compare(table.heatColor(0.9), "transparent")
        compare(table.heatColor(1), Theme.tokens.heat1)
        compare(table.heatColor(5), Theme.tokens.heat2)
        compare(table.heatColor(10), Theme.tokens.heat3)
    }

    //? -- Controls ---------------------------------------------------------

    function test_textField() {
        const host = show("TextField", { text: "ab", placeholder: "Search" })
        const input = findChild(host, "input")
        compare(input.text, "ab")
        host.focusContent()
        verify(input.activeFocus)
        verify(!findChild(host, "placeholder").visible)
        input.cursorPosition = 1
        keyClick(Qt.Key_X)
        compare(intents, [["edit", "axb"]])
        host.modelData = { text: "axb", placeholder: "Search" }
        compare(input.cursorPosition, 2, "the same text leaves the cursor alone")
        keyClick(Qt.Key_Return)
        compare(intents[1], ["commit", "axb"])
        host.modelData = { text: "other", placeholder: "Search" }
        compare(input.text, "other")
        intents = []
        mouseClick(findChild(host, "clearMark"))
        compare(intents, [["edit", ""], ["commit", ""]])
        verify(findChild(host, "placeholder").visible)
        verify(input.activeFocus)
    }

    function test_inlineChoice() {
        const options = [{ id: "grouped", label: "Grouped" }, { id: "details", label: "Details" }]
        const host = show("Choice", { options: options, current: "grouped", presentation: "inline" })
        for (const theme of ["classic", "instrumental"]) {
            Settings.uiThemeId = theme
            host.width = host.implicitWidth
            intents = []
            waitForRendering(host)
            mouseClick(findChild(host, "option0"))
            compare(intents, [], "the current one is no choice")
            mouseClick(findChild(host, "option1"))
            compare(intents, [["choose", "details"]], theme)
        }
        host.focusContent()
        intents = []
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Right)
        compare(intents, [["choose", "details"]])
    }

    //? Screen readers may press or toggle a radio button. Both choose it, and
    //? neither turns the chosen one off
    function test_inlineChoiceActions_data() {
        return [{ tag: "press", action: "pressAction" }, { tag: "toggle", action: "toggleAction" }]
    }

    function test_inlineChoiceActions(data) {
        const options = [{ id: "grouped", label: "Grouped" }, { id: "details", label: "Details" }]
        const host = show("Choice", { options: options, current: "grouped", presentation: "inline" })
        const act = index => findChild(host, "option" + index).Accessible[data.action]()
        act(0)
        compare(intents, [], "the current one is no choice")
        act(1)
        compare(intents, [["choose", "details"]])
        host.modelData = { options: options, current: "details", presentation: "inline" }
        verify(findChild(host, "option1").Accessible.checked)
        act(1)
        compare(intents.length, 1)
        act(0)
        compare(intents[1], ["choose", "grouped"])
    }

    function test_menuChoice() {
        const options = [{ id: "cpu", label: "CPU %" }, { id: "name", label: "Name" }]
        const host = show("Choice", { options: options, current: "name", presentation: "menu" })
        const box = findChild(host, "menu")
        compare(box.currentIndex, 1)
        compare(box.displayText, "Name")
        host.focusContent()
        keyClick(Qt.Key_Space)
        tryCompare(box.popup, "opened", true)
        keyClick(Qt.Key_Up)
        keyClick(Qt.Key_Return)
        compare(intents, [["choose", "cpu"]])
        tryCompare(box.popup, "visible", false)
        host.modelData = { options: [{ id: "cpu", label: "CPU %, ascending" }, options[1]], current: "cpu", presentation: "menu" }
        compare(box.currentIndex, 0)
        compare(box.displayText, "CPU %, ascending")
        host.modelData = { options: options, current: "name", presentation: "menu" }
        compare(box.currentIndex, 1, "other labels keep the option")
    }

    function test_menuLimit() {
        const choice = show("Choice", { options: [], current: "", presentation: "menu" }).item
        compare(choice.menuLimit(300), 284)
        compare(choice.menuLimit(0), 464, "no window")
    }

    //? As tall as its options, but never taller than the window
    function test_menuFitsTheWindow() {
        const window = createTemporaryObject(windowComponent, testCase)
        const host = findChild(window.contentItem, "windowHost")
        const optionsOf = count => Array.from({ length: count }, (_, i) => ({ id: "o" + i, label: "Option " + i }))
        host.modelData = { options: optionsOf(2), current: "o0", presentation: "menu" }
        const popup = findChild(host, "menu").popup
        popup.open()
        tryCompare(popup, "opened", true)
        tryVerify(() => popup.contentItem.implicitHeight > 0 && popup.height === popup.contentItem.implicitHeight + 2)
        verify(popup.height < window.height - 16)
        host.modelData = { options: optionsOf(200), current: "o0", presentation: "menu" }
        tryVerify(() => popup.height === window.height - 16)
        const before = window.height
        window.height = before + 60
        tryVerify(() => window.height !== before && popup.height === window.height - 16)
    }

    function test_toggle() {
        const host = show("Toggle", { text: "Hide", checked: false })
        mouseClick(host)
        host.modelData = { text: "Hide", checked: true }
        host.focusContent()
        keyClick(Qt.Key_Space)
        compare(intents, [["toggle", true], ["toggle", false]])
    }

    function test_spinBox() {
        const host = show("SpinBox", { label: "Nice", value: 18, from: -20, to: 19 })
        const input = findChild(host, "input")
        mouseClick(findChild(host, "up"))
        compare(intents, [["change", 19]])
        host.modelData = { label: "Nice", value: 19, from: -20, to: 19 }
        compare(input.text, "19")
        mouseClick(findChild(host, "up"))
        compare(intents.length, 1, "not beyond the range")
        host.focusContent()
        input.selectAll()
        keyClick(Qt.Key_Minus)
        compare(intents.length, 1, "not a number yet")
        keyClick(Qt.Key_5)
        compare(intents[1], ["change", -5])
        keyClick(Qt.Key_Down)
        compare(intents[2], ["change", 18])
    }

    function test_spinBoxReadsNumbers_data() {
        return [
            { tag: "plain", text: "12", locale: "C", number: 12 },
            { tag: "negative", text: "-5", locale: "en_US", number: -5 },
            { tag: "Arabic digits", text: "\u0661\u0662", locale: "ar_EG", number: 12 },
            { tag: "C digits elsewhere", text: "12", locale: "ar_EG", number: 12 },
            { tag: "digits of another locale", text: "\u0661", locale: "en_US", number: NaN },
            { tag: "word", text: "abc", locale: "en_US", number: NaN },
            { tag: "sign only", text: "-", locale: "en_US", number: NaN },
            { tag: "nothing", text: "", locale: "en_US", number: NaN }
        ]
    }

    function test_spinBoxReadsNumbers(data) {
        const item = show("SpinBox", { label: "Nice", value: 0, from: -20, to: 19 }).item
        compare(item.numberIn(data.text, data.locale), data.number)
    }

    function test_spinBoxTakesLocalDigits() {
        const host = show("SpinBox", { label: "Nice", value: 0, from: -20, to: 19 })
        const input = findChild(host, "input")
        input.validator.locale = "ar_EG"
        input.text = "\u0661"
        verify(input.acceptableInput)
        host.item.readTyped()
        compare(intents, [["change", 1]])
        input.text = "7"
        verify(input.acceptableInput, "C digits work in every locale")
        host.item.readTyped()
        compare(intents[1], ["change", 7])
        input.text = "\u0669\u0669"
        verify(!input.acceptableInput, "99 is beyond the range")
        host.item.readTyped()
        compare(intents.length, 2)
    }

    function test_spinBoxChangesToWholeNumbersOnly() {
        const item = show("SpinBox", { label: "Nice", value: 0, from: -20, to: 19 }).item
        for (const number of [NaN, 1.5, Infinity, -Infinity, undefined, "3"])
            item.change(number)
        compare(intents, [])
        item.change(40)
        compare(intents, [["change", 19]])
    }

    function test_detailShowsOnlyWhatThereIs() {
        const host = show("ProcessDetail", { title: "make, PID 1", facts: "", files: "", notice: "", message: "Failed", failed: true })
        verify(findChild(host, "title").visible)
        for (const line of ["facts", "files", "notice"]) {
            verify(!findChild(host, line).visible, line)
            verify(findChild(host, line).Accessible.ignored, line)
        }
        compare(String(findChild(host, "message").color), String(Theme.dangerText))
        compare(findChild(host, "message").Accessible.name, "Failed")
        host.modelData = { title: "make, PID 1", files: "Open files: none" }
        const files = findChild(host, "files")
        verify(!files.Accessible.ignored)
        compare(files.Accessible.name, "Open files: none")
    }
}

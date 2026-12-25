import QtQuick
import QtTest
import Vostop
import "../../qml/logic/Menus.js" as Menus
import "../../qml/logic/Toolbar.js" as Toolbar

//? Menu content against the named actions, the menu widget, and the panel
TestCase {
    id: testCase
    name: "Menus"
    width: 700
    height: 500
    visible: true
    when: windowShown

    property var intents: []

    readonly property var sample: [
        { title: "File", items: [{ text: "One" }, { text: "Two", enabled: true }] },
        { title: "View", items: [{ text: "Off", enabled: false }, { text: "Marked", enabled: true, checked: true },
            { text: "Open", enabled: true, checked: false }] }]

    Component {
        id: hostComponent
        WidgetHost {
            widget: "MenuBar"
            width: 400
            height: 30
            dispatch: (intent, payload) => testCase.intents.push([intent, payload])
        }
    }

    Component {
        id: viewComponent
        MenuBarView {
            width: 400
            height: 30
        }
    }

    Component {
        id: toolbarComponent
        ProcessToolbarView { width: 600 }
    }

    //? Something that can be clicked, below the open menu
    Component {
        id: belowComponent
        Item {
            id: below
            property int presses: 0
            property int taps: 0
            anchors.fill: parent

            TapHandler {
                id: belowTap
                acceptedButtons: Qt.AllButtons
                onPressedChanged: {
                    if (belowTap.pressed)
                        ++below.presses
                }
                onTapped: ++below.taps
            }
        }
    }

    SignalSpy {
        id: quitSpy
        target: AppActions
        signalName: "quitRequested"
    }
    SignalSpy {
        id: settingsSpy
        target: AppActions
        signalName: "settingsRequested"
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Unable to assign|[Bb]inding loop/)
        intents = []
        quitSpy.clear()
        settingsSpy.clear()
    }

    function cleanup() {
        Settings.uiThemeId = "instrumental"
        Settings.procFilterKernel = false
        ProcView.grouped = false
    }

    function showBar() {
        const host = createTemporaryObject(hostComponent, testCase, { modelData: { menus: sample } })
        verify(host.item)
        waitForRendering(host)
        return host
    }

    function popupOf(host) {
        return findChild(host.item, "menuPopup")
    }

    //? The entries get their places at the next polish, before the menu is
    //? first drawn. Until then new ones lie on top of each other
    function openByMouse(host, index) {
        const popup = popupOf(host)
        mouseClick(findChild(host, "menu" + index))
        tryCompare(popup, "opened", true)
        verify(waitForPolish(testCase.Window.window))
        return popup
    }

    function test_resolveMenus() {
        const actions = {
            supports: name => ["go", "flip", "wait"].includes(name),
            isPossible: name => ["go", "flip"].includes(name),
            mark: (name, argument) => name === "flip" ? argument === "a" : undefined
        }
        const menus = [{ title: "M", items: [{ text: "Go", action: "go" }, { text: "A", action: "flip", arg: "a" },
            { text: "B", action: "flip", arg: "b" }, { text: "Wait", action: "wait" }, { action: "typo" }] }, {}]
        compare(Menus.resolveMenus(menus, actions), [{ title: "M", items: [{ text: "Go", enabled: true },
            { text: "A", enabled: true, checked: true }, { text: "B", enabled: true, checked: false },
            { text: "Wait", enabled: false }, { text: "typo", enabled: false }] }, { title: "", items: [] }])
        compare(Menus.unknownActions(menus, actions), ["typo"])
        compare(Menus.resolveMenus(undefined, actions), [])
        compare(Menus.itemAt(menus, { menu: 0, item: 1 }).arg, "a")
        compare(Menus.itemAt(menus, { menu: 1, item: 0 }), null)
        compare(Menus.itemAt(menus, { menu: 7, item: 0 }), null)
        compare(Menus.itemAt(undefined, undefined), null)
    }

    function test_actionMarks() {
        ProcView.grouped = true
        compare(AppActions.mark("proc.view", "grouped"), true)
        compare(AppActions.mark("proc.view", "details"), false)
        compare(AppActions.mark("app.quit"), undefined)
        compare(AppActions.mark("toString"), undefined)
        verify(AppActions.isPossible("app.quit"))
        verify(!AppActions.isPossible("toString"))
        verify(!AppActions.isPossible(undefined))
    }

    function test_nextEntry() {
        const bar = showBar().item
        const entries = sample[1].items
        compare(bar.nextEntry(entries, -1, 1), 1)
        compare(bar.nextEntry(entries, -1, -1), 2)
        compare(bar.nextEntry(entries, 2, 1), 1, "around the end, past the one that is off")
        compare(bar.nextEntry(entries, 1, -1), 2)
        compare(bar.nextEntry([{ enabled: false }], -1, 1), -1)
        compare(bar.nextEntry([], -1, 1), -1)
    }

    function test_mouse() {
        const host = showBar()
        const popup = openByMouse(host, 1)
        const off = findChild(popup.contentItem, "entry0")
        verify(findChild(findChild(popup.contentItem, "entry1"), "mark").visible)
        verify(!findChild(findChild(popup.contentItem, "entry2"), "mark").visible)
        const placed = [0, 1, 2].map(index => findChild(popup.contentItem, "entry" + index).y)
        verify(placed[0] < placed[1] && placed[1] < placed[2], "each entry has its own place")
        mouseClick(off)
        compare(intents, [])
        verify(popup.visible, "an entry that is off does nothing")
        mouseClick(findChild(popup.contentItem, "entry2"))
        tryCompare(popup, "visible", false)
        compare(intents, [["choose", { menu: 1, item: 2 }]])
        openByMouse(host, 0)
        mouseClick(findChild(host, "menu0"))
        tryCompare(popup, "visible", false)
        compare(intents.length, 1)
    }

    //? What screen readers get for each entry, also after it is turned on or off
    function test_entriesReportWhetherTheyWork() {
        const host = showBar()
        const popup = openByMouse(host, 1)
        const control = index => findChild(findChild(popup.contentItem, "entry" + index), "control")
        for (const index of [0, 1, 2]) {
            verify(control(index), "entry " + index)
            compare(control(index).Accessible.role, Accessible.MenuItem)
            compare(control(index).Accessible.name, sample[1].items[index].text)
            compare(control(index).enabled, index !== 0, "entry " + index)
        }
        compare(control(0).Accessible.checkable, false)
        compare(control(1).Accessible.checkable, true)
        compare(control(1).Accessible.checked, true)
        compare(control(2).Accessible.checked, false)
        control(0).Accessible.pressAction()
        compare(intents, [])
        verify(popup.visible, "an entry that is off does nothing")

        const off = control(0)
        host.modelData = { menus: [sample[0], { title: "View", items: [{ text: "Off", enabled: true },
            { text: "Marked", enabled: false, checked: true }, { text: "Open" }] }] }
        compare(control(0), off, "the same entry")
        compare([0, 1, 2].map(index => control(index).enabled), [true, false, true])
        control(0).Accessible.pressAction()
        tryCompare(popup, "visible", false)
        compare(intents, [["choose", { menu: 1, item: 0 }]])
    }

    function test_menuKeepsItsClicks_data() {
        return [
            { tag: "entry", entry: 2, button: Qt.LeftButton, chosen: [["choose", { menu: 1, item: 2 }]] },
            { tag: "entry that is off", entry: 0, button: Qt.LeftButton, chosen: [] },
            { tag: "edge", entry: -1, button: Qt.LeftButton, chosen: [] },
            { tag: "entry, right button", entry: 2, button: Qt.RightButton, chosen: [] }
        ]
    }

    function test_menuKeepsItsClicks(data) {
        const below = createTemporaryObject(belowComponent, testCase)
        const host = showBar()
        const popup = openByMouse(host, 1)
        const item = data.entry < 0 ? popup.background : findChild(popup.contentItem, "entry" + data.entry)
        const x = item.width / 2
        const y = data.entry < 0 ? 1 : item.height / 2
        const place = item.mapToItem(below, x, y)
        below.presses = 0
        below.taps = 0

        mouseClick(item, x, y, data.button)
        tryCompare(popup, "visible", data.chosen.length === 0)
        compare(intents, data.chosen)
        compare(below.presses, 0, "the press stays in the menu")
        compare(below.taps, 0, "the click stays in the menu")

        popup.close()
        tryCompare(popup, "visible", false)
        mouseClick(below, place.x, place.y, data.button)
        compare(below.taps, 1, "the same place can be clicked without the menu")
    }

    function test_pressOutsideCloses() {
        const host = showBar()
        const popup = openByMouse(host, 1)
        mouseClick(testCase, testCase.width - 20, testCase.height - 20)
        tryCompare(popup, "visible", false)
        compare(intents, [])
    }

    function test_pointingSwitchesMenus() {
        const host = showBar()
        const popup = openByMouse(host, 1)
        mouseMove(findChild(host, "menu0"))
        tryCompare(host.item, "current", 0)
        verify(popup.visible)
        verify(waitForPolish(testCase.Window.window))
        mouseClick(findChild(popup.contentItem, "entry1"))
        tryCompare(popup, "visible", false)
        compare(intents, [["choose", { menu: 0, item: 1 }]])
    }

    function test_keyboard() {
        const host = showBar()
        const popup = popupOf(host)
        host.focusContent()
        verify(findChild(findChild(host, "menu0"), "focusFrame").visible)
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Down)
        tryCompare(popup, "opened", true)
        compare(host.item.highlighted, 1, "the first entry that can be chosen")
        keyClick(Qt.Key_Left)
        compare(host.item.current, 0)
        verify(popup.visible)
        keyClick(Qt.Key_Escape)
        tryCompare(popup, "visible", false)
        compare(intents, [])
        tryVerify(() => host.item.activeFocus, 5000, "the bar has the keyboard again")
        keyClick(Qt.Key_Return)
        tryCompare(popup, "opened", true)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        tryCompare(popup, "visible", false)
        compare(intents, [["choose", { menu: 0, item: 1 }]])
    }

    function test_openMenuSurvivesData() {
        const host = showBar()
        const popup = openByMouse(host, 1)
        const entry = findChild(popup.contentItem, "entry1")
        const title = findChild(host, "menu1")
        for (const theme of ["classic", "graphite", "instrumental"]) {
            Settings.uiThemeId = theme
            host.modelData = { menus: JSON.parse(JSON.stringify(sample)) }
            verify(popup.visible, theme)
            compare(findChild(popup.contentItem, "entry1"), entry)
            compare(findChild(host, "menu1"), title)
            verify(popup.width >= entry.width && entry.width > 0)
        }
        host.modelData = { menus: [sample[0]] }
        verify(!popup.visible, "its menu is gone")
    }

    function test_panelRunsActions() {
        ignoreWarning(/menu bar: no such action: no\.such/)
        const view = createTemporaryObject(viewComponent, testCase, { menus: [{ title: "All", items: [
            { text: "Settings", action: "app.preferences" }, { text: "Exit", action: "app.quit" },
            { text: "Kernel", action: "proc.hideKernel" }, { text: "Details", action: "proc.view", arg: "details" },
            { text: "Typo", action: "no.such" }] }] })
        const shown = index => findChild(view, "menuBar").modelData.menus[0].items[index]
        const choose = index => view.forward("choose", { menu: 0, item: index })
        choose(0)
        compare(settingsSpy.count, 1)
        choose(1)
        compare(quitSpy.count, 1)
        compare(shown(2).checked, false)
        choose(2)
        verify(Settings.procFilterKernel)
        compare(shown(2).checked, true)
        ProcView.grouped = true
        compare(shown(3).checked, false)
        choose(3)
        verify(!ProcView.grouped)
        compare(shown(3).checked, true)
        verify(!shown(4).enabled)
        choose(4)
        choose(9)
    }

    function test_toolbarPresentation_data() {
        return [
            { tag: "name only", entry: "view", presentation: "inline" },
            { tag: "inline", entry: { item: "view", presentation: "inline" }, presentation: "inline" },
            { tag: "menu", entry: { item: "view", presentation: "menu" }, presentation: "menu" }
        ]
    }

    function test_toolbarPresentation(data) {
        const toolbar = createTemporaryObject(toolbarComponent, testCase, { items: ["pause", data.entry, "filter"] })
        const view = findChild(toolbar, "processView")
        verify(view)
        verify(findChild(toolbar, "pause"))
        verify(findChild(toolbar, "processFilter"))
        compare(view.modelData.presentation, data.presentation)
        compare(findChild(view, "menu") !== null, data.presentation === "menu")
    }

    //? The menu is still the same one, with the keyboard, after it was used
    function test_toolbarMenuKeepsTheKeyboard() {
        ProcView.grouped = false
        const toolbar = createTemporaryObject(toolbarComponent, testCase,
            { items: [{ item: "view", presentation: "menu" }, "filter"] })
        const view = findChild(toolbar, "processView")
        const menu = findChild(view, "menu")
        view.focusContent()
        verify(view.item.activeFocus)
        keyClick(Qt.Key_Space)
        tryCompare(menu.popup, "opened", true)
        keyClick(Qt.Key_Up)
        keyClick(Qt.Key_Return)
        tryCompare(ProcView, "grouped", true)
        tryCompare(menu.popup, "visible", false)
        compare(findChild(toolbar, "processView"), view)
        compare(findChild(view, "menu"), menu)
        compare(view.modelData.presentation, "menu")
        compare(menu.displayText, "Grouped")
        tryVerify(() => view.item.activeFocus)

        toolbar.items = ["view", "filter"]
        tryVerify(() => findChild(toolbar, "processView")?.modelData.presentation === "inline")
    }

    function test_fieldWidth_data() {
        return [
            { tag: "natural", available: 900, others: [100, 80], width: 200 },
            { tag: "what is left", available: 350, others: [100, 80], width: 150 },
            { tag: "own line", available: 300, others: [100, 80], width: 200 },
            { tag: "narrow", available: 150, others: [100, 80], width: 150 },
            { tag: "alone", available: 400, others: [], width: 200 },
            { tag: "never less", available: 50, others: [], width: 120 }
        ]
    }

    function test_fieldWidth(data) {
        compare(Toolbar.fieldWidth(data.available, data.others, 10), data.width)
    }

    function test_fixedWidths() {
        compare(Toolbar.fixedWidths([{ hasFixedWidth: true, implicitWidth: 40 }, { implicitWidth: 7 },
            { hasFixedWidth: false, implicitWidth: 9 }]), [40])
    }
}

import QtQuick
import QtTest
import Vostop
import VostopTest
import "../../qml/logic/Pages.js" as Pages
import "LayoutFixture.js" as Fixture

TestCase {
    id: testCase
    name: "Pages"
    width: 800
    height: 600
    visible: true
    when: windowShown

    Component {
        id: layoutComponent
        PanelLayout {
            width: 600
            height: 400
        }
    }

    Component {
        id: tabsComponent
        WidgetHost {
            width: 400
            height: 30
            widget: "PageTabs"
        }
    }

    SignalSpy {
        id: settingsSpy
        target: AppActions
        signalName: "settingsRequested"
    }

    SignalSpy {
        id: selectedSpy
        target: PageState
        signalName: "selectedChanged"
    }

    function initTestCase() {
        verify(ConfigFiles.save("panels/Probe.qml", Fixture.probeSource))
        tryVerify(() => String(Catalogue.sourceUrl("panels", "Probe")) !== "")
    }

    function init() {
        PageState.selected = Object.create(null)
        settingsSpy.clear()
        selectedSpy.clear()
    }

    function cleanup() {
        Settings.uiLayoutId = "auto"
        Settings.uiThemeId = "instrumental"
    }

    function page(title, child, onSelect) {
        const entry = { title: title, child: child }
        if (onSelect !== undefined)
            entry.onSelect = onSelect
        return entry
    }

    function pagesNode(group, bar, pages) {
        return Fixture.node({ group: group, bar: bar, pages: pages })
    }

    function twoPages(group, bar) {
        return pagesNode(group, bar, [page("One", Fixture.probe(group + "1")), page("Two", Fixture.probe(group + "2"))])
    }

    function show(tree) {
        return createTemporaryObject(layoutComponent, testCase, { tree: tree })
    }

    function probe(layout, label) {
        tryVerify(() => findChild(layout, "probe-" + label) !== null)
        return findChild(layout, "probe-" + label)
    }

    function test_collectGroups() {
        const inner = pagesNode("inner", "top", [page("X", Fixture.node({ _empty: true }))])
        const groups = Pages.collectGroups(Fixture.box("cols", [
            pagesNode("a", "top", [page("One", inner, { action: "app.preferences" })]),
            pagesNode("a", "none", [page("Other", Fixture.probe("p"))])]))
        compare(Object.keys(groups).sort(), ["a", "inner"])
        compare(groups.a, { pages: [{ title: "One", icon: "", onSelect: { action: "app.preferences" } }], initialIndex: 0 })
        compare(Object.keys(Pages.collectGroups(undefined)), [])
    }

    //? Any text is a group name, also what every object inherits
    function test_groupNamesAreNotInherited_data() {
        return ["constructor", "toString", "__proto__"].map(name => ({ tag: name }))
    }

    function test_groupNamesAreNotInherited(data) {
        const group = data.tag
        compare(Pages.collectGroups(undefined)[group], undefined)
        compare(Object.keys(Pages.collectGroups(twoPages(group, "top"))), [group])

        const layout = show(Fixture.box("rows", [startOnSecond(group, "top"), twoPages("g", "top")]))
        probe(layout, group + "2")
        compare(PageState.pages(group).length, 2)
        compare(PageState.currentIndex(group), 1)
        AppActions.dispatch("page.select", { group: "g", index: 1 })
        compare(PageState.currentIndex(group), 1, "after copying the selections")
        AppActions.dispatch("page.select", { group: group, index: 0 })
        compare(PageState.currentIndex(group), 0)
        compare(PageState.currentIndex("g"), 1)
        probe(layout, group + "1")
    }

    function test_withSelection() {
        const before = Pages.withSelection(Object.create(null), "g", 1)
        const after = Pages.withSelection(before, "h", 2)
        compare(Object.keys(before), ["g"], "the original stays as it was")
        compare(Object.keys(after).sort(), ["g", "h"])
        compare(after.g, 1)
        compare(after.h, 2)
        compare(after["constructor"], undefined)
    }

    function test_hasPage() {
        const groups = Pages.collectGroups(twoPages("g", "top"))
        verify(Pages.hasPage(groups, "g", 0))
        verify(Pages.hasPage(groups, "g", 1))
        for (const index of [-1, 2, 0.5, NaN, Infinity, "1", "length", true, null, undefined, [1], {}])
            verify(!Pages.hasPage(groups, "g", index), "index " + index)
        for (const group of ["nobody", "constructor", "", 1, null, undefined, ["g"], {}])
            verify(!Pages.hasPage(groups, group, 0), "group " + group)
    }

    function test_clampIndex() {
        compare(Pages.clampIndex(undefined, 3), 0)
        compare(Pages.clampIndex(5, 3), 2)
        compare(Pages.clampIndex(-1, 3), 0)
        compare(Pages.clampIndex(0, 0), 0)
    }

    function test_shownIndex() {
        compare(Pages.shownIndex(undefined, undefined, 3), 0)
        compare(Pages.shownIndex(undefined, { initialIndex: 2 }, 3), 2)
        compare(Pages.shownIndex(0, { initialIndex: 2 }, 3), 0, "the user's first page counts")
        compare(Pages.shownIndex(undefined, { initialIndex: 2 }, 2), 1)
    }

    function startOnSecond(group, bar) {
        return Object.assign(pagesNode(group, bar, [page("One", Fixture.probe(group + "1"), { action: "app.preferences" }),
            page("Two", Fixture.probe(group + "2"), { action: "app.preferences" })]), { initialIndex: 1 })
    }

    //? Tabs and page start together, without running what the page would do
    function test_layoutChoosesTheFirstPageShown() {
        const layout = show(Fixture.box("cols", [
            Fixture.node({ source: "PageTabs", grow: 0, props: { group: "g" } }), startOnSecond("g", "none")]))
        const second = probe(layout, "g2")
        compare(findChild(layout, "probe-g1"), null)
        compare(PageState.currentIndex("g"), 1)
        tryVerify(() => findChild(layout, "tab1")?.isCurrent === true)
        compare(Object.keys(PageState.selected), [])
        compare(settingsSpy.count, 0)
        for (const theme of ["classic", "graphite", "instrumental"]) {
            Settings.uiThemeId = theme
            compare(findChild(layout, "probe-g2"), second)
        }
        AppActions.dispatch("page.select", { group: "g", index: 1 })
        compare(settingsSpy.count, 0, "already there")

        waitForRendering(layout)
        mouseClick(findChild(layout, "tab0"))
        probe(layout, "g1")
        compare(settingsSpy.count, 1)
        for (const theme of ["classic", "instrumental"]) {
            Settings.uiThemeId = theme
            compare(PageState.currentIndex("g"), 0, "the user's page wins")
        }
        compare(settingsSpy.count, 1)
        layout.tree = startOnSecond("g", "top")
        tryVerify(() => findChild(layout, "tab0")?.isCurrent === true)
        compare(PageState.currentIndex("g"), 0, "also in another layout with this group")
    }

    function test_onlyTheCurrentPageExists() {
        const layout = show(twoPages("g", "top"))
        probe(layout, "g1")
        compare(findChild(layout, "probe-g2"), null)
        waitForRendering(layout)
        mouseClick(findChild(layout, "tab1"))
        compare(PageState.currentIndex("g"), 1)
        probe(layout, "g2")
        tryVerify(() => findChild(layout, "probe-g1") === null)
    }

    function test_pageFillsTheAreaBelowTheTabs() {
        const layout = show(twoPages("g", "top"))
        const item = probe(layout, "g1")
        for (const theme of ["classic", "graphite", "instrumental"]) {
            Settings.uiThemeId = theme
            const tab = findChild(layout, "tab0")
            tryVerify(() => item.mapToItem(layout, 0, 0).y >= tab.mapToItem(layout, 0, tab.height).y)
            tryVerify(() => {
                const at = item.mapToItem(layout, 0, 0)
                return at.x >= 0 && at.x + item.width <= 600 && at.y + item.height <= 400 && item.height > 300
            })
        }
    }

    function test_themesKeepPageAndItems() {
        const layout = show(twoPages("g", "top"))
        AppActions.dispatch("page.select", { group: "g", index: 1 })
        const item = probe(layout, "g2")
        const tab = findChild(layout, "tab1")
        for (const theme of ["classic", "graphite", "instrumental"]) {
            Settings.uiThemeId = theme
            compare(PageState.currentIndex("g"), 1)
            compare(findChild(layout, "probe-g2"), item)
            compare(findChild(layout, "tab1"), tab)
        }
    }

    function test_tabsPanelElsewhereDrivesTheGroup() {
        const layout = show(Fixture.box("cols", [
            Fixture.node({ source: "PageTabs", grow: 0, props: { group: "g" } }), twoPages("g", "none")]))
        probe(layout, "g1")
        tryVerify(() => findChild(layout, "tab1") !== null && findChild(layout, "tab1").width > 0)
        waitForRendering(layout)
        mouseClick(findChild(layout, "tab1"))
        probe(layout, "g2")
    }

    function test_tabsPanelWithoutGroupTakesNoSpace() {
        const layout = show(Fixture.box("cols", [
            Fixture.node({ source: "PageTabs", grow: 0, props: { group: "nobody" } }), Fixture.probe("a")], { gap: 10 }))
        tryCompare(probe(layout, "a"), "height", 400)
    }

    function test_groupsAreIndependent() {
        const layout = show(Fixture.box("rows", [twoPages("g", "top"), twoPages("h", "top")]))
        const other = probe(layout, "h1")
        AppActions.dispatch("page.select", { group: "g", index: 1 })
        probe(layout, "g2")
        compare(findChild(layout, "probe-h1"), other)
    }

    function test_onSelectRunsOncePerChange() {
        show(pagesNode("g", "top", [page("One", Fixture.probe("a")),
            page("Two", Fixture.probe("b"), { action: "app.preferences" })]))
        tryCompare(PageState.pages("g"), "length", 2)
        compare(settingsSpy.count, 0, "showing a layout runs nothing")
        AppActions.dispatch("page.select", { group: "g", index: 1 })
        compare(settingsSpy.count, 1)
        AppActions.dispatch("page.select", { group: "g", index: 1 })
        compare(settingsSpy.count, 1)
    }

    function test_onSelectPassesItsArgument() {
        show(Fixture.box("rows", [
            pagesNode("g", "top", [page("One", Fixture.probe("a")),
                page("Two", Fixture.probe("b"), { action: "page.select", arg: { group: "h", index: 1 } })]),
            twoPages("h", "top")]))
        AppActions.dispatch("page.select", { group: "g", index: 1 })
        compare(PageState.currentIndex("h"), 1)
    }

    function selecting(group, index) {
        return { action: "page.select", arg: { group: group, index: index } }
    }

    //? Two pages without tabs that run these when selected
    function actingPages(group, first, second) {
        return pagesNode(group, "none", [page("One", Fixture.probe(group + "1"), first),
            page("Two", Fixture.probe(group + "2"), second)])
    }

    function test_pageLoopStopsBeforeRepeating() {
        show(actingPages("g", selecting("g", 1), selecting("g", 0)))
        tryCompare(PageState.pages("g"), "length", 2)
        AppActions.dispatch("page.select", { group: "g", index: 1 })
        compare(selectedSpy.count, 2, "each page once")
        compare(PageState.currentIndex("g"), 0)
        AppActions.dispatch("page.select", { group: "g", index: 1 })
        compare(selectedSpy.count, 4, "a new choice starts afresh")
    }

    function test_pageLoopAcrossGroupsStops() {
        show(Fixture.box("rows", [actingPages("g", selecting("h", 0), selecting("h", 1)),
            actingPages("h", selecting("g", 1), selecting("g", 0))]))
        tryCompare(PageState.pages("h"), "length", 2)
        AppActions.dispatch("page.select", { group: "g", index: 1 })
        compare(selectedSpy.count, 4)
        compare(PageState.currentIndex("g"), 0)
        compare(PageState.currentIndex("h"), 0)
    }

    function test_pageChainEndsWithItsAction() {
        show(Fixture.box("rows", [actingPages("g", undefined, selecting("h", 1)),
            actingPages("h", undefined, selecting("i", 1)),
            actingPages("i", undefined, { action: "app.preferences" })]))
        tryCompare(PageState.pages("i"), "length", 2)
        AppActions.dispatch("page.select", { group: "g", index: 1 })
        for (const group of ["g", "h", "i"])
            compare(PageState.currentIndex(group), 1)
        compare(settingsSpy.count, 1)

        AppActions.dispatch("page.select", { group: "g", index: 0 })
        AppActions.dispatch("page.select", { group: "g", index: 1 })
        compare(settingsSpy.count, 1, "the chain ends at a page already shown")
    }

    function test_unknownTargetsChangeNothing() {
        show(twoPages("g", "top"))
        AppActions.dispatch("page.select", { group: "g", index: 9 })
        AppActions.dispatch("page.select", { group: "nobody", index: 1 })
        AppActions.dispatch("page.select", undefined)
        for (const index of ["length", "1", 0.5, NaN, -1, true, null])
            AppActions.dispatch("page.select", { group: "g", index: index })
        for (const group of [["g"], null, 1, {}])
            AppActions.dispatch("page.select", { group: group, index: 1 })
        compare(Object.keys(PageState.selected), [])
        compare(PageState.currentIndex("g"), 0)
        verify(!AppActions.supports("no.such"))
        verify(!AppActions.supports("toString"))
        ignoreWarning(/no such action: no\.such/)
        verify(!AppActions.dispatch("no.such", null))
    }

    //? File, schema, renderer and selection together
    function test_layoutFile() {
        const text = title => JSON.stringify({ pages: [
            { title: "First", child: { source: "Probe", props: { label: "f1", count: 0 } } },
            { title: title, child: { source: "Probe", title: "Framed", props: { label: "f2" } } }], group: "file" })
        verify(ConfigFiles.save("layouts/pages-test.json", text("Second")))
        tryVerify(() => Catalogue.layouts.some(layout => layout.name === "pages-test"))
        Settings.uiLayoutId = "pages-test"
        compare(PanelLayoutBackend.activeId, "pages-test")
        const layout = createTemporaryObject(layoutComponent, testCase)
        compare(probe(layout, "f1").count, 0)
        AppActions.dispatch("page.select", { group: "file", index: 1 })
        probe(layout, "f2")
        verify(ConfigFiles.save("layouts/pages-test.json", text("Renamed")))
        tryVerify(() => PageState.pages("file")[1].title === "Renamed")
        compare(PageState.currentIndex("file"), 1, "editing the layout keeps the page")
        probe(layout, "f2")
    }

    function test_tabWidths() {
        const tabs = createTemporaryObject(tabsComponent, testCase).item
        compare(tabs.fitWidths([50, 100], 200), [50, 100])
        compare(tabs.fitWidths([50, 100], 75), [25, 50])
        compare(tabs.fitWidths([], 75), [])
        compare(tabs.fitWidths([50], 0), [0])
    }

    function test_tabsReportTheirChoice() {
        const intents = []
        const host = createTemporaryObject(tabsComponent, testCase, {
            modelData: { pages: [{ title: "A" }, { title: "B" }, { title: "C" }], current: 1, framed: false },
            dispatch: (intent, payload) => intents.push([intent, payload])
        })
        const tabs = host.item
        waitForRendering(host)
        mouseClick(findChild(host, "tab1"))
        compare(intents, [], "the current tab is no choice")
        mouseClick(findChild(host, "tab2"))
        tabs.forceActiveFocus()
        verify(findChild(findChild(host, "tab1"), "focusFrame").visible)
        keyClick(Qt.Key_Left)
        compare(intents, [["page.select", 2], ["page.select", 0]])
        const first = findChild(host, "tab0")
        host.modelData = { pages: [{ title: "A2" }, { title: "B" }, { title: "C" }], current: 0, framed: false }
        compare(findChild(host, "tab0"), first)
        compare(first.title, "A2")
        verify(tabs.activeFocus, "new data keeps the focus")
        tabs.choose(-1)
        tabs.choose(3)
        compare(intents.length, 2)
    }
}

import QtQuick
import QtTest
import Vostop
import VostopTest

TestCase {
    id: testCase
    name: "WidgetHost"
    width: 400
    height: 300
    visible: true
    when: windowShown

    //? A widget with a marker, so tests can tell file versions apart
    function widgetSource(version) {
        return "import QtQuick\n"
            + "Item {\n"
            + "    property var style: ({ sample: true })\n"
            + "    property var modelData: ({ sample: true })\n"
            + "    property var dispatch: null\n"
            + "    property bool sampleSeen: false\n"
            + "    readonly property int version: " + version + "\n"
            + "    implicitWidth: 40; implicitHeight: 30\n"
            + "    onModelDataChanged: if (modelData.sample) sampleSeen = true\n"
            + "    Component.onCompleted: if (modelData.sample || style.sample) sampleSeen = true\n"
            + "}\n"
    }

    Component {
        id: hostComponent
        WidgetHost {
            width: 100
            height: 80
        }
    }

    Component {
        id: panelComponent
        VostopPanel {
            width: 200
            height: 100
        }
    }

    Component {
        id: loaderComponent
        CatalogueLoader {
            width: 100
            height: 80
        }
    }

    SignalSpy {
        id: themeSpy
        target: Theme
        signalName: "themeChanged"
    }

    function errorTile(item) {
        return findChild(item, "errorTile")
    }

    function hasProblem(kind, name) {
        return Catalogue.problems.some(problem => problem.kind === kind && problem.name === name)
    }

    function problemMessage(kind, name) {
        const found = Catalogue.problems.find(problem => problem.kind === kind && problem.name === name)
        return found ? found.message : ""
    }

    function problemCount(kind, name) {
        return Catalogue.problems.filter(problem => problem.kind === kind && problem.name === name).length
    }

    function install(name, version) {
        verify(ConfigFiles.save("widgets/" + name + ".qml", widgetSource(version)))
        tryVerify(() => Catalogue.widgets.some(widget => widget.name === name))
    }

    function test_inputsReachTheWidget() {
        install("Inputs", 1)
        const received = []
        const host = createTemporaryObject(hostComponent, testCase, {
            widget: "Inputs",
            modelData: { value: 5 },
            dispatch: (intent, payload) => received.push([intent, payload])
        })
        const item = host.item
        verify(item)
        compare(item.modelData.value, 5)
        compare(item.style.fontBody, Theme.fontBody)
        compare(host.implicitWidth, 40)
        compare(item.width, 100)
        item.dispatch("proc.sort", "cpu")
        compare(received, [["proc.sort", "cpu"]])
        host.modelData = { value: 6 }
        compare(host.item, item)
        compare(item.modelData.value, 6)
        host.modelData = null
        verify(item.modelData)
        host.dispatch = null
        item.dispatch("ignored", null)
        verify(!item.sampleSeen, "preview inputs never reach the application")
    }

    function test_widgetMayOmitInputs() {
        failOnWarning(/non-existent property/)
        verify(ConfigFiles.save("widgets/Bare.qml", "import QtQuick\nItem { property var modelData }\n"))
        tryVerify(() => Catalogue.widgets.some(widget => widget.name === "Bare"))
        const host = createTemporaryObject(hostComponent, testCase, { widget: "Bare", modelData: { value: 1 } })
        verify(host.item)
        compare(host.item.modelData.value, 1)
    }

    function test_saveReloadsOnlyThatWidget() {
        install("Edited", 1)
        install("Other", 1)
        const edited = createTemporaryObject(hostComponent, testCase, { widget: "Edited", modelData: { value: 7 } })
        const other = createTemporaryObject(hostComponent, testCase, { widget: "Other" })
        const otherItem = other.item
        compare(edited.item.version, 1)
        verify(ConfigFiles.save("widgets/Edited.qml", widgetSource(2)))
        tryVerify(() => edited.item && edited.item.version === 2)
        compare(edited.item.modelData.value, 7)
        compare(other.item, otherItem)
    }

    function test_brokenWidgetShowsErrorAndRecovers() {
        install("Fragile", 1)
        const host = createTemporaryObject(hostComponent, testCase, { widget: "Fragile" })
        verify(!errorTile(host).visible)
        for (const broken of ["import QtQuick\nItem {\n", "import QtQuick\nNoSuchType {}\n"]) {
            const before = problemMessage("widgets", "Fragile")
            ignoreWarning(/Fragile\.qml/)
            verify(ConfigFiles.save("widgets/Fragile.qml", broken))
            tryVerify(() => host.failed && hasProblem("widgets", "Fragile")
                && problemMessage("widgets", "Fragile") !== before)
            tryCompare(errorTile(host), "visible", true)
        }
        verify(ConfigFiles.save("widgets/Fragile.qml", widgetSource(3)))
        tryVerify(() => host.item && host.item.version === 3)
        verify(!errorTile(host).visible)
        verify(!hasProblem("widgets", "Fragile"))
    }

    function test_missingWidgetAppears() {
        const host = createTemporaryObject(hostComponent, testCase, { widget: "Later" })
        verify(host.failed)
        verify(errorTile(host).visible)
        verify(hasProblem("widgets", "Later"))
        install("Later", 1)
        tryVerify(() => host.item && host.item.version === 1)
        verify(!hasProblem("widgets", "Later"))
    }

    function test_problemFollowsTheName() {
        install("Present", 1)
        verify(ConfigFiles.save("widgets/Torn.qml", "import QtQuick\nNoSuchType {}\n"))
        tryVerify(() => Catalogue.widgets.some(widget => widget.name === "Torn"))
        const host = createTemporaryObject(hostComponent, testCase, { widget: "GoneOne" })
        verify(hasProblem("widgets", "GoneOne"))
        host.widget = "GoneTwo"
        verify(host.failed)
        verify(!hasProblem("widgets", "GoneOne"))
        verify(hasProblem("widgets", "GoneTwo"))
        ignoreWarning(/Torn\.qml/)
        host.widget = "Torn"
        verify(!hasProblem("widgets", "GoneTwo"))
        verify(problemMessage("widgets", "Torn").includes("NoSuchType"))
        host.widget = "GoneOne"
        verify(!hasProblem("widgets", "Torn"))
        verify(hasProblem("widgets", "GoneOne"))
        host.widget = ""
        verify(!hasProblem("widgets", "GoneOne"))
        host.widget = "GoneTwo"
        verify(hasProblem("widgets", "GoneTwo"))
        host.widget = "Present"
        verify(host.item)
        verify(!hasProblem("widgets", "GoneTwo"))
    }

    function test_problemFollowsTheKind() {
        const loader = createTemporaryObject(loaderComponent, testCase, { kind: "widgets", name: "GoneKind" })
        verify(problemMessage("widgets", "GoneKind").includes("widgets"))
        loader.kind = "panels"
        verify(!hasProblem("widgets", "GoneKind"))
        verify(problemMessage("panels", "GoneKind").includes("panels"))
    }

    function test_eachLoaderKeepsItsProblem() {
        install("Refuge", 1)
        const first = createTemporaryObject(hostComponent, testCase, { widget: "GoneShared" })
        const second = hostComponent.createObject(testCase, { widget: "GoneShared" })
        compare(problemCount("widgets", "GoneShared"), 1)
        first.widget = "Refuge"
        verify(first.item)
        compare(problemCount("widgets", "GoneShared"), 1)
        second.destroy()
        tryVerify(() => !hasProblem("widgets", "GoneShared"))
    }

    //? New props load the panel again, and there is still none
    function test_missingPanelStaysListed() {
        const panel = createTemporaryObject(panelComponent, testCase, { sourceName: "GonePanel" })
        verify(hasProblem("panels", "GonePanel"))
        panel.props = { choice: 1 }
        verify(errorTile(panel).visible)
        verify(hasProblem("panels", "GonePanel"))
    }

    function panelSource(version) {
        return "import QtQuick\nItem {\n"
            + "    property int choice: 0\n"
            + "    readonly property int version: " + version + "\n"
            + "    implicitWidth: 60; implicitHeight: 50\n}\n"
    }

    //? An unknown type makes the engine list the folder, and files that come
    //? later are not in that list
    function test_filesAddedLaterLoad() {
        verify(ConfigFiles.save("widgets/Lister.qml", "import QtQuick\nNoSuchType {}\n"))
        tryVerify(() => Catalogue.widgets.some(widget => widget.name === "Lister"))
        ignoreWarning(/Lister\.qml/)
        const lister = createTemporaryObject(hostComponent, testCase, { widget: "Lister" })
        verify(lister.failed)
        for (const name of ["AddedOne", "AddedTwo", "AddedThree"]) {
            install(name, 1)
            const host = createTemporaryObject(hostComponent, testCase, { widget: name, modelData: { value: name } })
            verify(host.item, name)
            compare(host.item.modelData.value, name)
            verify(!host.item.sampleSeen)
            verify(ConfigFiles.save("widgets/" + name + ".qml", widgetSource(2)))
            tryVerify(() => host.item && host.item.version === 2)
            compare(host.item.modelData.value, name)
            verify(!host.item.sampleSeen)
        }
    }

    function test_panelsAddedLaterLoad() {
        ignoreWarning(/PanelLister\.qml/)
        verify(ConfigFiles.save("panels/PanelLister.qml", "import QtQuick\nNoSuchType {}\n"))
        const lister = createTemporaryObject(panelComponent, testCase, { sourceName: "PanelLister" })
        tryVerify(() => problemMessage("panels", "PanelLister").includes("NoSuchType"))
        verify(errorTile(lister).visible)
        for (const name of ["PanelOne", "PanelTwo", "PanelThree"]) {
            const panel = createTemporaryObject(panelComponent, testCase, { sourceName: name, props: { choice: 4 } })
            verify(ConfigFiles.save("panels/" + name + ".qml", panelSource(1)))
            tryVerify(() => panel.panelItem && panel.panelItem.version === 1)
            compare(panel.panelItem.choice, 4)
            compare(panel.panelItem.width, 200)
            compare(panel.implicitHeight, 50)

            ignoreWarning(new RegExp(name + "\\.qml"))
            verify(ConfigFiles.save("panels/" + name + ".qml", "import QtQuick\nItem {\n"))
            tryVerify(() => hasProblem("panels", name))
            compare(panel.panelItem, null)
            verify(errorTile(panel).visible)

            verify(ConfigFiles.save("panels/" + name + ".qml", panelSource(2)))
            tryVerify(() => panel.panelItem && panel.panelItem.version === 2)
            compare(panel.panelItem.choice, 4)
            verify(!errorTile(panel).visible)
            verify(!hasProblem("panels", name))
        }
    }

    function test_personalFileUsesItsNeighbor() {
        failOnWarning(/non-existent property/)
        verify(ConfigFiles.save("widgets/Neighbor.qml",
            "import QtQuick\nItem {\n    property alias inner: inner\n"
            + "    EmptyState { id: inner; objectName: \"neighbor\" }\n}\n"))
        tryVerify(() => Catalogue.widgets.some(widget => widget.name === "Neighbor"))
        const host = createTemporaryObject(hostComponent, testCase, { widget: "Neighbor" })
        verify(host.item, problemMessage("widgets", "Neighbor"))
        verify(host.item.inner)
    }

    function test_requiredInputs() {
        failOnWarning(/non-existent property/)
        const source = input => "import QtQuick\nItem {\n    required property var " + input + "\n}\n"
        verify(ConfigFiles.save("widgets/Demanding.qml", source("modelData")))
        tryVerify(() => Catalogue.widgets.some(widget => widget.name === "Demanding"))
        const host = createTemporaryObject(hostComponent, testCase, { widget: "Demanding", modelData: { value: 3 } })
        verify(host.item, problemMessage("widgets", "Demanding"))
        compare(host.item.modelData.value, 3)

        ignoreWarning(/Required property neverGiven was not initialized/)
        verify(ConfigFiles.save("widgets/Demanding.qml", source("neverGiven")))
        tryVerify(() => host.failed && hasProblem("widgets", "Demanding"))
        compare(host.item, null)
        verify(errorTile(host).visible)
        verify(problemMessage("widgets", "Demanding").includes("neverGiven"))

        verify(ConfigFiles.save("widgets/Demanding.qml", source("modelData")))
        tryVerify(() => host.item && host.item.modelData.value === 3)
        verify(!host.failed)
    }

    function test_sizeAndFocusReachTheItem() {
        install("Sized", 1)
        const host = createTemporaryObject(hostComponent, testCase, { widget: "Sized" })
        for (const version of [1, 2]) {
            if (version > 1) {
                verify(ConfigFiles.save("widgets/Sized.qml", widgetSource(version)))
                tryVerify(() => host.item && host.item.version === version)
            }
            host.width = 120 + version
            host.height = 90 + version
            compare(host.item.width, 120 + version)
            compare(host.item.height, 90 + version)
            host.item.implicitWidth = 70 + version
            compare(host.implicitWidth, 70 + version)
            host.focusContent()
            verify(host.item.activeFocus)
        }
    }

    //? A panel is created by an incubator, which has its own errors
    function test_panelCreationErrorIsShown() {
        ignoreWarning(/Required property neverGiven was not initialized/)
        verify(ConfigFiles.save("panels/PanelDemanding.qml",
            "import QtQuick\nItem {\n    required property int neverGiven\n}\n"))
        const panel = createTemporaryObject(panelComponent, testCase, { sourceName: "PanelDemanding" })
        tryVerify(() => problemMessage("panels", "PanelDemanding").includes("neverGiven"))
        compare(panel.panelItem, null)
        verify(errorTile(panel).visible)
        verify(ConfigFiles.save("panels/PanelDemanding.qml", panelSource(1)))
        tryVerify(() => panel.panelItem && panel.panelItem.version === 1)
        verify(!errorTile(panel).visible)
    }

    //? Panels are created over several frames, so these overlap
    function test_onlyTheLastLoadStays() {
        failOnWarning(/TypeError|ReferenceError/)
        verify(ConfigFiles.save("panels/Hasty.qml", panelSource(1)))
        const panel = createTemporaryObject(panelComponent, testCase, { sourceName: "Hasty" })
        tryVerify(() => panel.panelItem)
        for (const choice of [1, 2, 3])
            panel.props = { choice: choice }
        tryVerify(() => panel.panelItem && panel.panelItem.choice === 3)
        tryVerify(() => panel.panelItem.parent.children.length === 1)

        const gone = panelComponent.createObject(testCase, { sourceName: "Hasty" })
        gone.destroy()
        //? A full load afterwards gives the canceled one time to end
        const next = createTemporaryObject(panelComponent, testCase, { sourceName: "Hasty" })
        tryVerify(() => next.panelItem)
    }

    function test_themeSwitchKeepsItems() {
        verify(ConfigFiles.save("panels/ThemeProbe.qml",
            "import QtQuick\nimport Vostop\nItem {\n"
            + "    property string panelTitle: \"Probe\"\n"
            + "    property color background: Theme.cardBg\n"
            + "    property alias graph: graph\n"
            + "    HistoryGraph { id: graph; anchors.fill: parent; samples: [1, 2, 3] }\n}\n"))
        Settings.uiThemeId = "instrumental"
        Settings.uiColorScheme = "dark"
        const panel = createTemporaryObject(panelComponent, testCase, { sourceName: "ThemeProbe" })
        tryVerify(() => panel.panelItem)
        compare(panel.panelTitle, "Probe")
        const item = panel.panelItem
        const widget = item.graph.children[0].item
        verify(widget)
        const tree = JSON.stringify(PanelLayoutBackend.tree)

        for (const theme of ["classic", "graphite", "instrumental"]) {
            for (const scheme of ["light", "dark"]) {
                Settings.uiThemeId = theme
                Settings.uiColorScheme = scheme
                compare(Theme.activeId, theme)
                compare(Theme.dark, scheme === "dark")
                compare(panel.panelItem, item)
                compare(item.graph.children[0].item, widget)
                verify(Qt.colorEqual(item.background, Theme.surface))
                verify(Qt.colorEqual(widget.style.screen, Theme.screen))
                compare(JSON.stringify(PanelLayoutBackend.tree), tree)
            }
        }
    }

    function test_themeEditKeepsItems() {
        install("Steady", 1)
        const host = createTemporaryObject(hostComponent, testCase, { widget: "Steady" })
        const item = host.item
        Settings.uiThemeId = "instrumental"
        verify(ConfigFiles.save("themes/partial.json",
            "{\"schemaVersion\": 1, \"title\": \"Partial\", \"colors\": {\"light\": {\"bg\": \"#010203\"}, \"dark\": {\"bg\": \"#010203\"}}}"))
        tryVerify(() => Theme.available.some(theme => theme.id === "partial"))
        Settings.uiThemeId = "partial"
        verify(Qt.colorEqual(Theme.bg, "#010203"))
        themeSpy.clear()
        verify(ConfigFiles.save("themes/partial.json",
            "{\"schemaVersion\": 1, \"title\": \"Partial\", \"colors\": {\"light\": {\"bg\": \"#040506\"}, \"dark\": {\"bg\": \"#040506\"}}}"))
        tryVerify(() => Qt.colorEqual(Theme.bg, "#040506"))
        compare(themeSpy.count, 1)
        compare(host.item, item)
        Settings.uiThemeId = "instrumental"
    }
}

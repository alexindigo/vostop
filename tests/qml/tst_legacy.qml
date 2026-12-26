pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Vostop
import VostopTest
import Top

//? Personal panels written for the first release: the QML names, roles and
//? section objects they use, on the live list
Item {
    id: scene
    width: 600
    height: 400

    readonly property var collapsedNames: ["appsCollapsed", "backgroundCollapsed", "systemCollapsed"]
    readonly property var storedNames: ["groupCollapsedApps", "groupCollapsedBackground", "groupCollapsedSystem"]

    //? Bindings as such a panel writes them
    QtObject {
        id: bound
        readonly property list<bool> collapsed: [GroupedProcModel.appsCollapsed,
            GroupedProcModel.backgroundCollapsed, GroupedProcModel.systemCollapsed]
        readonly property list<string> filters: [0, 1, 2].map(category => GroupedProcModel.proxy(category)?.sectionFilter ?? "none")
    }

    //? The grouped page of the first ProcessList.qml, without its styling
    ListView {
        id: groupedList
        anchors.fill: parent
        clip: true
        model: GroupedProcModel
        section.property: "category"
        section.criteria: ViewSection.FullString
        section.labelPositioning: ViewSection.CurrentLabelAtStart | ViewSection.InlineLabels
        section.delegate: Text {
            id: sectionHeader
            required property string section
            readonly property int cat: parseInt(sectionHeader.section)
            objectName: "section-" + sectionHeader.section
            height: 28
            text: sectionHeader.cat === 0 ? "Apps" : sectionHeader.cat === 1 ? "Background" : "System"
        }
        delegate: Text {
            id: groupRow
            required property var model
            required property int index
            readonly property string stateText: groupRow.model.state
            height: 22
            text: groupRow.model.name + " " + groupRow.model.cpuPct.toFixed(1) + " " + groupRow.model.memBytes
                + " " + groupRow.model.user + " " + groupRow.model.threads
        }
    }

    Component {
        id: panelComponent
        VostopPanel {
            width: 200
            height: 100
        }
    }

    TestCase {
        id: testCase
        name: "LegacyPanels"
        when: windowShown

        function initTestCase() {
            tryVerify(() => ProcView.list("grouped").processCount > 0, 20000)
        }

        function init() {
            failOnWarning(/TypeError|ReferenceError|Unable to assign|[Bb]inding loop/)
            reset()
        }

        function cleanup() {
            reset()
        }

        function reset() {
            ProcView.filter = ""
            ProcView.sortBy("cpu", true)
            for (const category of [0, 1, 2]) {
                ProcView.setSectionCollapsed(category, false)
                ProcView.setSectionFilter(category, "")
            }
        }

        //? A section with processes in it, on any machine
        function filledCategory() {
            const found = ProcView.sections.find(section => section.count > 0)
            verify(found !== undefined)
            return found.category
        }

        function listedCategories() {
            const found = new Set()
            for (let row = 0; row < GroupedProcModel.rowCount(); ++row)
                found.add(GroupedProcModel.data(GroupedProcModel.index(row, 0), ProcessModel.CategoryRole))
            return found
        }

        function panelSource(version) {
            return "import QtQuick\nimport Vostop\nItem {\n"
                + "    readonly property int version: " + version + "\n"
                + "    readonly property bool filled: GroupedProcModel.rowCount() > 0\n}\n"
        }

        function test_listShowsProcessesInSections() {
            tryVerify(() => groupedList.count > 0 && groupedList.count === GroupedProcModel.rowCount())
            //? After expanding a section the count is current before the delegates are.
            groupedList.positionViewAtIndex(0, ListView.Beginning)
            const row = groupedList.itemAtIndex(0)
            verify(row !== null)
            compare(row.index, 0)
            verify(row.model.pid > 0, "no heading among the rows")
            compare(row.model.pid, GroupedProcModel.data(GroupedProcModel.index(0, 0), ProcessModel.PidRole))
            compare(row.stateText.length, 1)
            compare(row.model.isHeader, undefined)
            compare(typeof row.model.ioKnown, "boolean")
            compare(typeof row.model.ioReadRate, "number")
            compare(typeof row.model.ioWriteRate, "number")
            compare(row.model.display, row.model.name)
            const first = String(row.model.category)
            tryVerify(() => findChild(groupedList, "section-" + first) !== null)
        }

        function test_collapseWorksBothWays() {
            const category = filledCategory()
            const name = scene.collapsedNames[category]
            verify(!bound.collapsed[category])
            GroupedProcModel[name] = true
            verify(bound.collapsed[category])
            verify(ProcView.sections[category].collapsed)
            verify(Settings[scene.storedNames[category]])
            verify(!listedCategories().has(category))
            tryVerify(() => groupedList.count === GroupedProcModel.rowCount())

            ProcView.setSectionCollapsed(category, false)
            verify(!bound.collapsed[category])
            verify(!GroupedProcModel[name])
            tryVerify(() => listedCategories().has(category))
        }

        function test_sectionFilterWorksBothWays() {
            const category = filledCategory()
            const proxy = GroupedProcModel.proxy(category)
            compare(proxy.category, category)
            proxy.sectionFilter = "no process is called this"
            compare(bound.filters[category], "no process is called this")
            compare(ProcView.sections[category].filter, "no process is called this")
            tryVerify(() => !listedCategories().has(category))
            ProcView.setSectionFilter(category, "")
            compare(bound.filters[category], "")
            tryVerify(() => listedCategories().has(category))
            compare(GroupedProcModel.proxy(3), null)
        }

        function test_sectionSortUsesTopsColumns() {
            const category = filledCategory()
            const proxy = GroupedProcModel.proxy(category)
            const sortKey = () => ProcView.sections[category].sortKey
            for (const [column, key] of [[ProcessModel.MemCol, "memory"], [ProcessModel.NameCol, "name"],
                    [ProcessModel.UserCol, "user"], [ProcessModel.ThreadsCol, "threads"], [ProcessModel.PpidCol, "ppid"]]) {
                proxy.sortBy(column, true)
                compare(sortKey(), key)
            }
            proxy.sortBy(99, true)
            compare(sortKey(), "ppid")
            compare(ProcView.sortKey, "cpu", "the other lists keep their order")
        }

        function test_resolvedPathFollowsTheFile() {
            const panel = createTemporaryObject(panelComponent, scene, { sourceName: "LegacyLater" })
            verify(panel)
            compare(panel.resolvedPath, "")
            verify(ConfigFiles.save("panels/LegacyLater.qml", panelSource(1)))
            tryVerify(() => panel.panelItem?.version === 1)
            const path = panel.resolvedPath
            verify(path.startsWith("/") && path.endsWith("/vostop/panels/LegacyLater.qml"), path)
            verify(panel.panelItem.filled)

            verify(ConfigFiles.save("panels/LegacyLater.qml", panelSource(2)))
            tryVerify(() => panel.panelItem?.version === 2)
            compare(panel.resolvedPath, path)

            panel.sourceName = "ProcessList"
            verify(panel.resolvedPath.endsWith("/ProcessList.qml"), panel.resolvedPath)
            panel.sourceName = "LegacyNowhere"
            compare(panel.resolvedPath, "")
        }
    }
}

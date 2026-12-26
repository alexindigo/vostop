pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Vostop
import Top
import "logic/ProcText.js" as ProcText

//? The process list. `category` "all" follows the shared Grouped or Details
//? choice; "apps", "background" and "system" are flat lists of one section.
Item {
    id: root

    property string category: "all"
    //? Column ids in order; empty shows all of them
    property var columns: []

    readonly property bool grouped: root.category === "all" && ProcView.grouped
    readonly property string view: root.grouped ? "grouped" : root.category
    readonly property var rows: ProcView.list(root.view)
    readonly property var shownColumns: ProcText.columns(root.columns, ProcView.gpuAvailable)
    readonly property var headings: root.grouped ? ProcText.sectionHeadings(ProcView.sections) : []
    readonly property var order: root.grouped ? ProcText.commonOrder(ProcView.sections)
        : ({ key: ProcView.sortKey, descending: ProcView.sortDescending })
    readonly property bool filtered: ProcView.filter !== ""
        || (root.grouped && ProcView.sections.some(section => section.filter !== ""))
    readonly property string message: ProcText.emptyText(root.rows?.processCount ?? 0, root.filtered,
        Settings.pauseProcList, ProcessModel.totalProcs)

    implicitWidth: host.implicitWidth
    implicitHeight: host.implicitHeight

    function rowOf(pid) {
        return root.rows ? root.rows.rowOfPid(pid) : -1
    }

    //? Shipped widgets send the identity of the row. Those made before there
    //? was one send the process id, a number
    function selectProcess(process) {
        if (typeof process === "string")
            ProcView.selectIdentity(process)
        else
            ProcView.select(process)
    }

    function toggleSection(category) {
        const section = ProcView.sections.find(entry => entry.category === category)
        if (section)
            ProcView.setSectionCollapsed(category, !section.collapsed)
    }

    function forward(intent, payload) {
        switch (intent) {
        case "sort":
            AppActions.dispatch("proc.sort", ProcText.nextOrder(root.order, payload))
            break
        case "select":
            root.selectProcess(payload)
            break
        case "move":
            ProcView.moveSelection(root.view, payload)
            break
        case "section.toggle":
            root.toggleSection(payload)
            break
        case "search":
            AppActions.dispatch("proc.search")
            break
        case "endTask":
            AppActions.dispatch("proc.endTask")
            break
        }
    }

    //? End of a section heading: its own order and filter
    Component {
        id: sectionControls

        RowLayout {
            id: controls

            property int category: 0
            readonly property var section: ProcView.sections[controls.category]
            readonly property var order: ({ key: controls.section.sortKey, descending: controls.section.sortDescending })

            spacing: 6

            WidgetHost {
                objectName: "sectionSort"
                widget: "Choice"
                modelData: ({
                    options: ProcText.sortOptions(controls.order, ProcView.gpuAvailable),
                    current: controls.order.key, presentation: "menu", description: qsTr("Sort")
                })
                dispatch: (intent, key) => {
                    const next = ProcText.nextOrder(controls.order, key)
                    ProcView.sortSection(controls.category, next.key, next.descending)
                }
            }
            WidgetHost {
                objectName: "sectionFilter"
                Layout.fillWidth: true
                Layout.minimumWidth: 40
                widget: "TextField"
                modelData: ({
                    text: controls.section.filter, placeholder: qsTr("Filter"), width: 120,
                    description: qsTr("Filter %1").arg(ProcText.sectionTitle(controls.category))
                })
                dispatch: (intent, text) => ProcView.setSectionFilter(controls.category, text)
            }
        }
    }

    WidgetHost {
        id: host
        objectName: "processTable"
        anchors.fill: parent
        widget: "ProcessTable"
        modelData: ({
            rows: root.rows,
            columns: root.shownColumns,
            cellText: ProcText.cellText,
            sortKey: root.order.key,
            sortDescending: root.order.descending,
            selectedPid: ProcessModel.selectedPid,
            rowOf: root.rowOf,
            sections: root.headings,
            sectionControls: sectionControls,
            message: root.message
        })
        dispatch: root.forward
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import Vostop
import "logic/Toolbar.js" as Toolbar

//? Controls of the process views, in the order of `items`: "filter", "view",
//? "hideKernel", "pause", "info" and "endTask", as a name or as {item, presentation}
//? where "view" can be "inline" or a "menu". The filter gives way first,
//? then they wrap.
Item {
    id: root

    property var items: ["view", "pause", "hideKernel", "filter"]

    readonly property var parts: ({
        filter: filterPart, view: viewPart, hideKernel: hideKernelPart, pause: pausePart,
        info: infoPart, endTask: endTaskPart
    })
    readonly property var entries: root.knownEntries(root.items)
    readonly property real minimumWidth: 200
    //? What the controls other than the filter take
    readonly property var fixedWidths: Toolbar.fixedWidths(flow.children)
    readonly property real filterWidth: Toolbar.fieldWidth(root.width, root.fixedWidths, flow.spacing)

    implicitWidth: root.minimumWidth
    implicitHeight: flow.implicitHeight

    function knownEntries(items) {
        const known = []
        for (const item of items ?? []) {
            const entry = typeof item === "string" ? { item: item } : item
            if (Object.keys(root.parts).includes(entry?.item))
                known.push({ item: entry.item, presentation: entry.presentation === "menu" ? "menu" : "inline" })
            else
                console.warn("process toolbar: no such item:", JSON.stringify(item))
        }
        return known
    }

    Flow {
        id: flow
        width: root.width
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.gap

        Repeater {
            model: root.entries

            delegate: Loader {
                id: slot
                required property var modelData
                readonly property bool hasFixedWidth: slot.modelData.item !== "filter"
                sourceComponent: root.parts[slot.modelData.item]

                //? Only the view control can be shown in more than one way
                Binding {
                    target: slot.modelData.item === "view" ? slot.item : null
                    property: "presentation"
                    value: slot.modelData.presentation
                }
            }
        }
    }

    Component {
        id: filterPart

        WidgetHost {
            id: search
            objectName: "processFilter"
            widget: "TextField"
            modelData: ({ text: ProcView.filter, placeholder: qsTr("Search processes"), width: root.filterWidth })
            dispatch: (intent, text) => {
                ProcView.filter = text
                if (intent === "commit")
                    ProcView.saveFilter()
            }

            Connections {
                target: AppActions
                function onSearchRequested() {
                    search.focusContent()
                }
            }
        }
    }

    Component {
        id: viewPart

        WidgetHost {
            id: view
            property string presentation: "inline"
            objectName: "processView"
            widget: "Choice"
            modelData: ({
                options: [{ id: "grouped", label: qsTr("Grouped") }, { id: "details", label: qsTr("Details") }],
                current: ProcView.grouped ? "grouped" : "details",
                presentation: view.presentation, description: qsTr("View")
            })
            dispatch: (intent, choice) => AppActions.dispatch("proc.view", choice)
        }
    }

    Component {
        id: hideKernelPart

        WidgetHost {
            objectName: "hideKernel"
            widget: "Toggle"
            modelData: ({ text: qsTr("Hide kernel threads"), checked: Settings.procFilterKernel })
            dispatch: () => AppActions.dispatch("proc.hideKernel")
        }
    }

    Component {
        id: pausePart

        WidgetHost {
            objectName: "pause"
            widget: "Button"
            modelData: ({
                text: Settings.pauseProcList ? qsTr("Resume") : qsTr("Pause"),
                description: qsTr("Stop or go on adding and removing processes"), checked: Settings.pauseProcList
            })
            dispatch: () => AppActions.dispatch("proc.pause")
        }
    }

    Component {
        id: infoPart

        WidgetHost {
            objectName: "toolbarInfo"
            widget: "Button"
            modelData: ({
                text: qsTr("Info"), description: qsTr("Go to the details of the selected process"),
                enabled: AppActions.isPossible("proc.info")
            })
            dispatch: () => AppActions.dispatch("proc.info")
        }
    }

    Component {
        id: endTaskPart

        WidgetHost {
            objectName: "toolbarEndTask"
            widget: "Button"
            modelData: ({ text: qsTr("End Task"), enabled: AppActions.isPossible("proc.endTask") })
            dispatch: () => AppActions.dispatch("proc.endTask")
        }
    }
}

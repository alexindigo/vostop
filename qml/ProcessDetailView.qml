import QtQuick
import QtQuick.Layouts
import Vostop
import "logic/ProcActions.js" as ProcActions
import "logic/ProcText.js" as ProcText

//? The selected process with its actions, and what came of the last action.
//? Stays with the last details when the process exits. Takes no space when
//? there is neither a process nor an outcome.
Item {
    id: root

    readonly property bool hasProcess: ProcView.detailPid !== 0
    readonly property bool takesSpace: root.hasProcess || ProcessActions.result.text !== ""
    readonly property real minimumWidth: 280
    readonly property bool isRunning: ProcView.selectedState === "running"
    //? What "Set priority" will use
    property int nice: 0

    implicitWidth: root.minimumWidth
    implicitHeight: parts.implicitHeight

    //? To the first control, from where Tab reaches the others
    Connections {
        target: AppActions
        enabled: root.hasProcess
        function onDetailsRequested() {
            niceBox.focusContent()
        }
    }

    GridLayout {
        id: parts
        anchors.left: parent.left
        anchors.right: parent.right
        //? The actions go below the text when there is no room beside it
        columns: root.width >= 640 ? 2 : 1
        columnSpacing: Theme.gap
        rowSpacing: Theme.gap / 2

        WidgetHost {
            objectName: "processDetail"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.alignment: Qt.AlignTop
            widget: "ProcessDetail"
            modelData: ({
                title: ProcText.processTitle(ProcView.detailPid, ProcView.selectedName),
                notice: ProcView.selectedState === "gone" ? qsTr("No longer running or not listed. These are its last details.") : "",
                facts: !root.hasProcess ? "" : ProcText.detailFacts(ProcView.details, ProcView.selectedState),
                files: root.isRunning ? ProcText.openFilesText(ProcView.openFiles, ProcView.openFilesKnown,
                    ProcView.openFilesError) : "",
                message: ProcessActions.result.text,
                failed: ProcessActions.result.failed
            })
        }

        Flow {
            visible: root.hasProcess
            Layout.fillWidth: parts.columns === 1
            Layout.preferredWidth: parts.columns === 1 ? -1
                : niceBox.implicitWidth + setPriority.implicitWidth + endTask.implicitWidth + spacing * 2
            Layout.alignment: Qt.AlignTop
            spacing: Theme.gap / 2

            WidgetHost {
                id: niceBox
                objectName: "niceBox"
                widget: "SpinBox"
                modelData: ({ label: qsTr("Nice"), value: root.nice, from: ProcActions.lowestNice, to: ProcActions.highestNice })
                dispatch: (intent, value) => root.nice = value
            }
            WidgetHost {
                id: setPriority
                objectName: "setPriority"
                widget: "Button"
                modelData: ({ text: qsTr("Renice"), description: qsTr("Set the priority of the process"), enabled: root.isRunning })
                dispatch: () => AppActions.dispatch("proc.renice", root.nice)
            }
            WidgetHost {
                id: endTask
                objectName: "endTask"
                widget: "Button"
                modelData: ({ text: qsTr("End Task (k)"), danger: true, enabled: root.isRunning })
                dispatch: () => AppActions.dispatch("proc.endTask")
            }
        }
    }
}

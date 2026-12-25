import QtQuick
import QtQuick.Layouts
import Vostop
import Top
import "logic/ProcActions.js" as ProcActions
import "logic/ProcText.js" as ProcText

//? The selected process with its actions. Takes no space without a selection.
Item {
    id: root

    readonly property bool takesSpace: ProcessModel.selectedPid !== 0
    readonly property real minimumWidth: 280
    readonly property bool isRunning: ProcView.selectedState === "running"
    //? What "Set priority" will use
    property int nice: 0

    implicitWidth: root.minimumWidth
    implicitHeight: parts.implicitHeight

    //? To the first control, from where Tab reaches the others
    Connections {
        target: AppActions
        enabled: root.takesSpace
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
                title: ProcView.selectedName !== ""
                    ? qsTr("%2, PID %1").arg(ProcessModel.selectedPid).arg(ProcView.selectedName)
                    : qsTr("PID %1").arg(ProcessModel.selectedPid),
                notice: ProcView.selectedState === "gone" ? qsTr("No longer running or not listed. These are its last details.") : "",
                facts: ProcText.detailFacts(ProcView.details, ProcView.selectedState),
                files: root.isRunning ? ProcText.openFilesText(ProcView.openFiles, ProcView.openFilesKnown) : "",
                message: ProcessActions.result.text,
                failed: ProcessActions.result.failed
            })
        }

        Flow {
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

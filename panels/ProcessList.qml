import QtQuick
import QtQuick.Layouts
import Vostop

//? Every process with search, sections, details and actions in one card
PanelFrame {
    id: root

    property string panelTitle: qsTr("Processes")
    readonly property real minimumWidth: 320 + root.sideInsets

    title: qsTr("Processes")
    icon: "processes"
    detail: Resources.processSummary()

    ProcessToolbarView {
        Layout.fillWidth: true
    }
    ProcessTableView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: implicitHeight
    }
    ProcessDetailView {
        id: details
        Layout.fillWidth: true
        visible: details.takesSpace
    }
}

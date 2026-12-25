import QtQuick
import Vostop

//? Stats in one line, for the edge of the window. Props:
//?   cells  stat names in order, such as "proc.count" or "cpu.usage"
Item {
    id: root

    property string panelTitle: qsTr("Status bar")
    readonly property real minimumWidth: 160
    property var cells: ["proc.count", "cpu.usage", "mem.usage"]

    implicitWidth: bar.implicitWidth
    implicitHeight: bar.implicitHeight

    WidgetHost {
        id: bar
        objectName: "statusBar"
        anchors.fill: parent
        widget: "StatusBar"
        modelData: ({ cells: Resources.statCells(root.cells) })
    }
}

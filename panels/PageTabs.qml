import QtQuick
import Vostop

//? Tabs for a pages node elsewhere in the layout. Props: group, the name both
//? share. Takes no space while the layout has no such group.
Item {
    id: root

    property string panelTitle: qsTr("Page tabs")
    property string group: ""
    readonly property bool takesSpace: bar.pages.length > 0

    implicitWidth: bar.implicitWidth
    implicitHeight: bar.implicitHeight

    PageBar {
        id: bar
        //? On the center line of what is beside them
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: bar.implicitHeight
        group: root.group
    }
}

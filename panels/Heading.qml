import QtQuick
import Vostop

//? Title text for a layout. Props: title, subtitle
Item {
    id: root

    property string panelTitle: qsTr("Heading")
    property string title: ""
    property string subtitle: ""

    implicitWidth: heading.implicitWidth
    implicitHeight: heading.implicitHeight

    WidgetHost {
        id: heading
        anchors.fill: parent
        widget: "Heading"
        modelData: ({ title: root.title, subtitle: root.subtitle })
    }
}

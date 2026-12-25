import QtQuick
import QtQuick.Layouts
import Vostop

//? Active network interfaces, each with its own history
PanelFrame {
    property string panelTitle: qsTr("Network")
    readonly property real minimumWidth: 200

    title: qsTr("Network")
    icon: "network"
    detail: Resources.net.count > 0 ? qsTr("Active interfaces: %1").arg(Resources.net.count) : ""

    IfaceView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: implicitHeight
    }
    WidgetHost {
        Layout.fillWidth: true
        visible: Resources.net.count > 0
        widget: "InfoRow"
        modelData: ({ detail: qsTr("Total"), values: [{ text: Resources.statText("net.total") }] })
    }
}

import QtQuick
import QtQuick.Layouts
import Vostop

//? Active network interfaces, each with its own history. Props:
//?   arrangement  "inline" has the rates beside the name, "stacked" below the
//?                chart with interfaces side by side
//?   totals       true adds what all of them have transferred
ColumnLayout {
    id: root

    property string panelTitle: qsTr("Network")
    readonly property real minimumWidth: 200
    property alias arrangement: interfaces.arrangement
    property bool totals: false

    spacing: Theme.gap / 2

    IfaceView {
        id: interfaces
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: interfaces.implicitHeight
    }
    WidgetHost {
        objectName: "netTotal"
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.totals && Resources.net.count > 0
        widget: "InfoRow"
        modelData: ({ detail: qsTr("Total"), values: [{ text: Resources.statText("net.total") }] })
    }
}

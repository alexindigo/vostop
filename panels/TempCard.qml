import QtQuick
import QtQuick.Layouts
import Vostop

//? Temperatures, processor package power and battery
PanelFrame {
    property string panelTitle: qsTr("Temps & Power")
    readonly property real minimumWidth: 200

    title: qsTr("Temps & Power")
    icon: "temperature"
    value: Resources.statText("sensors.power")

    SensorView {
        id: sensors
        objectName: "sensorView"
        Layout.fillWidth: true
        //? Only the note takes the spare height, readings stay at the top
        Layout.fillHeight: sensors.isEmpty
        Layout.alignment: Qt.AlignTop
        showPower: false
    }
}

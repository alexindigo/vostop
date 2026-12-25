import QtQuick
import QtQuick.Layouts
import Vostop
import Top

//? Temperatures, power and battery, as far as this machine has them
ColumnLayout {
    id: root

    //? Off when the owner already shows the package power
    property bool showPower: true
    //? Only the note is shown, without any reading or battery
    readonly property bool isEmpty: !SensorsMonitor.sensorsAvailable && processor.isEmpty && cores.isEmpty && battery.isEmpty

    spacing: Theme.gap / 2

    WidgetHost {
        objectName: "noSensors"
        Layout.fillWidth: true
        Layout.fillHeight: root.isEmpty
        visible: !SensorsMonitor.sensorsAvailable
        widget: "EmptyState"
        modelData: ({ text: qsTr("no sensors found") })
    }
    StatView {
        id: processor
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: !processor.isEmpty
        stats: root.showPower ? ["sensors.cpu", "sensors.power"] : ["sensors.cpu"]
    }
    StatView {
        id: cores
        objectName: "coreTemperatures"
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: !cores.isEmpty
        stats: ["sensors.cores"]
        maxColumns: 4
    }
    StatView {
        id: battery
        objectName: "battery"
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: !battery.isEmpty
        stats: ["battery.charge", "battery.power", "battery.state"]
    }
}

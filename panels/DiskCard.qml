import QtQuick
import QtQuick.Layouts
import Vostop
import Top

//? Mounts with usage and transfer rates
PanelFrame {
    id: root

    property string panelTitle: qsTr("Disks")
    readonly property real minimumWidth: 240
    //? Mounts to show before the list scrolls by itself; 0 shows them all
    property int visibleMounts: 4

    title: qsTr("Disks")
    icon: "disk"
    detail: DiskMonitor.mounts.length > 0 ? qsTr("Mounts: %1").arg(DiskMonitor.mounts.length) : ""

    MountView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: implicitHeight
        visibleMounts: root.visibleMounts
    }
    PressureRow {
        Layout.fillWidth: true
        label: qsTr("I/O PSI")
        valid: DiskMonitor.ioPressureValid
        some: DiskMonitor.ioPressureSome
        full: DiskMonitor.ioPressureFull
    }
}

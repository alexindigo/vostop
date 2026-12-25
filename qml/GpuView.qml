pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Vostop
import Top
import "logic/StatCatalog.js" as StatCatalog

//? Every graphics device with the readings its driver gives
ColumnLayout {
    id: root

    //? Off when the owner already names a single device
    property bool showNames: true

    spacing: Theme.gap

    Repeater {
        //? A count, so a tick keeps the rows
        model: GpuMonitor.gpus.length

        delegate: ColumnLayout {
            id: device

            required property int index
            readonly property var reading: GpuMonitor.gpus[device.index]

            objectName: "gpu" + device.index
            spacing: 4

            WidgetHost {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                visible: root.showNames
                widget: "InfoRow"
                modelData: ({ title: StatCatalog.gpuDetail(device.reading) })
            }
            StatView {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                rows: StatCatalog.gpuDeviceRows(device.reading)
            }
        }
    }

    WidgetHost {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: GpuMonitor.gpus.length === 0
        widget: "EmptyState"
        modelData: ({ text: qsTr("no supported GPU detected") })
    }
}

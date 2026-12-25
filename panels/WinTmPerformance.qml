pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Vostop

//? Performance page: meters beside their histories, groups of numbers, and a
//? status line. Extra height goes to the charts.
ColumnLayout {
    id: root

    property string panelTitle: qsTr("Win-TM Performance")
    readonly property real minimumWidth: 320

    spacing: Theme.gap

    readonly property var groups: [
        { title: qsTr("Memory"), icon: "memory", stats: ["mem.used", "mem.available", "mem.cached", "mem.free"], empty: qsTr("no data yet") },
        { title: qsTr("GPU"), icon: "gpu", stats: ["gpu.usage", "gpu.memActivity", "gpu.memory", "gpu.power"], empty: qsTr("no supported GPU detected") },
        { title: qsTr("Disk"), icon: "disk", stats: ["disk.usage", "disk.read", "disk.write", "disk.activity"], empty: qsTr("no mounts") },
        { title: qsTr("Network"), icon: "network", stats: ["net.rates"], empty: qsTr("not connected") }
    ]

    //? Both meters are as wide as the wider one
    readonly property real meterWidth: Math.max(cpuMeter.implicitWidth, memMeter.implicitWidth)
    //? Many cores get at most half the width
    readonly property real meterLimit: root.width / 2

    component MeterFrame: PanelFrame {
        id: meterFrame

        required property string metric

        Layout.fillHeight: true

        MeterView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 0
            metric: meterFrame.metric
            detailed: true
            reading: false
        }
    }

    component HistoryFrame: PanelFrame {
        id: historyFrame

        required property var series

        Layout.fillWidth: true
        Layout.fillHeight: true

        HistoryView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            series: historyFrame.series
        }
    }

    GridLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        columns: 2
        columnSpacing: Theme.gap
        rowSpacing: Theme.gap

        MeterFrame {
            id: cpuMeter
            objectName: "cpuMeter"
            Layout.preferredWidth: root.meterWidth
            Layout.maximumWidth: root.meterLimit
            title: qsTr("CPU")
            value: Resources.statText("cpu.usage")
            metric: "cpu"
        }
        HistoryFrame {
            title: qsTr("CPU History")
            series: ["cpu"]
        }
        MeterFrame {
            id: memMeter
            objectName: "memMeter"
            Layout.preferredWidth: root.meterWidth
            Layout.maximumWidth: root.meterLimit
            title: qsTr("Memory")
            value: Resources.statText("mem.used")
            metric: "mem"
        }
        HistoryFrame {
            title: qsTr("Memory History")
            series: ["mem", "swap"]
        }
    }

    GridLayout {
        Layout.fillWidth: true
        Layout.fillHeight: false
        columns: root.width >= 480 ? 2 : 1
        uniformCellWidths: true
        columnSpacing: Theme.gap
        rowSpacing: Theme.gap

        Repeater {
            model: root.groups

            delegate: PanelFrame {
                id: group

                required property var modelData

                objectName: "group-" + group.modelData.icon
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 0
                title: group.modelData.title
                icon: group.modelData.icon

                StatView {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.alignment: Qt.AlignTop
                    stats: group.modelData.stats
                    emptyText: group.modelData.empty
                }
            }
        }
    }

    WidgetHost {
        Layout.fillWidth: true
        widget: "StatusBar"
        modelData: ({ cells: Resources.statCells(["proc.count", "cpu.usage", "mem.commit"]) })
    }
}

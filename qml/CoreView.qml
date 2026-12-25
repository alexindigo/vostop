pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Vostop
import Top
import "logic/Chart.js" as Chart

//? Load of every core: bars now, or a small history each
ColumnLayout {
    id: root

    property bool graphs: false
    //? Processor name and core count above
    property bool caption: false

    readonly property int coreCount: CpuMonitor.perCore.length
    readonly property string countText: qsTr("%1 logical processors").arg(root.coreCount)

    spacing: 4

    WidgetHost {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.caption
        widget: "InfoRow"
        modelData: ({ detail: CpuMonitor.cpuName, values: [{ text: root.countText }] })
    }

    WidgetHost {
        objectName: "coreBars"
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumWidth: 0
        visible: !root.graphs
        widget: "Equalizer"
        modelData: ({ values: CpuMonitor.perCore })
    }

    Loader {
        objectName: "coreGraphs"
        Layout.fillWidth: true
        visible: root.graphs
        active: root.graphs
        sourceComponent: GridLayout {
            id: grid
            columns: Chart.fittingColumns(grid.width, 64, grid.columnSpacing, Math.max(1, cores.count))
            uniformCellWidths: true
            columnSpacing: 4
            rowSpacing: 4

            Repeater {
                id: cores
                //? A count, so a tick keeps the charts
                model: CpuMonitor.coreHistories.length

                delegate: ColumnLayout {
                    id: core

                    required property int index

                    spacing: 1

                    HistoryGraph {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        samples: Chart.sampledCpu(CpuMonitor.coreHistories[core.index] ?? [], MemMonitor.history.length)
                        gridDivisions: 0
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: core.index
                        color: Theme.text2
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSmall
                    }
                }
            }
        }
    }
}

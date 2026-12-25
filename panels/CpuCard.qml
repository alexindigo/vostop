import QtQuick
import QtQuick.Layouts
import Vostop
import Top

//? Processor load now and over time, per core, with load average and up time
PanelFrame {
    id: root

    property string panelTitle: qsTr("CPU")
    readonly property real minimumWidth: 200
    //? Per core: a history each instead of bars
    property bool coreGrid: false

    title: qsTr("CPU")
    icon: "cpu"
    detail: CpuMonitor.cpuName
    value: Resources.statText("cpu.usage")
    controls: WidgetHost {
        objectName: "coreToggle"
        widget: "Button"
        modelData: ({ text: qsTr("Graphs"), description: qsTr("Show a history for every core"), checked: root.coreGrid })
        dispatch: () => root.coreGrid = !root.coreGrid
    }

    HistoryView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        series: ["cpu"]
    }
    CoreView {
        objectName: "cores"
        Layout.fillWidth: true
        Layout.fillHeight: false
        graphs: root.coreGrid
    }
    WidgetHost {
        Layout.fillWidth: true
        widget: "InfoRow"
        modelData: ({ detail: qsTr("%1 logical processors").arg(CpuMonitor.perCore.length),
            values: [{ text: CpuMonitor.freqText }] })
    }
    WidgetHost {
        Layout.fillWidth: true
        widget: "InfoRow"
        modelData: ({ detail: qsTr("Load %1").arg(Resources.statText("cpu.load")),
            values: [{ label: qsTr("Up"), text: Resources.statText("cpu.uptime") }] })
    }
    PressureRow {
        Layout.fillWidth: true
        valid: CpuMonitor.pressureValid
        some: CpuMonitor.pressureSome
        full: CpuMonitor.pressureFull
        history: CpuMonitor.pressureHistory
    }
}

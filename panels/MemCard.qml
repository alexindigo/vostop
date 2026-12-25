import QtQuick
import QtQuick.Layouts
import Vostop
import Top

//? Memory now and over time, what it is used for, and swap
PanelFrame {
    id: root

    property string panelTitle: qsTr("Memory")
    readonly property real minimumWidth: 200
    readonly property bool hasData: memory.hasData

    title: qsTr("Memory")
    icon: "memory"
    detail: root.hasData ? qsTr("%1 physical").arg(Resources.statText("mem.total")) : ""
    value: Resources.statText("mem.percent")

    WidgetHost {
        Layout.fillWidth: true
        widget: "ValueText"
        modelData: ({ text: root.hasData ? Resources.statText("mem.usage") : qsTr("no data yet") })
    }
    MemoryView {
        id: memory
        Layout.fillWidth: true
        Layout.fillHeight: false
    }
    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: false
        visible: MemMonitor.hasSwap
        spacing: 8

        WidgetHost {
            widget: "InfoRow"
            modelData: ({ detail: qsTr("Swap") })
        }
        WidgetHost {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            widget: "UsageBar"
            modelData: ({ fraction: MemMonitor.swapTotal > 0 ? MemMonitor.swapUsed / MemMonitor.swapTotal : 0,
                color: Theme.seriesSwap })
        }
        WidgetHost {
            widget: "InfoRow"
            modelData: ({ values: [{ text: Resources.statText("mem.swap") }] })
        }
    }
    WidgetHost {
        Layout.fillWidth: true
        visible: !MemMonitor.hasSwap
        widget: "InfoRow"
        modelData: ({ detail: qsTr("no swap configured") })
    }
    HistoryView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        series: ["mem", "swap"]
    }
    PressureRow {
        Layout.fillWidth: true
        valid: MemMonitor.pressureValid
        some: MemMonitor.pressureSome
        full: MemMonitor.pressureFull
        history: MemMonitor.pressureHistory
    }
}

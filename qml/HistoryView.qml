import QtQuick
import QtQuick.Layouts
import Vostop
import "logic/Chart.js" as Chart
import "logic/StatCatalog.js" as StatCatalog

//? Percentage histories in one chart: cpu, mem, swap. Captions name the
//? lines, the time they cover and the scale.
ColumnLayout {
    id: root

    property var series: ["cpu"]
    property bool captions: true

    readonly property var traces: StatCatalog.historySeries(root.series, Resources)
    readonly property bool several: root.traces.length > 1
    readonly property int seconds: Chart.windowSeconds(root.traces.length > 0 ? root.traces[0].samples.length : 0,
        Settings.pollIntervalMs)
    readonly property var tokens: Theme.tokens

    spacing: 4

    HistoryGraph {
        objectName: "historyGraph"
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: Theme.historyMinHeight
        Layout.preferredHeight: Theme.historyMinHeight
        series: root.traces.map(trace => trace.samples)
        seriesColors: root.traces.map(trace => root.tokens[trace.token])
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: false
        visible: root.captions
        spacing: 8

        WidgetHost {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: root.several
            widget: "Legend"
            modelData: ({ items: root.traces.map(trace => ({
                label: trace.label, value: trace.value, color: root.tokens[trace.token] })) })
        }
        WidgetHost {
            objectName: "historyCaption"
            Layout.fillWidth: !root.several
            Layout.minimumWidth: 0
            widget: "InfoRow"
            modelData: root.several
                ? ({ values: [{ text: qsTr("last %1 seconds").arg(root.seconds) }] })
                : ({ detail: qsTr("%1, last %2 seconds").arg(root.traces[0]?.label ?? "").arg(root.seconds),
                    values: [{ text: "0 - 100%" }] })
        }
    }
}

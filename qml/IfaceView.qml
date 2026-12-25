pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Vostop
import "logic/Chart.js" as Chart
import "logic/StatCatalog.js" as StatCatalog

//? Every shown network interface with its rates and its own history. "inline"
//? puts the rates beside the name, one interface per line; "stacked" puts
//? them below the chart, with interfaces side by side where they fit. Without
//? room beside the name the rates go below as well.
Item {
    id: root

    property string arrangement: "inline"

    readonly property bool stacked: root.arrangement === "stacked"
    readonly property bool ratesBelow: root.stacked || root.width < 300
    readonly property bool isEmpty: Resources.net.count === 0

    implicitWidth: root.isEmpty ? empty.implicitWidth : 200
    implicitHeight: root.isEmpty ? empty.implicitHeight : list.implicitHeight

    function rates(info) {
        return [
            { label: qsTr("Down"), text: info.down, swatch: Theme.seriesNetDown, sample: "99.9 MiB/s" },
            { label: qsTr("Up"), text: info.up, swatch: Theme.seriesNetUp, sample: "99.9 MiB/s" }
        ]
    }

    GridLayout {
        id: list
        anchors.fill: parent
        columns: root.stacked ? Chart.fittingColumns(root.width, 180, list.columnSpacing, Math.max(1, Resources.net.count)) : 1
        uniformCellWidths: true
        columnSpacing: Theme.gap
        rowSpacing: Theme.gap

        Repeater {
            //? A count, so a tick keeps the charts
            model: Resources.net.count

            delegate: ColumnLayout {
                id: iface

                required property int index
                readonly property var info: StatCatalog.ifaceInfo(Resources.net.rows[iface.index])

                objectName: "iface" + iface.index
                spacing: 4

                WidgetHost {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    widget: "InfoRow"
                    modelData: ({ title: iface.info.title, detail: iface.info.address,
                        values: root.ratesBelow ? [] : root.rates(iface.info) })
                }
                HistoryGraph {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 40
                    Layout.preferredHeight: 40
                    series: iface.info.histories
                    seriesColors: [Theme.seriesNetDown, Theme.seriesNetUp]
                    //? Both directions share a scale, never below 10 KiB/s
                    maxValue: Chart.historyScale(iface.info.histories, 10240, 1.1)
                }
                WidgetHost {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    visible: root.ratesBelow
                    widget: "Legend"
                    modelData: ({ items: root.rates(iface.info).map(rate => ({
                        label: rate.label, value: rate.text, color: rate.swatch })) })
                }
            }
        }
    }

    WidgetHost {
        id: empty
        anchors.fill: parent
        visible: root.isEmpty
        widget: "EmptyState"
        modelData: ({ text: qsTr("no active interfaces") })
    }
}

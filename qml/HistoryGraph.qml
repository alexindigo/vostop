import QtQuick
import Vostop

//? History graph for panels: keeps the property names panels use and hands
//? them to the editable HistoryGraph widget. Like before, it has no implicit
//? size of its own.
Item {
    id: root

    property list<double> samples: []
    property double maxValue: 100.0
    property color lineColor: Theme.seriesCpu
    property color gridColor: Theme.grid
    property int gridDivisions: 4
    property int verticalDivisions: 0 //? 0 = off (existing users unaffected)
    property list<var> series: [] //? optional multi-series: one samples-list per line (overrides samples)
    property list<color> seriesColors: [] //? parallel to series; empty -> all lineColor
    property bool showScreen: true //? off when the panel draws its own background

    WidgetHost {
        anchors.fill: parent
        widget: "HistoryGraph"
        modelData: ({
            samples: root.samples,
            series: root.series,
            seriesColors: root.seriesColors,
            maxValue: root.maxValue,
            lineColor: root.lineColor,
            gridColor: root.gridColor,
            gridDivisions: root.gridDivisions,
            verticalDivisions: root.verticalDivisions,
            showScreen: root.showScreen
        })
    }
}

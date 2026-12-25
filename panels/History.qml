import QtQuick
import QtQuick.Layouts
import Vostop

//? Percentage histories in one chart. Props:
//?   series     list of "cpu", "mem" and "swap"
//?   captions   false leaves out the texts below the chart
//?   coreBars   true puts the load of every core below them
//?   memoryBar  true puts what memory is used for below them
HistoryView {
    id: root

    property string panelTitle: qsTr("History")
    readonly property real minimumWidth: 160
    property bool coreBars: false
    property bool memoryBar: false

    Loader {
        Layout.fillWidth: true
        active: root.coreBars
        visible: root.coreBars
        sourceComponent: CoreView {}
    }
    Loader {
        Layout.fillWidth: true
        active: root.memoryBar
        visible: root.memoryBar
        sourceComponent: MemoryView {}
    }
}

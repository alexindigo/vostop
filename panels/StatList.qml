import QtQuick
import QtQuick.Layouts
import Vostop

//? Labeled numbers. Props:
//?   stats       stat names in order, such as "cpu.usage" or "mem.free"
//?   coreBars    true puts the load of every core above them
//?   maxColumns  rows flow into this many columns where they fit
//?   emptyText   shown while none of the stats has data
ColumnLayout {
    id: root

    property string panelTitle: qsTr("Statistics")
    readonly property real minimumWidth: 160
    property var stats: []
    property bool coreBars: false
    property int maxColumns: 1
    property string emptyText: qsTr("no data yet")

    spacing: Theme.gap / 2

    Loader {
        Layout.fillWidth: true
        active: root.coreBars
        visible: root.coreBars
        sourceComponent: CoreView {
            objectName: "cores"
            caption: true
        }
    }
    StatView {
        objectName: "statView"
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.alignment: Qt.AlignTop
        stats: root.stats
        maxColumns: root.maxColumns
        emptyText: root.emptyText
    }
    //? Rows stay together at the top
    Item { Layout.fillHeight: true }
}

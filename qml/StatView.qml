import QtQuick
import Vostop
import "logic/StatCatalog.js" as StatCatalog

//? Labeled numbers by stat name, or an empty state when none has data
Item {
    id: root

    property var stats: []
    //? Rows to show; by default those of `stats`
    property var rows: Resources.statRows(root.stats)
    property int maxColumns: 1
    property string emptyText: qsTr("no data yet")

    readonly property var tokens: Theme.tokens
    readonly property bool isEmpty: root.rows.length === 0

    implicitWidth: root.isEmpty ? empty.implicitWidth : list.implicitWidth
    implicitHeight: root.isEmpty ? empty.implicitHeight : list.implicitHeight

    WidgetHost {
        id: list
        objectName: "statRows"
        width: parent.width
        height: list.implicitHeight
        visible: !root.isEmpty
        widget: "StatRows"
        modelData: ({ rows: StatCatalog.colored(root.rows, root.tokens), maxColumns: root.maxColumns })
    }

    WidgetHost {
        id: empty
        objectName: "emptyState"
        anchors.fill: parent
        visible: root.isEmpty
        widget: "EmptyState"
        modelData: ({ text: root.emptyText })
    }
}

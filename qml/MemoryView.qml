import QtQuick
import QtQuick.Layouts
import Vostop

//? What memory is used for, as one bar with its legend. Hidden without data
ColumnLayout {
    id: root

    readonly property var segments: Resources.memorySegments()
    readonly property bool hasData: root.segments.length > 0

    visible: root.hasData
    spacing: Theme.gap / 2

    WidgetHost {
        objectName: "memoryBar"
        Layout.fillWidth: true
        widget: "StackedBar"
        modelData: ({ segments: root.segments })
    }
    WidgetHost {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        widget: "Legend"
        modelData: ({ items: root.segments })
    }
}

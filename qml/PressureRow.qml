import QtQuick
import QtQuick.Layouts
import Vostop
import "logic/StatCatalog.js" as StatCatalog

//? Pressure stall information of one resource. Hidden where the kernel does
//? not report it.
RowLayout {
    id: root

    property string label: qsTr("PSI")
    property bool valid: false
    property list<double> some: []
    property list<double> full: []
    //? Without samples there is only the text
    property list<double> history: []

    readonly property var tokens: Theme.tokens
    readonly property color ink: root.tokens[StatCatalog.pressureToken(root.some)]

    Layout.fillHeight: false
    visible: root.valid
    spacing: 8

    WidgetHost {
        Layout.fillWidth: root.history.length < 2
        widget: "InfoRow"
        modelData: ({ detail: root.label + " " + StatCatalog.pressureText(root.some, root.full), detailColor: root.ink })
    }
    HistoryGraph {
        Layout.fillWidth: true
        Layout.preferredHeight: 16
        Layout.minimumWidth: 0
        visible: root.history.length > 1
        samples: root.history
        lineColor: root.ink
        gridDivisions: 0
    }
}

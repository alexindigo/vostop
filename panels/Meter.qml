import Vostop

//? Level on a segment display. Props:
//?   metric    "cpu" or "mem"
//?   detailed  true draws one bar per core, or memory and swap
//?   reading   false leaves out the number
MeterView {
    id: root

    property string panelTitle: root.metric === "mem" ? qsTr("Memory meter") : qsTr("CPU meter")
    readonly property real minimumWidth: 80
}

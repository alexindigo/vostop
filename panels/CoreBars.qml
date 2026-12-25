import Vostop

//? Load of every core. Props:
//?   graphs   true shows a small history for each instead of bars
//?   caption  true adds the processor name and core count
CoreView {
    property string panelTitle: qsTr("Cores")
    readonly property real minimumWidth: 160
}

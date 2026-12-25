import Vostop

//? Temperatures, power and battery. Props:
//?   showPower  false leaves out the package power
SensorView {
    property string panelTitle: qsTr("Temps & Power")
    readonly property real minimumWidth: 200
}

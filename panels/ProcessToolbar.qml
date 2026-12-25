import Vostop

//? Controls for the process table anywhere in the layout. Props:
//?   items  "filter", "view", "hideKernel", "pause", "info" and "endTask" in
//?          the order to show; {"item": "view", "presentation": "menu"} makes it a menu
ProcessToolbarView {
    property string panelTitle: qsTr("Process controls")
}

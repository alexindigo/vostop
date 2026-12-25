import Vostop

//? Menus for a layout. Props:
//?   menus  [{"title": "View", "items": [{"text": "Grouped", "action":
//?          "proc.view", "arg": "grouped"}]}], with the action names of
//?          AppActions. What an action switches gets a check mark
MenuBarView {
    property string panelTitle: qsTr("Menu bar")
}

import Vostop

//? Processes in a table. Props:
//?   category  "all" follows the Grouped or Details choice; "apps",
//?             "background" and "system" list only those
//?   columns   ids in order: name, pid, cpu, memory, read, write, user,
//?             threads, state, ppid, gpu; empty shows all
ProcessTableView {
    property string panelTitle: qsTr("Process table")
    readonly property real minimumWidth: 320
}

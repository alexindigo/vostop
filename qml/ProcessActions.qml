pragma Singleton

import QtQuick
import Vostop
import Top
import "logic/ProcActions.js" as ProcActions

//? Ends processes and changes their priority. The process always comes from
//? the selection, never from the caller, and once a question is open it stays
//? about that process. The shell shows `pending` as a dialog.
QtObject {
    id: root

    //? {pid, name} the open question is about, else null
    property var pending: null
    //? Outcome of the last action, naming its process
    property var result: ({ text: "", failed: false })

    //? What really happens; tests put their own here
    property var send: (pid, signal) => ProcessModel.killProcess(pid, signal)
    property var apply: (pid, nice) => ProcessModel.renice(pid, nice)
    property var schedule: (action, delay) => laterComponent.createObject(root, { action: action, interval: delay })

    //? One timer per ended process, so ending another one changes nothing
    readonly property Component laterComponent: Component {
        Timer {
            id: later
            required property var action
            running: true
            onTriggered: {
                later.action()
                later.destroy()
            }
        }
    }

    //? `text` has the process id as %1 and the name as %2. The name goes in
    //? last, because it can contain anything
    function report(text, target, failed) {
        root.result = { text: text.arg(target.pid).arg(target.name), failed: failed }
    }

    function selectedTarget() {
        const target = ProcView.selectedTarget()
        return target.pid > 0 ? target : null
    }

    function requestEnd() {
        const target = root.pending === null ? root.selectedTarget() : null
        if (target === null)
            return
        ProcView.watchTarget(target.pid)
        root.pending = target
    }

    function cancelEnd() {
        root.pending = null
    }

    function confirmEnd() {
        const target = root.pending
        if (target === null)
            return
        root.pending = null
        if (!ProcView.isTargetRunning())
            root.report(qsTr("%2 (PID %1) had already exited."), target, false)
        else if (ProcActions.endTask(target.pid, root.send, root.schedule))
            root.report(qsTr("Asked %2 (PID %1) to end."), target, false)
        else
            root.report(qsTr("Could not end %2 (PID %1). It may have exited or belong to another user."), target, true)
    }

    function renice(value) {
        const target = root.selectedTarget()
        if (target === null)
            return
        if (ProcActions.renice(target.pid, value, root.apply))
            root.report(qsTr("Changed the priority of %2 (PID %1)."), target, false)
        else
            root.report(qsTr("Could not change the priority of %2 (PID %1). Raising it needs more rights."), target, true)
    }
}

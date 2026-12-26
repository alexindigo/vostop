pragma Singleton

import QtQuick
import Vostop
import Top
import "logic/ProcActions.js" as ProcActions

//? Ends processes and changes their priority. The process always comes from
//? the selection, never from the caller, and once a question is open it stays
//? about that very process. The shell shows `pending` as a dialog.
QtObject {
    id: root

    //? {pid, name, identity} the open question is about, else null
    property var pending: null

    //? What really happens and what came of it; tests put their own here
    property var send: (identity, name) => ProcessModel.endProcess(identity, name)
    property var apply: (identity, nice) => ProcessModel.reniceIdentity(identity, nice)
    property var outcome: ProcessModel.lastActionResult

    //? What was turned down here, until Top reports something newer
    property var refusal: null
    //? {text, failed} of the last action, naming its process
    readonly property var result: root.refusal ?? ProcActions.resultOf(root.outcome)

    onOutcomeChanged: root.refusal = null

    function selectedTarget() {
        const target = ProcView.selectedTarget()
        return ProcActions.isTarget(target) ? target : null
    }

    function requestEnd() {
        if (root.pending === null)
            root.pending = root.selectedTarget()
    }

    function cancelEnd() {
        root.pending = null
    }

    function confirmEnd() {
        const target = root.pending
        if (target === null)
            return
        root.pending = null
        root.send(target.identity, target.name)
    }

    function renice(value) {
        const target = root.selectedTarget()
        if (target === null)
            return
        if (ProcActions.isNice(value))
            root.apply(target.identity, value)
        else
            root.refusal = {
                text: qsTr("Could not change the priority of %4 (PID %1). It goes from %2 to %3.").arg(target.pid)
                    .arg(ProcActions.lowestNice).arg(ProcActions.highestNice).arg(target.name),
                failed: true
            }
    }
}

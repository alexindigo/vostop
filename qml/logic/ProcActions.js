.pragma library

//? Checks and texts of the process actions. Top sends the signals, follows the
//? process until it exits and reports every step.

const lowestNice = -20
const highestNice = 19

//? {pid, name, identity}. The identity tells apart processes that had the same
//? id one after the other
function isTarget(target) {
    return Number.isInteger(target?.pid) && target.pid > 0
        && typeof target.identity === "string" && target.identity !== ""
}

function isNice(value) {
    return Number.isInteger(value) && value >= lowestNice && value <= highestNice
}

//? {text, failed} of ProcessModel.lastActionResult, which is empty before the
//? first action. The message begins with the name and goes in last, because
//? a name can contain anything
function resultOf(outcome) {
    if (!outcome?.message)
        return { text: "", failed: false }
    return { text: qsTr("%2 (PID %1)").arg(outcome.pid).arg(outcome.message), failed: outcome.ok === false }
}

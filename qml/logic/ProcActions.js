.pragma library

//? Steps of the process actions. What really happens is passed in:
//?   send(pid, signal) and apply(pid, nice) return whether it worked
//?   schedule(action, milliseconds) runs the action later

const terminateSignal = 15
const killSignal = 9
const graceMs = 3000
const lowestNice = -20
const highestNice = 19

function isProcess(pid) {
    return Number.isInteger(pid) && pid > 0
}

//? Asks the process to end, and ends it by force after the grace period.
//? False when the first signal could not be sent
function endTask(pid, send, schedule) {
    if (!isProcess(pid) || !send(pid, terminateSignal))
        return false
    schedule(() => send(pid, killSignal), graceMs)
    return true
}

function renice(pid, value, apply) {
    if (!isProcess(pid) || !Number.isInteger(value) || value < lowestNice || value > highestNice)
        return false
    return apply(pid, value)
}

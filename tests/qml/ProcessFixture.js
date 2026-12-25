.pragma library

//? A row of a process list with every role the table reads
function process(pid, category, changes) {
    return Object.assign({
        isHeader: false, category: category, pid: pid, name: "process" + pid, cpuPct: 0, memBytes: 0, readRate: -1, writeRate: -1,
        user: "user", threads: 1, processState: "S", ppid: 1, gpuPct: -1
    }, changes)
}

function heading(category) {
    return process(0, category, { isHeader: true, name: "", user: "", processState: "" })
}

//? The detail properties of ProcessModel
function detail(changes) {
    return Object.assign({
        detailValid: true, detailStatus: "Running", detailThreads: 1, detailPpid: 7740, detailParent: "make",
        detailElapsed: "00:03:41", detailMemBytes: 640 * 1048576
    }, changes)
}

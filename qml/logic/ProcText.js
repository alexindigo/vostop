.pragma library
.import "Format.js" as Format

//? What the process views show: columns, cell texts, section names, orders and
//? the lines about the selected process.

const unknown = "-"

//? id     name of the reading, also its sort key
//? role   role of the list that holds it
//? sample widest text to expect
//? grow   share of spare width, for columns with descriptive text
function allColumns() {
    return [
        { id: "name", role: "name", label: qsTr("Name"), sample: "a-process-name-16", grow: 3, strong: true },
        { id: "pid", role: "pid", label: qsTr("PID"), sample: "4194304", numeric: true },
        { id: "cpu", role: "cpuPct", label: qsTr("CPU %"), sample: "1000.0", numeric: true, strong: true, heat: true },
        { id: "memory", role: "memBytes", label: qsTr("Memory"), sample: "1023 MiB", numeric: true, strong: true },
        { id: "read", role: "readRate", label: qsTr("Read/s"), sample: "1023 KiB/s", numeric: true },
        { id: "write", role: "writeRate", label: qsTr("Write/s"), sample: "1023 KiB/s", numeric: true },
        { id: "user", role: "user", label: qsTr("User"), sample: "username", grow: 1 },
        { id: "threads", role: "threads", label: qsTr("Threads"), sample: "9999", numeric: true },
        { id: "state", role: "processState", label: qsTr("State"), sample: "S" },
        { id: "ppid", role: "ppid", label: qsTr("PPID"), sample: "4194304", numeric: true },
        { id: "gpu", role: "gpuPct", label: qsTr("GPU %"), sample: "100.0", numeric: true }
    ]
}

//? Columns in the order asked for, or all of them. GPU use only while it is
//? being read
function columns(ids, gpuAvailable) {
    const known = allColumns()
    const wanted = ids && ids.length > 0
        ? ids.map(id => known.find(column => column.id === id)).filter(column => column !== undefined) : known
    return wanted.filter(column => column.id !== "gpu" || gpuAvailable)
}

function cellText(id, value) {
    switch (id) {
    case "cpu":
        return Number(value).toFixed(1)
    case "gpu":
        return value < 0 ? unknown : Number(value).toFixed(1)
    case "memory":
        return Format.joined(Format.bytes(value))
    case "read":
    case "write":
        return value < 0 ? unknown : Format.joined(Format.rate(value))
    default:
        return String(value)
    }
}

//? -- Order ----------------------------------------------------------------

//? Choosing the current reading again turns the order around
function nextOrder(current, key) {
    return { key: key, descending: current.key === key ? !current.descending : true }
}

//? The order all sections share, or an empty key
function commonOrder(sections) {
    const first = sections[0]
    const shared = first !== undefined
        && sections.every(section => section.sortKey === first.sortKey && section.sortDescending === first.sortDescending)
    return shared ? { key: first.sortKey, descending: first.sortDescending } : { key: "", descending: true }
}

//? Entries of a sort menu, the current one says when it is ascending
function sortOptions(order, gpuAvailable) {
    return columns([], gpuAvailable).map(column => ({
        id: column.id,
        label: column.id === order.key && !order.descending ? qsTr("%1, ascending").arg(column.label) : column.label
    }))
}

//? -- Sections -------------------------------------------------------------

function sectionTitle(category) {
    return [qsTr("Apps"), qsTr("Background"), qsTr("System")][category] ?? ""
}

function sectionHeadings(sections) {
    return sections.map(section => ({
        category: section.category, row: section.row, collapsed: section.collapsed,
        title: qsTr("%1 (%2)").arg(sectionTitle(section.category)).arg(Format.count(section.count))
    }))
}

//? -- States ---------------------------------------------------------------

function summary(processes, threads, paused) {
    const counts = qsTr("%1 processes, %2 threads").arg(Format.count(processes)).arg(Format.count(threads))
    return paused ? qsTr("%1, paused").arg(counts) : counts
}

//? Why a list shows no process; empty while it shows some
function emptyText(matching, filtered, paused, total) {
    if (matching > 0)
        return ""
    if (total === 0 && paused)
        return qsTr("Paused. No processes listed.")
    return filtered && total > 0 ? qsTr("no matching processes") : qsTr("no processes")
}

//? Empty without a process
function processTitle(pid, name) {
    if (pid === 0)
        return ""
    return name !== "" ? qsTr("%2, PID %1").arg(pid).arg(name) : qsTr("PID %1").arg(pid)
}

//? Details of the selected process on one line. `process` has the detail
//? properties of ProcessModel
function detailFacts(process, state) {
    if (!process.detailValid)
        return state === "gone" ? "" : qsTr("Reading details...")
    const facts = []
    if (process.detailStatus !== "" && state !== "gone")
        facts.push(process.detailStatus)
    facts.push(qsTr("threads: %1").arg(process.detailThreads))
    facts.push(process.detailParent !== ""
        ? qsTr("PPID %1 (%2)").arg(process.detailPpid).arg(process.detailParent) : qsTr("PPID %1").arg(process.detailPpid))
    if (process.detailElapsed !== "")
        facts.push(qsTr("elapsed %1").arg(process.detailElapsed))
    if (process.detailMemBytes > 0)
        facts.push(Format.joined(Format.bytes(process.detailMemBytes)))
    return facts.join(", ")
}

const shownFiles = 8

//? `known` once the files of the selected process were read, even when it has
//? none. `error` says why they could not be
function openFilesText(files, known, error) {
    if (error)
        return qsTr("Open files: %1").arg(error)
    if (!known)
        return qsTr("Reading open files...")
    if (files.length === 0)
        return qsTr("Open files: none")
    const text = qsTr("Open files (%1): %2").arg(files.length).arg(files.slice(0, shownFiles).join(", "))
    return files.length > shownFiles ? text + ", ..." : text
}

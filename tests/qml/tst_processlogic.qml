import QtQuick
import QtTest
import "../../qml/logic/ProcActions.js" as ProcActions
import "../../qml/logic/ProcText.js" as ProcText
import "ProcessFixture.js" as Fixture

//? Texts, orders and action steps of the process views
TestCase {
    id: testCase
    name: "ProcessLogic"

    function ids(columns) {
        return columns.map(column => column.id)
    }

    function test_columns() {
        const all = ids(ProcText.columns([], true))
        compare(all.length, 11)
        for (const id of ["pid", "read", "write", "gpu"])
            verify(all.includes(id), id)
        verify(!ids(ProcText.columns([], false)).includes("gpu"))
        compare(ids(ProcText.columns(["cpu", "nonsense", "gpu", "name"], false)), ["cpu", "name"])
        compare(ids(ProcText.columns(undefined, false)).length, 10)
    }

    function test_cellText_data() {
        return [
            { tag: "cpu", id: "cpu", value: 12.84, text: "12.8" },
            { tag: "idle is a reading", id: "cpu", value: 0, text: "0.0" },
            { tag: "memory", id: "memory", value: 640 * 1048576, text: "640 MiB" },
            { tag: "no transfer", id: "read", value: 0, text: "0 B/s" },
            { tag: "unknown transfer", id: "write", value: -1, text: "-" },
            { tag: "no gpu use", id: "gpu", value: 0, text: "0.0" },
            { tag: "unknown gpu use", id: "gpu", value: -1, text: "-" },
            { tag: "id without separators", id: "pid", value: 4194304, text: "4194304" },
            { tag: "name", id: "name", value: "make", text: "make" }
        ]
    }

    function test_cellText(data) {
        compare(ProcText.cellText(data.id, data.value), data.text)
    }

    function test_orders() {
        compare(ProcText.nextOrder({ key: "cpu", descending: true }, "cpu"), { key: "cpu", descending: false })
        compare(ProcText.nextOrder({ key: "cpu", descending: false }, "name"), { key: "name", descending: true })
        const cpu = { sortKey: "cpu", sortDescending: true }
        compare(ProcText.commonOrder([cpu, cpu]), { key: "cpu", descending: true })
        compare(ProcText.commonOrder([cpu, { sortKey: "cpu", sortDescending: false }]).key, "")
        compare(ProcText.commonOrder([]).key, "")
        const options = ProcText.sortOptions({ key: "name", descending: false }, false)
        compare(options.length, 10)
        verify(options[0].label !== ProcText.sortOptions({ key: "name", descending: true }, false)[0].label)
    }

    function test_sectionHeadings() {
        const headings = ProcText.sectionHeadings([{ category: 2, row: 4, count: 0, collapsed: true, sortKey: "cpu" }])
        compare(headings, [{ category: 2, row: 4, collapsed: true, title: "System (0)" }])
        compare(ProcText.sectionTitle(7), "")
    }

    function test_emptyText() {
        compare(ProcText.emptyText(3, true, true, 0), "")
        compare(ProcText.emptyText(0, true, false, 400), "no matching processes")
        compare(ProcText.emptyText(0, false, false, 0), "no processes")
        verify(ProcText.emptyText(0, false, true, 0).startsWith("Paused"))
        compare(ProcText.emptyText(0, true, true, 400), "no matching processes")
        verify(ProcText.summary(412, 2931, true).endsWith("paused"))
        verify(!ProcText.summary(412, 2931, false).includes("paused"))
    }

    function test_details() {
        compare(ProcText.detailFacts(Fixture.detail(), "running"), "Running, threads: 1, PPID 7740 (make), elapsed 00:03:41, 640 MiB")
        compare(ProcText.detailFacts(Fixture.detail({ detailParent: "", detailElapsed: "", detailMemBytes: 0 }), "gone"),
            "threads: 1, PPID 7740")
        verify(ProcText.detailFacts(Fixture.detail({ detailValid: false }), "running").startsWith("Reading"))
        compare(ProcText.detailFacts(Fixture.detail({ detailValid: false }), "gone"), "")
    }

    function test_openFilesText_data() {
        return [
            { tag: "no reply", files: [], known: false, text: "Open files: unavailable" },
            { tag: "empty reply", files: [], known: true, text: "Open files: none that can be read" },
            { tag: "files", files: ["/a", "/b"], known: true, text: "Open files (2): /a, /b" },
            { tag: "more than fit", files: ["/0", "/1", "/2", "/3", "/4", "/5", "/6", "/7", "/8"], known: true,
              text: "Open files (9): /0, /1, /2, /3, /4, /5, /6, /7, ..." }
        ]
    }

    function test_openFilesText(data) {
        compare(ProcText.openFilesText(data.files, data.known), data.text)
    }

    function test_endTask() {
        const sent = []
        const later = []
        const send = (pid, signal) => { sent.push([pid, signal]); return true }
        verify(ProcActions.endTask(42, send, (action, delay) => later.push([action, delay])))
        compare(sent, [[42, 15]])
        compare(later.length, 1)
        compare(later[0][1], 3000)
        later[0][0]()
        compare(sent, [[42, 15], [42, 9]])
    }

    function test_endTaskStopsAtAFailure() {
        const later = []
        verify(!ProcActions.endTask(42, () => false, action => later.push(action)))
        compare(later.length, 0)
        const sent = []
        for (const pid of [0, -1, undefined, null, "42", 1.5])
            verify(!ProcActions.endTask(pid, value => { sent.push(value); return true }, action => later.push(action)))
        compare(sent, [])
        compare(later.length, 0)
    }

    function test_renice() {
        const applied = []
        const apply = (pid, nice) => { applied.push([pid, nice]); return true }
        verify(ProcActions.renice(42, -20, apply))
        verify(ProcActions.renice(42, 19, apply))
        for (const value of [-21, 20, 1.5, undefined, "5"])
            verify(!ProcActions.renice(42, value, apply))
        verify(!ProcActions.renice(0, 5, apply))
        verify(!ProcActions.renice(42, 5, () => false))
        compare(applied, [[42, -20], [42, 19]])
    }
}

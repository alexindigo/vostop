import QtQuick
import QtTest
import Vostop
import VostopTest
import Top
import "../../qml/logic/Format.js" as Format
import "../qml/LayoutFixture.js" as Fixture

//? Readings from the kernel to the panels, compared with the kernel itself.
//? Changing values are read before and after a tick, and what the panels show
//? must lie between. Only reads: no traffic and no process actions.
Item {
    id: scene
    width: 900
    height: 700

    PanelLayout {
        id: layout
        anchors.fill: parent
        tree: Fixture.box("cols", [
            Fixture.node({ source: "History", props: { series: ["cpu"] } }),
            Fixture.node({ source: "StatList", grow: 0, props: { stats: ["mem.total"] } }),
            Fixture.node({ source: "IfaceList", props: { totals: true } }),
            Fixture.node({ source: "StatusBar", grow: 0, props: { cells: ["proc.count"] } })])
    }

    //? The interfaces come last in a tick, and with every tick
    SignalSpy {
        id: ticks
        target: NetIfacesModel
        signalName: "modelReset"
    }

    TestCase {
        name: "Live"
        when: windowShown

        readonly property int usualInterval: 1000

        function initTestCase() {
            verify(ticks.valid)
            Settings.pollIntervalMs = usualInterval
            Settings.pauseProcList = false
            Settings.procFilterKernel = false
            tryVerify(() => ["historyGraph", "statRows", "statusBar"].every(name => findChild(layout, name) !== null), 10000)
            tryVerify(() => ticks.count >= 2, 20000)
        }

        function init() {
            failOnWarning(/TypeError|ReferenceError|Unable to assign|[Bb]inding loop/)
        }

        function cleanup() {
            Settings.pollIntervalMs = usualInterval
        }

        //? A whole tick that begins from now on. The first to end may have
        //? begun earlier
        function waitForTick() {
            const start = ticks.count
            tryVerify(() => ticks.count >= start + 2, 20000)
        }

        //? Runs `probe` before and after a tick that began in between
        function around(probe) {
            wait(0)
            const before = probe()
            waitForTick()
            return { before: before, after: probe() }
        }

        //? What the chart widget itself was given
        function chartSamples() {
            const graph = findChild(layout, "historyGraph")
            for (let i = 0; i < graph.children.length; ++i) {
                if (graph.children[i].widget === "HistoryGraph")
                    return graph.children[i].item.modelData.series[0]
            }
            return []
        }

        function test_memoryTotal() {
            const total = LiveProbe.memTotal()
            verify(total > 0)
            compare(Resources.mem.total, total)
            const value = Format.bytes(total)
            const rows = findChild(layout, "statRows").item
            compare(findChild(findChild(rows, "row0"), "value").text, value.value)
        }

        //? Not fewer than ran all the time, not more than there were at first
        //? plus those started since
        function test_processCount() {
            const seen = around(() => LiveProbe.processes())
            const counted = ProcessModel.totalProcs
            const label = findChild(findChild(layout, "cell0"), "text").text
            compare(label, Resources.statCells(["proc.count"])[0].text)
            const number = counted.toLocaleString(Qt.locale(), "f", 0)
            verify(label.endsWith(" " + number), label + " ends with " + number)
            const first = Object.keys(seen.before.pids)
            const steady = first.filter(pid => seen.after.pids[pid] === true).length
            const most = first.length + seen.after.forks - seen.before.forks
            verify(steady > 0)
            verify(counted >= steady && counted <= most, steady + " <= " + counted + " <= " + most)
        }

        //? Text of a named item inside a named part of the layout, undefined
        //? while there is none
        function shownText(part, name) {
            const host = findChild(layout, part)
            const label = host ? findChild(host, name) : null
            return label?.text
        }

        function interfaceNames() {
            return Array.from(Resources.net.rows, row => row.name)
        }

        function amount(bytes) {
            return Format.joined(Format.bytes(bytes))
        }

        //? The rows are read once, and places are found by name: every read of
        //? the list gives new objects, so a row is never identical to itself
        function test_interfaceTotals() {
            tryVerify(() => Resources.net.count > 0 || ticks.count > 5, 20000)
            if (Resources.net.count === 0)
                skip("no active interface")
            tryVerify(() => interfaceNames().every((name, place) => shownText("iface" + place, "title") === name), 10000)
            tryVerify(() => shownText("netTotal", "value0") !== undefined, 10000)
            const names = interfaceNames()
            const seen = around(() => names.map(name => LiveProbe.netCounters(name)))
            const rows = Array.from(Resources.net.rows)
            for (let i = 0; i < names.length; ++i) {
                const place = rows.findIndex(row => row.name === names[i])
                verify(place >= 0, names[i] + " is still listed")
                for (const way of ["down", "up"]) {
                    const total = rows[place][way + "Total"]
                    const from = seen.before[i][way]
                    const to = seen.after[i][way]
                    verify(total >= from && total <= to, names[i] + " " + way + ": " + from + " <= " + total + " <= " + to)
                }
                verify(findChild(layout, "iface" + place), names[i] + " has a delegate")
                compare(shownText("iface" + place, "title"), names[i])
            }
            const sum = way => rows.reduce((all, row) => all + row[way + "Total"], 0)
            verify(findChild(layout, "netTotal").visible)
            compare(shownText("netTotal", "value0"), amount(sum("down")) + " down, " + amount(sum("up")) + " up")
        }

        //? Last by name, because it fills the history at a high rate
        function test_zChartFillsAndMovesOn() {
            const early = chartSamples().length
            verify(early > 0)
            Settings.pollIntervalMs = 100
            if (early < 120)
                tryVerify(() => chartSamples().length > early, 20000)
            tryVerify(() => chartSamples().length === 120, 120000)
            //? Equal readings are fine, as long as the chart has the newest
            waitForTick()
            compare(chartSamples().length, 120)
            compare(JSON.stringify(chartSamples()), JSON.stringify(Resources.cpu.history))
        }
    }
}

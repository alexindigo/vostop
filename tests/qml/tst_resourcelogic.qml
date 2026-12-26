import QtQuick
import QtTest
import "../../qml/logic/Chart.js" as Chart
import "../../qml/logic/Format.js" as Format
import "../../qml/logic/Peaks.js" as Peaks
import "../../qml/logic/StatCatalog.js" as StatCatalog
import "ResourceFixture.js" as Fixture

//? Formatting, peaks, chart scales and stats by name
TestCase {
    id: testCase
    name: "ResourceLogic"

    readonly property real mib: Fixture.mib
    readonly property real gib: Fixture.gib

    function row(name, top) {
        const rows = StatCatalog.statRows([name], top ?? Fixture.top())
        compare(rows.length, 1, name)
        return rows[0]
    }

    function test_bytes_data() {
        return [
            { tag: "zero", amount: 0, text: "0 B" },
            { tag: "bytes", amount: 1023, text: "1023 B" },
            { tag: "KiB", amount: 1024, text: "1 KiB" },
            { tag: "whole MiB", amount: 820.4 * 1048576, text: "820 MiB" },
            { tag: "GiB with a decimal", amount: 21.44 * 1073741824, text: "21.4 GiB" },
            { tag: "large GiB", amount: 196.3 * 1073741824, text: "196 GiB" },
            { tag: "rounds into the next unit", amount: 1048575, text: "1 MiB" },
            { tag: "never 100.0", amount: 99.97 * 1073741824, text: "100 GiB" },
            { tag: "TiB", amount: 2 * 1099511627776, text: "2.0 TiB" },
            { tag: "negative", amount: -5, text: "0 B" },
            { tag: "missing", amount: undefined, text: "0 B" }
        ]
    }

    function test_bytes(data) {
        compare(Format.joined(Format.bytes(data.amount)), data.text)
    }

    function test_rates() {
        compare(Format.joined(Format.rate(180 * 1024)), "180 KiB/s")
        compare(Format.joined(Format.rate(2.44 * mib)), "2.4 MiB/s")
        compare(Format.joined(Format.rate(0)), "0 B/s")
    }

    function test_usageSharesTheUnitOfTheTotal() {
        compare(Format.usage(300 * mib, 16 * gib), { value: "0.3 / 16.0", unit: "GiB" })
        compare(Format.usage(96.4 * gib, 196 * gib), { value: "96.4 / 196", unit: "GiB" })
        compare(Format.usage(0, 0), { value: "0 / 0", unit: "B" })
    }

    function test_smallFormats() {
        compare(Format.joined({ value: "21", unit: "%" }), "21%")
        compare(Format.joined({ value: "412", unit: "" }), "412")
        compare(Format.fraction(1, 4), 0.25)
        compare(Format.fraction(5, 4), 1)
        compare(Format.fraction(1, 0), 0)
        compare(Format.count(2931).replace(/\D/g, ""), "2931")
        compare(Format.splitUnit("3.1 GHz"), { value: "3.1", unit: "GHz" })
        compare(Format.splitUnit("fast"), { value: "fast", unit: "" })
        compare(Format.duration(59), "0m")
        compare(Format.duration(15127), "4h 12m")
        compare(Format.duration(3 * 86400 + 4 * 3600 + 60), "3d 4h")
    }

    function test_peaksOnlyRise() {
        const start = {}
        verify(Peaks.foldPeaks(start, { a: 5 }) === start, "below the floor nothing changes")
        compare(Peaks.peakOf(start, "a"), Peaks.floor)
        const higher = Peaks.foldPeaks(start, { a: Peaks.floor * 2, b: 1 })
        compare(higher, { a: Peaks.floor * 2 })
        compare(start, {})
        verify(Peaks.foldPeaks(higher, { a: Peaks.floor * 1.5 }) === higher)
    }

    function test_ratesByName() {
        const top = Fixture.top()
        compare(Peaks.diskRates(top.disk.mounts), { "disk.read": 4 * mib, "disk.write": 1024 })
        compare(Peaks.netRates(top.net.rows)["net.down.wlan0"], 50 * mib)
        compare(Object.keys(Peaks.netRates(top.net.rows)).length, 4)
    }

    function test_eachDeviceCountsOnce_data() {
        const mount = (dev, ioRead, ioWrite) => ({ dev: dev, ioRead: ioRead * mib, ioWrite: ioWrite * mib })
        return [
            { tag: "alias", mounts: [mount("/dev/a", 200, 10), mount("/dev/a", 200, 10)], read: 200, write: 10 },
            { tag: "alias mounted just now", mounts: [mount("/dev/a", 0, 0), mount("/dev/a", 200, 10)], read: 200, write: 10 },
            { tag: "each direction on its own", mounts: [mount("/dev/a", 200, 0), mount("/dev/a", 0, 10)], read: 200, write: 10 },
            { tag: "other device", mounts: [mount("/dev/a", 200, 10), mount("/dev/b", 50, 5), mount("/dev/a", 200, 10)],
                read: 250, write: 15 },
            { tag: "no device name", mounts: [mount("", 20, 1), mount("", 20, 1), mount(undefined, 20, 1)], read: 60, write: 3 },
            { tag: "no mounts", mounts: [], read: 0, write: 0 }
        ]
    }

    function test_eachDeviceCountsOnce(data) {
        const before = JSON.stringify(data.mounts)
        compare(Peaks.diskRates(data.mounts), { "disk.read": data.read * mib, "disk.write": data.write * mib })
        compare(JSON.stringify(data.mounts), before, "the rows stay as they are")
    }

    //? What is shown, and the peak it is measured against, use the same total
    function test_sharedDeviceInTheStats() {
        const mounts = Fixture.top().disk.mounts.map(mount =>
            Object.assign({}, mount, { dev: "/dev/nvme0n1p2", ioRead: 200 * mib, ioWrite: 150 * mib }))
        const peaks = Peaks.foldPeaks({}, Peaks.diskRates(mounts))
        compare(peaks, { "disk.read": 200 * mib, "disk.write": 150 * mib })
        const top = Fixture.top({ disk: { mounts: mounts }, peaks: peaks })
        compare(Format.joined(row("disk.read", top)), "200 MiB/s")
        compare(Format.joined(row("disk.write", top)), "150 MiB/s")
        compare(row("disk.read", top).fraction, 1)
        compare(row("disk.write", top).fraction, 1)
        const slower = mounts.map(mount => Object.assign({}, mount, { ioRead: 50 * mib }))
        const later = Fixture.top({ disk: { mounts: slower }, peaks: Peaks.foldPeaks(peaks, Peaks.diskRates(slower)) })
        compare(row("disk.read", later).fraction, 0.25)
    }

    function test_cpuHistoryStartsWithMeasuredIntervals() {
        compare(Chart.sampledCpu([31], 0), [])
        compare(Chart.sampledCpu([31, 70, 10], 2), [70, 10])
        compare(Chart.sampledCpu([20, 40], 2), [20, 40])
        compare(Chart.sampledCpu([50], 2), [50])
        compare(StatCatalog.historySeries(["cpu"], Fixture.top())[0].samples, [2, 3])
    }

    function test_chartScaleHoldsEverySample() {
        compare(Chart.historyScale([[1, 200, 3], [50]], 10, 1.1), 200 * 1.1)
        compare(Chart.historyScale([[1], [2]], 10, 1.1), 10)
        compare(Chart.historyScale([undefined, []], 10, 1.1), 10)
        compare(Chart.historyScale([[200, 0], [500, 0]], 10, 1.1), 500 * 1.1, "an old peak counts while it is on screen")
        compare(Chart.historyScale([[NaN, 200, Infinity], [undefined, -500]], 10, 1.1), 200 * 1.1)
        compare(Chart.historyScale([[NaN, -Infinity]], 10, 1.1), 10)
        compare(Chart.windowSeconds(120, 1000), 120)
        compare(Chart.windowSeconds(120, 2000), 240)
        compare(Chart.fittingColumns(200, 60, 10, 8), 3)
        compare(Chart.fittingColumns(10, 60, 10, 8), 1)
        compare(Chart.fittingColumns(5000, 60, 10, 8), 8)
    }

    function test_everyStatWorks() {
        const top = Fixture.top()
        for (const name of StatCatalog.statNames()) {
            const rows = StatCatalog.statRows([name], top)
            verify(rows.length > 0, name)
            for (const entry of rows) {
                verify(entry.label !== "" && entry.label !== undefined, name)
                compare(typeof entry.value, "string", name)
                compare(typeof entry.unit, "string", name)
                verify(!/NaN|undefined|Infinity/.test(entry.label + entry.value + entry.unit), name + ": " + entry.value)
                if (entry.fraction !== undefined)
                    verify(entry.fraction >= 0 && entry.fraction <= 1 && entry.token !== undefined, name)
            }
        }
    }

    function test_values() {
        compare(StatCatalog.statText("cpu.usage", Fixture.top()), "21%")
        compare(StatCatalog.statText("cpu.speed", Fixture.top()), "3.1 GHz")
        compare(StatCatalog.statText("cpu.load", Fixture.top()), "1.24 0.96 0.80")
        compare(StatCatalog.statText("cpu.cores", Fixture.top()), "4")
        compare(StatCatalog.statText("mem.usage", Fixture.top()), "16.0 / 64.0 GiB")
        compare(StatCatalog.statText("mem.percent", Fixture.top()), "25%")
        compare(StatCatalog.statText("net.total", Fixture.top()), "3.0 GiB down, 5 MiB up")
        compare(row("mem.available").fraction, 0.75)
        compare(row("disk.usage").fraction, 0.5)
        compare(row("disk.activity").value, "40")
        compare(row("battery.state").value, "Discharging, 1h 30m")
    }

    function test_statsKeepTheirOrder() {
        const rows = StatCatalog.statRows(["mem.free", "cpu.usage", "no.such"], Fixture.top())
        compare(rows.map(entry => entry.label), ["Free", "Utilization", "no.such"])
        compare(rows[2].value, "unknown stat")
        compare(StatCatalog.statRows(["toString"], Fixture.top())[0].value, "unknown stat")
        compare(StatCatalog.statRows(undefined, Fixture.top()), [])
    }

    function test_statusCellsUseTheClearName() {
        const cells = StatCatalog.statCells(["proc.count", "cpu.usage", "mem.usage"], Fixture.top())
        compare(cells.map(cell => cell.text), ["Processes: 412", "CPU Usage: 21%", "Mem Usage: 16.0 / 64.0 GiB"])
    }

    function test_noDataGivesNoRow() {
        const nothing = Fixture.top({
            disk: { mounts: [] }, gpu: { gpus: [] }, net: { rows: [], count: 0, downTotal: 0, upTotal: 0 },
            mem: { total: 0, used: 0, commitLimit: 0, hasSwap: false },
            sensors: { sensorsAvailable: false, coreTemps: [], cpuWattsAvailable: false, batteryAvailable: false }
        })
        const names = StatCatalog.statNames().filter(name => /^(disk|gpu|net|sensors|battery)\./.test(name))
        compare(StatCatalog.statRows(names, nothing), [])
        compare(StatCatalog.statRows(["mem.used", "mem.usage", "mem.commit"], nothing), [])
        compare(StatCatalog.statRows(["mem.swap"], nothing)[0].value, "not configured")
        compare(StatCatalog.memorySegments(nothing.mem), [])
        compare(StatCatalog.statText("gpu.usage", nothing), "")
    }

    function test_memorySegmentsNeverOverlap() {
        const parts = StatCatalog.memorySegments(Fixture.top().mem)
        compare(parts.map(part => part.label), ["Used", "Cached", "Free"])
        compare(parts[0].fraction, 0.25)
        fuzzyCompare(parts[1].fraction, 1 - 16 / 64 - 30 / 64, 1e-9, "20 GiB do not fit, the rest does")
        compare(parts[1].value, "20.0 GiB")
        const full = StatCatalog.memorySegments({ total: 10, used: 10, free: 5, cached: 5 })
        compare(full.map(part => part.fraction), [1, 0, 0])
    }

    function test_memorySegmentsFillAtMostTheBar_data() {
        return [
            { tag: "all fit", mem: { total: 100, used: 40, free: 20, cached: 30 }, fractions: [0.4, 0.3, 0] },
            { tag: "cache exceeds the rest", mem: { total: 100, used: 40, free: 40, cached: 90 }, fractions: [0.4, 0.2, 0] },
            { tag: "free exceeds the total", mem: { total: 100, used: 40, free: 120, cached: 30 }, fractions: [0.4, 0, 0] },
            { tag: "used exceeds the total", mem: { total: 100, used: 120, free: 20, cached: 30 }, fractions: [1, 0, 0] },
            { tag: "nothing used", mem: { total: 100, used: 0, free: 100, cached: 0 }, fractions: [0, 0, 0] }
        ]
    }

    function test_memorySegmentsFillAtMostTheBar(data) {
        const parts = StatCatalog.memorySegments(data.mem)
        compare(parts.length, 3)
        parts.forEach((part, i) => fuzzyCompare(part.fraction, data.fractions[i], 1e-9, part.label))
        verify(parts.reduce((sum, part) => sum + part.fraction, 0) <= 1 + 1e-9)
    }

    function test_mounts() {
        const mounts = Fixture.top().disk.mounts
        const info = StatCatalog.mountInfo(mounts[0])
        compare(info.title, "/")
        compare(info.detail, "nvme0n1p2, ext4")
        compare(info.usage, "98.0 / 196 GiB")
        compare(info.read, "3.0 MiB/s")
        compare(info.token, "seriesDisk")
        compare(StatCatalog.mountInfo(mounts[1]).token, "dangerText")
        compare(StatCatalog.usageToken(76), "warn")
        compare(StatCatalog.mountInfo(undefined).title, "")
    }

    //? wlan0 reports no link speed and is measured against its peak
    function test_networkScales() {
        const rows = StatCatalog.statRows(["net.rates"], Fixture.top())
        compare(rows.length, 4)
        compare(rows[0].label, "wlan0 down")
        compare(rows[0].fraction, 0.5)
        compare(rows[2].fraction, 0.5)
        const faster = Fixture.top({ peaks: { "net.down.wlan0": 200 * mib } })
        compare(StatCatalog.statRows(["net.rates"], faster)[0].fraction, 0.25)
        compare(StatCatalog.ifaceInfo(undefined).histories, [[], []])
        compare(StatCatalog.ifaceInfo(Fixture.top().net.rows[0]).up, "1 KiB/s")
    }

    function test_graphicsReadings() {
        const gpus = Fixture.top().gpu.gpus
        compare(StatCatalog.gpuDeviceRows(gpus[0]).map(entry => entry.label), ["Usage", "Memory activity", "VRAM", "Power", "Temperature", "Clock"])
        compare(StatCatalog.gpuDeviceRows(gpus[1]).map(entry => entry.label), ["Usage"])
        compare(StatCatalog.gpuDeviceRows(undefined), [])
        compare(row("gpu.usage").value, "20")
        compare(row("gpu.memActivity").value, "3", "only devices that report it count")
        compare(row("gpu.power").fraction, 0.2)
        compare(StatCatalog.powerRow("Power", 5000, 0).fraction, undefined)
        compare(StatCatalog.gpuDetail(gpus[0]), "Big")
        compare(StatCatalog.gpuDetail(gpus[1]), "Small (approximate)")
        compare(StatCatalog.gpuDetail(null), "")
    }

    function test_warningsByLevel() {
        compare(StatCatalog.statRows(["sensors.cores"], Fixture.top()).map(entry => entry.tone), [undefined, "warn", "dangerText"])
        compare(row("battery.charge").tone, "dangerText")
        compare(StatCatalog.pressureToken([31]), "dangerText")
        compare(StatCatalog.pressureToken([30]), "warn")
        compare(StatCatalog.pressureText([1.24, 0, 0], [0, 0, 0]), "some 1.2%")
        compare(StatCatalog.pressureText([1.24, 0, 0], [0.5, 0, 0]), "some 1.2%, full 0.5%")
        compare(StatCatalog.pressureText([], []), "some 0.0%")
    }

    function test_colorsComeFromTheTheme() {
        const rows = StatCatalog.colored([{ label: "a", token: "hot", tone: "warn" }, { label: "b" }], { hot: "red", warn: "blue" })
        compare(rows[0].color, "red")
        compare(rows[0].valueColor, "blue")
        compare(rows[1].color, undefined)
    }

    function test_historySeries() {
        const top = Fixture.top()
        compare(StatCatalog.historySeries(["mem", "swap"], top).map(trace => trace.value), ["25%", "25%"])
        compare(StatCatalog.historySeries(["cpu", "nonsense"], top).length, 1)
        const noSwap = Fixture.top({ mem: Object.assign({}, top.mem, { hasSwap: false }) })
        compare(StatCatalog.historySeries(["mem", "swap"], noSwap).length, 1)
        compare(StatCatalog.historySeries(undefined, top), [])
    }

    function test_meterBars() {
        const top = Fixture.top()
        compare(StatCatalog.meterBars("cpu", false, top), [{ fraction: 0.21 }])
        compare(StatCatalog.meterBars("cpu", true, top).map(bar => bar.fraction), [0.1, 0.5, 1, 0])
        compare(StatCatalog.meterBars("mem", false, top), [{ fraction: 0.25 }])
        compare(StatCatalog.meterBars("mem", true, top).length, 2)
        const early = Fixture.top({ cpu: Object.assign({}, top.cpu, { perCore: [] }) })
        compare(StatCatalog.meterBars("cpu", true, early).length, 1)
    }
}

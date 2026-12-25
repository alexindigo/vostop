.pragma library
.import "Format.js" as Format
.import "Peaks.js" as Peaks
.import "Chart.js" as Chart

//? Everything the resource views show, built from live values by name. Layout
//? files use the stat names, so they are stable.
//?
//? `top` holds the live objects: cpu, mem, disk, gpu, sensors and procs are
//? the Top monitors, net has the shown interfaces and their totals, peaks the
//? highest rates. Only existing readings appear; a stat without data gives no
//? row.
//?
//? A row is {label, value, unit, fraction?, token?, tone?, title?}:
//?   fraction  0 to 1, only where there is a real scale
//?   token     theme color of its indicator
//?   tone      theme color of its value, for warnings
//?   title     label that is clear on its own, outside a titled group

function amountRow(label, amount, total, token) {
    return Object.assign({ label: label, fraction: Format.fraction(amount, total), token: token }, Format.bytes(amount))
}

function percentRow(label, percent, token) {
    return { label: label, value: String(Math.round(percent)), unit: "%", fraction: Format.fraction(percent, 100), token: token }
}

function rateRow(label, bytesPerSecond, scale, token) {
    return Object.assign({ label: label, fraction: Format.fraction(bytesPerSecond, scale), token: token }, Format.rate(bytesPerSecond))
}

function textRow(label, value, unit) {
    return { label: label, value: String(value), unit: unit ?? "" }
}

//? -- Memory ---------------------------------------------------------------

function memoryRow(label, amount, mem) {
    return mem.total > 0 ? [amountRow(label, amount, mem.total, "seriesMem")] : []
}

//? Parts of the memory bar. The kernel counts some cache as used, so cache
//? gets what used and free leave, and the parts never exceed the whole
function memorySegments(mem) {
    if (!(mem.total > 0))
        return []
    const used = Format.fraction(mem.used, mem.total)
    const free = Math.min(Format.fraction(mem.free, mem.total), 1 - used)
    const cached = Math.min(Format.fraction(mem.cached, mem.total), 1 - used - free)
    return [
        { label: qsTr("Used"), value: Format.joined(Format.bytes(mem.used)), fraction: used, token: "seriesMem" },
        { label: qsTr("Cached"), value: Format.joined(Format.bytes(mem.cached)), fraction: cached, token: "seriesCpu" },
        { label: qsTr("Free"), value: Format.joined(Format.bytes(mem.free)), fraction: 0, token: "track" }
    ]
}

//? -- Disks ----------------------------------------------------------------

function diskRows(disk, build) {
    return disk.mounts.length > 0 ? build(disk.mounts) : []
}

function rootUsage(mounts) {
    const root = mounts.find(mount => mount.mountpoint === "/")
    return root && root.total > 0 ? [amountRow(qsTr("Usage"), root.used, root.total, "seriesDisk")] : []
}

function usageToken(percent) {
    return percent > 90 ? "dangerText" : percent > 75 ? "warn" : "seriesDisk"
}

//? Texts and bar of one mount
function mountInfo(mount) {
    const data = mount ?? {}
    const device = String(data.dev ?? "").replace(/^\/dev\//, "")
    return {
        title: data.mountpoint || data.name || "",
        detail: [device, data.fstype].filter(text => text).join(", "),
        percent: (data.usedPercent ?? 0) + "%",
        fraction: Format.fraction(data.usedPercent ?? 0, 100),
        token: usageToken(data.usedPercent ?? 0),
        usage: Format.joined(Format.usage(data.used ?? 0, data.total ?? 0)),
        read: Format.joined(Format.rate(data.ioRead ?? 0)),
        write: Format.joined(Format.rate(data.ioWrite ?? 0))
    }
}

//? -- Network --------------------------------------------------------------

//? Rates against the link speed, or the highest rate so far where an
//? interface reports none
function netRows(net, peaks) {
    const rows = []
    for (const row of net.rows) {
        const scale = direction => row.linkSpeed > 0 ? row.linkSpeed : Peaks.peakOf(peaks, "net." + direction + "." + row.name)
        rows.push(rateRow(qsTr("%1 down").arg(row.name), row.downSpeed, scale("down"), "seriesNetDown"))
        rows.push(rateRow(qsTr("%1 up").arg(row.name), row.upSpeed, scale("up"), "seriesNetUp"))
    }
    return rows
}

function netTotals(net) {
    return qsTr("%1 down, %2 up").arg(Format.joined(Format.bytes(net.downTotal))).arg(Format.joined(Format.bytes(net.upTotal)))
}

function ifaceInfo(row) {
    const data = row ?? {}
    return {
        title: data.name ?? "",
        address: data.address ?? "",
        down: Format.joined(Format.rate(data.downSpeed ?? 0)),
        up: Format.joined(Format.rate(data.upSpeed ?? 0)),
        histories: [data.downHistory ?? [], data.upHistory ?? []]
    }
}

//? -- GPU ------------------------------------------------------------------

function powerRow(label, milliwatts, maximum) {
    const row = textRow(label, (milliwatts / 1000).toFixed(1), "W")
    if (maximum > 0) {
        row.fraction = Format.fraction(milliwatts, maximum)
        row.token = "seriesGpu"
    }
    return row
}

//? Rows of one device; readings a driver does not give are left out
function gpuDeviceRows(device) {
    const data = device ?? {}
    const rows = []
    if (data.util >= 0)
        rows.push(percentRow(qsTr("Usage"), data.util, "seriesGpu"))
    if (data.memUtil >= 0)
        rows.push(percentRow(qsTr("Memory activity"), data.memUtil, "seriesGpu"))
    if (data.memTotal > 0)
        rows.push(Object.assign({ label: qsTr("VRAM"), fraction: Format.fraction(data.memUsed, data.memTotal), token: "seriesGpu" },
            Format.usage(data.memUsed, data.memTotal)))
    if (data.powerMw > 0)
        rows.push(powerRow(qsTr("Power"), data.powerMw, data.powerMaxMw))
    if (data.temp > 0)
        rows.push(temperatureRow(qsTr("Temperature"), data.temp))
    if (data.clockMhz > 0)
        rows.push(textRow(qsTr("Clock"), data.clockMhz, "MHz"))
    return rows
}

function gpuDetail(device) {
    if (!device)
        return ""
    return device.approximate ? qsTr("%1 (approximate)").arg(device.name) : device.name
}

//? Mean over the devices that report the reading
function gpuMean(gpus, key, label) {
    const known = gpus.filter(gpu => gpu[key] >= 0)
    if (known.length === 0)
        return []
    return [percentRow(label, known.reduce((sum, gpu) => sum + gpu[key], 0) / known.length, "seriesGpu")]
}

function gpuMemory(gpus) {
    const known = gpus.filter(gpu => gpu.memTotal > 0)
    const total = known.reduce((sum, gpu) => sum + gpu.memTotal, 0)
    return total > 0 ? [amountRow(qsTr("Memory"), known.reduce((sum, gpu) => sum + gpu.memUsed, 0), total, "seriesGpu")] : []
}

function gpuPower(gpus) {
    const known = gpus.filter(gpu => gpu.powerMw > 0)
    if (known.length === 0)
        return []
    return [powerRow(qsTr("Power"), known.reduce((sum, gpu) => sum + gpu.powerMw, 0),
        known.reduce((sum, gpu) => sum + gpu.powerMaxMw, 0))]
}

//? -- Sensors --------------------------------------------------------------

function temperatureRow(label, celsius) {
    const row = textRow(label, Math.round(celsius), "°C")
    row.fraction = Format.fraction(celsius, 100)
    row.token = "hot"
    if (celsius >= 60)
        row.tone = celsius >= 80 ? "dangerText" : "warn"
    return row
}

function coreTemperatures(sensors) {
    const rows = []
    for (let i = 0; i < sensors.coreTemps.length; ++i)
        rows.push(temperatureRow(qsTr("Core %1").arg(i), sensors.coreTemps[i]))
    return rows
}

function batteryCharge(sensors) {
    const row = percentRow(qsTr("Battery"), sensors.batteryPct, sensors.batteryPct < 20 ? "dangerText" : "seriesMem")
    if (sensors.batteryPct < 20)
        row.tone = "dangerText"
    return row
}

function batteryState(sensors) {
    const time = sensors.batterySeconds > 0 ? Format.duration(sensors.batterySeconds) : ""
    return [sensors.batteryStatus, time].filter(text => text !== "").join(", ")
}

//? -- By name --------------------------------------------------------------

const stats = {
    "cpu.usage": top => [Object.assign(percentRow(qsTr("Utilization"), top.cpu.usage, "seriesCpu"), { title: qsTr("CPU Usage") })],
    "cpu.speed": top => top.cpu.freqText === "" ? []
        : [Object.assign({ label: qsTr("Speed") }, Format.splitUnit(top.cpu.freqText))],
    "cpu.load": top => [textRow(qsTr("Load average"),
        [top.cpu.load1, top.cpu.load5, top.cpu.load15].map(load => load.toFixed(2)).join(" "))],
    "cpu.uptime": top => [textRow(qsTr("Up time"), Format.duration(top.cpu.uptimeSec))],
    "cpu.cores": top => [textRow(qsTr("Logical processors"), top.cpu.perCore.length)],
    "cpu.handles": top => [textRow(qsTr("File handles"), Format.count(top.cpu.handles))],
    "proc.count": top => [textRow(qsTr("Processes"), Format.count(top.procs.totalProcs))],
    "proc.threads": top => [textRow(qsTr("Threads"), Format.count(top.procs.threadsTotal))],

    "mem.usage": top => top.mem.total > 0 ? [Object.assign({
        label: qsTr("Usage"), title: qsTr("Mem Usage"),
        fraction: Format.fraction(top.mem.used, top.mem.total), token: "seriesMem"
    }, Format.usage(top.mem.used, top.mem.total))] : [],
    "mem.percent": top => top.mem.total > 0
        ? [Object.assign(percentRow(qsTr("Usage"), top.mem.used * 100 / top.mem.total, "seriesMem"), { title: qsTr("Mem Usage") })] : [],
    "mem.total": top => top.mem.total > 0 ? [Object.assign({ label: qsTr("Total") }, Format.bytes(top.mem.total))] : [],
    "mem.used": top => memoryRow(qsTr("Used"), top.mem.used, top.mem),
    "mem.available": top => memoryRow(qsTr("Available"), top.mem.available, top.mem),
    "mem.cached": top => memoryRow(qsTr("Cached"), top.mem.cached, top.mem),
    "mem.free": top => memoryRow(qsTr("Free"), top.mem.free, top.mem),
    "mem.swap": top => !top.mem.hasSwap ? [textRow(qsTr("Swap"), qsTr("not configured"))] : [Object.assign({
        label: qsTr("Swap used"), fraction: Format.fraction(top.mem.swapUsed, top.mem.swapTotal), token: "seriesSwap"
    }, Format.usage(top.mem.swapUsed, top.mem.swapTotal))],
    "mem.commit": top => top.mem.commitLimit > 0 ? [Object.assign({
        label: qsTr("Commit charge"), title: qsTr("Commit Charge"),
        fraction: Format.fraction(top.mem.commitAS, top.mem.commitLimit), token: "seriesMem"
    }, Format.usage(top.mem.commitAS, top.mem.commitLimit))] : [],
    "mem.slab": top => memoryRow(qsTr("Kernel slab"), top.mem.kernelSlab, top.mem),

    "disk.usage": top => diskRows(top.disk, rootUsage),
    "disk.read": top => diskRows(top.disk, mounts => [rateRow(qsTr("Read"), Peaks.diskRates(mounts)["disk.read"],
        Peaks.peakOf(top.peaks, "disk.read"), "seriesDisk")]),
    "disk.write": top => diskRows(top.disk, mounts => [rateRow(qsTr("Write"), Peaks.diskRates(mounts)["disk.write"],
        Peaks.peakOf(top.peaks, "disk.write"), "seriesDisk")]),
    "disk.activity": top => diskRows(top.disk, mounts => [percentRow(qsTr("Activity"),
        mounts.reduce((most, mount) => Math.max(most, mount.ioActivity), 0), "seriesDisk")]),

    "net.rates": top => netRows(top.net, top.peaks),
    "net.total": top => top.net.count > 0 ? [textRow(qsTr("Transferred"), netTotals(top.net))] : [],

    "gpu.usage": top => gpuMean(top.gpu.gpus, "util", qsTr("Usage")),
    "gpu.memActivity": top => gpuMean(top.gpu.gpus, "memUtil", qsTr("Memory activity")),
    "gpu.memory": top => gpuMemory(top.gpu.gpus),
    "gpu.power": top => gpuPower(top.gpu.gpus),

    "sensors.cpu": top => top.sensors.sensorsAvailable
        ? [temperatureRow(top.sensors.cpuSensorName || qsTr("CPU"), top.sensors.cpuTemp)] : [],
    "sensors.cores": top => coreTemperatures(top.sensors),
    "sensors.power": top => top.sensors.cpuWattsAvailable
        ? [textRow(qsTr("Package power"), top.sensors.cpuWatts.toFixed(1), "W")] : [],
    "battery.charge": top => top.sensors.batteryAvailable ? [batteryCharge(top.sensors)] : [],
    "battery.power": top => top.sensors.batteryAvailable && top.sensors.batteryWatts >= 0
        ? [textRow(qsTr("Battery power"), top.sensors.batteryWatts.toFixed(1), "W")] : [],
    "battery.state": top => top.sensors.batteryAvailable && batteryState(top.sensors) !== ""
        ? [textRow(qsTr("Battery state"), batteryState(top.sensors))] : []
}

function statNames() {
    return Object.keys(stats)
}

//? Rows of the named stats in order. A name that does not exist stays visible,
//? so a typing mistake in a layout can be found
function statRows(names, top) {
    const rows = []
    for (const name of names ?? []) {
        if (statNames().includes(name))
            rows.push(...stats[name](top))
        else
            rows.push(textRow(String(name), qsTr("unknown stat")))
    }
    return rows
}

//? Value and unit of a stat as one text, empty without data
function statText(name, top) {
    const rows = statRows([name], top)
    return rows.length > 0 ? Format.joined(rows[0]) : ""
}

//? "CPU Usage: 21%" for each row
function statCells(names, top) {
    return statRows(names, top).map(row => ({ text: qsTr("%1: %2").arg(row.title ?? row.label).arg(Format.joined(row)) }))
}

//? Theme colors in place of their names
function colored(rows, tokens) {
    return rows.map(row => Object.assign({}, row, {
        color: row.token === undefined ? undefined : tokens[row.token],
        valueColor: row.tone === undefined ? undefined : tokens[row.tone]
    }))
}

//? -- Charts and meters ----------------------------------------------------

//? Percentage histories by name: cpu, mem and, where there is swap, swap
function historySeries(names, top) {
    const known = {
        cpu: () => ({ label: qsTr("Total CPU"), samples: Chart.sampledCpu(top.cpu.history, top.mem.history.length),
            token: "seriesCpu", value: statText("cpu.usage", top) }),
        mem: () => ({ label: qsTr("Memory"), samples: top.mem.history, token: "seriesMem", value: statText("mem.percent", top) }),
        swap: () => ({ label: qsTr("Swap"), samples: top.mem.swapHistory, token: "seriesSwap",
            value: Math.round(Format.fraction(top.mem.swapUsed, top.mem.swapTotal) * 100) + "%" })
    }
    return (names ?? []).filter(name => Object.keys(known).includes(name) && (name !== "swap" || top.mem.hasSwap))
        .map(name => known[name]())
}

//? Bars of a meter. In detail the processor has one per core, and memory a
//? second one for swap
function meterBars(metric, detailed, top) {
    if (metric === "mem") {
        const bars = [{ fraction: Format.fraction(top.mem.used, top.mem.total) }]
        if (detailed && top.mem.hasSwap)
            bars.push({ fraction: Format.fraction(top.mem.swapUsed, top.mem.swapTotal) })
        return bars
    }
    if (!detailed || top.cpu.perCore.length === 0)
        return [{ fraction: Format.fraction(top.cpu.usage, 100) }]
    const bars = []
    for (let i = 0; i < top.cpu.perCore.length; ++i)
        bars.push({ fraction: Format.fraction(top.cpu.perCore[i], 100) })
    return bars
}

//? -- Pressure (PSI) -------------------------------------------------------

function pressureText(some, full) {
    const text = qsTr("some %1%").arg((some[0] ?? 0).toFixed(1))
    return full.length > 0 && full[0] > 0 ? qsTr("%1, full %2%").arg(text).arg(full[0].toFixed(1)) : text
}

function pressureToken(some) {
    return some[0] > 30 ? "dangerText" : "warn"
}

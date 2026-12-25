.pragma library

//? Highest rates seen so far, by name. They scale a rate that has no known
//? maximum of its own.

//? 100 MiB/s: until something is faster, small rates stay small on the scale
const floor = 100 * 1048576

function peakOf(peaks, name) {
    return Math.max(floor, peaks[name] ?? 0)
}

//? A new map when a rate exceeds its peak, else the same one, so nothing that
//? depends on it is evaluated again
function foldPeaks(peaks, rates) {
    const higher = Object.keys(rates).filter(name => rates[name] > peakOf(peaks, name))
    if (higher.length === 0)
        return peaks
    const result = Object.assign({}, peaks)
    for (const name of higher)
        result[name] = rates[name]
    return result
}

//? Sum over the devices behind the mounts. Mounts of one device all report
//? its whole rate, except that a new mount starts with 0, so the highest
//? counts. Mounts without a device name count one by one.
function deviceTotal(mounts, direction) {
    const devices = new Map()
    let total = 0
    for (const mount of mounts) {
        if (mount.dev)
            devices.set(mount.dev, Math.max(devices.get(mount.dev) ?? 0, mount[direction]))
        else
            total += mount[direction]
    }
    devices.forEach(rate => total += rate)
    return total
}

function diskRates(mounts) {
    return {
        "disk.read": deviceTotal(mounts, "ioRead"),
        "disk.write": deviceTotal(mounts, "ioWrite")
    }
}

function netRates(interfaces) {
    const rates = {}
    for (const row of interfaces) {
        rates["net.down." + row.name] = row.downSpeed
        rates["net.up." + row.name] = row.upSpeed
    }
    return rates
}

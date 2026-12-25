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

function diskRates(mounts) {
    return {
        "disk.read": mounts.reduce((sum, mount) => sum + mount.ioRead, 0),
        "disk.write": mounts.reduce((sum, mount) => sum + mount.ioWrite, 0)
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

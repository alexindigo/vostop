.pragma library

const mib = 1048576
const gib = 1073741824

//? The live objects stat logic reads, with fixed values
function top(changes) {
    return Object.assign({
        cpu: {
            usage: 21, freqText: "3.1 GHz", load1: 1.236, load5: 0.96, load15: 0.8, uptimeSec: 15127,
            perCore: [10, 50, 100, 0], handles: 14208, history: [1, 2, 3]
        },
        mem: {
            total: 64 * gib, used: 16 * gib, available: 48 * gib, cached: 20 * gib, free: 30 * gib,
            hasSwap: true, swapTotal: 16 * gib, swapUsed: 4 * gib, commitAS: 8 * gib, commitLimit: 32 * gib,
            kernelSlab: gib, history: [25, 25], swapHistory: [25, 25]
        },
        disk: { mounts: [
            { mountpoint: "/", name: "root", dev: "/dev/nvme0n1p2", fstype: "ext4", used: 98 * gib, total: 196 * gib,
                usedPercent: 50, ioRead: 3 * mib, ioWrite: 1024, ioActivity: 5 },
            { mountpoint: "/home", name: "home", dev: "/dev/nvme0n1p3", fstype: "btrfs", used: 95 * gib, total: 100 * gib,
                usedPercent: 95, ioRead: mib, ioWrite: 0, ioActivity: 40 }] },
        net: {
            count: 2, downTotal: 3 * gib, upTotal: 5 * mib, rows: [
                { name: "wlan0", address: "192.168.1.42", linkSpeed: 0, downSpeed: 50 * mib, upSpeed: 1024,
                    downHistory: [1, 2], upHistory: [3, 4] },
                { name: "eth0", address: "10.0.0.2", linkSpeed: 10 * mib, downSpeed: 5 * mib, upSpeed: 0,
                    downHistory: [], upHistory: [] }]
        },
        gpu: { gpus: [
            { name: "Big", approximate: false, util: 10, memUtil: 3, memTotal: 16 * gib, memUsed: 4 * gib, powerMw: 20000,
                powerMaxMw: 100000, temp: 65, clockMhz: 1200 },
            { name: "Small", approximate: true, util: 30, memUtil: -1, memTotal: 0, memUsed: 0, powerMw: 0,
                powerMaxMw: 0, temp: 0, clockMhz: 0 }] },
        sensors: {
            sensorsAvailable: true, cpuSensorName: "Package id 0", cpuTemp: 58.4, coreTemps: [50, 61, 85],
            cpuWattsAvailable: true, cpuWatts: 18.25, batteryAvailable: true, batteryPct: 15, batteryWatts: 7.5,
            batterySeconds: 5400, batteryStatus: "Discharging"
        },
        procs: { totalProcs: 412, threadsTotal: 2931 },
        peaks: {}
    }, changes)
}

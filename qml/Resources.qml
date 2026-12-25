pragma Singleton

import QtQuick
import Vostop
import Top
import "logic/Peaks.js" as Peaks
import "logic/ProcText.js" as ProcText
import "logic/StatCatalog.js" as StatCatalog

//? Live values for resource views and panels, by stat name (StatCatalog.js).
//? The functions read the monitors while a binding calls them, so the binding
//? follows exactly the values it uses.
QtObject {
    id: root

    readonly property var cpu: CpuMonitor
    readonly property var mem: MemMonitor
    readonly property var disk: DiskMonitor
    readonly property var gpu: GpuMonitor
    readonly property var sensors: SensorsMonitor
    readonly property var procs: ProcessModel

    //? Shown interfaces: rows, count, downTotal, upTotal
    readonly property NetIfaceFilter net: NetIfaceFilter {
        sourceModel: NetIfacesModel
        hideDocker: Settings.netHideDocker
    }

    readonly property var tokens: Theme.tokens

    //? Highest rates of this session, kept while panels come and go
    property var peaks: ({})

    function statRows(names) {
        return StatCatalog.statRows(names, root)
    }

    function statText(name) {
        return StatCatalog.statText(name, root)
    }

    function statCells(names) {
        return StatCatalog.statCells(names, root)
    }

    //? Parts of the memory bar as [{label, value, fraction, color}]
    function memorySegments() {
        return StatCatalog.colored(StatCatalog.memorySegments(root.mem), root.tokens)
    }

    //? Name of a graphics device, marked when its readings are approximate
    function gpuDetail(device) {
        return StatCatalog.gpuDetail(device)
    }

    //? Numbers of processes and threads, and whether the list is paused
    function processSummary() {
        return ProcText.summary(root.procs.totalProcs, root.procs.threadsTotal, Settings.pauseProcList)
    }

    function notePeaks(rates) {
        root.peaks = Peaks.foldPeaks(root.peaks, rates)
    }

    function observeDisk() {
        root.notePeaks(Peaks.diskRates(DiskMonitor.mounts))
    }

    function observeNetwork() {
        root.notePeaks(Peaks.netRates(root.net.rows))
    }

    //? The monitors may have run for a while before anything needs this object
    Component.onCompleted: {
        root.observeDisk()
        root.observeNetwork()
    }

    readonly property Connections diskWatch: Connections {
        target: DiskMonitor
        function onMountsChanged() { root.observeDisk() }
    }
    readonly property Connections netWatch: Connections {
        target: root.net
        function onRowsChanged() { root.observeNetwork() }
    }
}

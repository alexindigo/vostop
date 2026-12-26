.pragma library

//? Upper end of a chart without a fixed scale: every sample on screen fits,
//? with some room above the highest. A sample that is no number does not count
function historyScale(histories, floor, headroom) {
    let highest = 0
    for (const samples of histories) {
        for (let i = 0; i < (samples?.length ?? 0); ++i) {
            if (Number.isFinite(samples[i]))
                highest = Math.max(highest, samples[i])
        }
    }
    return Math.max(floor, highest * headroom)
}

//? Top primes CPU counters once before regular collection. Only the samples
//? paired with memory ticks measure CPU load during the displayed interval.
function sampledCpu(history, ticks) {
    return history.length > ticks ? history.slice(history.length - ticks) : history
}

//? Time a history covers
function windowSeconds(sampleCount, intervalMs) {
    return Math.round(sampleCount * intervalMs / 1000)
}

//? As many equal cells as fit, at least one and never more than there are
function fittingColumns(width, cellWidth, gap, most) {
    return Math.max(1, Math.min(most, Math.floor((width + gap) / (cellWidth + gap))))
}

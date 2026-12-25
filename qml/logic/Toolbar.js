.pragma library

//? Widths in a row of controls where one text field takes what is left

const naturalField = 200
const leastField = 120

//? Natural widths of the items that say they keep them
function fixedWidths(items) {
    const widths = []
    for (let i = 0; i < items.length; ++i) {
        if (items[i].hasFixedWidth === true)
            widths.push(items[i].implicitWidth)
    }
    return widths
}

//? Room left beside the others. When that is too little to type in, the field
//? wraps to a line of its own
function fieldWidth(available, others, spacing) {
    const left = Math.floor(available - others.reduce((sum, width) => sum + width + spacing, 0))
    return Math.max(leastField, Math.min(naturalField, left >= leastField ? left : available))
}

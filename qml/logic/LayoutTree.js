.pragma library

//? Rules of the layout renderer: what a sanitized node is, how its cell
//? behaves in the container around it, and how sizes add up.

//? Along the container, extra space splits by grow; this is the share one
//? unit of grow asks for, and so the least a cell gets before scrolling
const growUnit = 100

//? "error", "panel", "pages", "children" or "empty"
function nodeKind(node) {
    if (!node || node._empty)
        return "empty"
    if (node._invalid)
        return "error"
    if (node.source !== undefined)
        return "panel"
    if (node.pages !== undefined)
        return "pages"
    return node.children !== undefined ? "children" : "empty"
}

//? How a node arranges its own cells: "rows", "cols", "grid" or "page"
function flowOf(node) {
    return nodeKind(node) === "pages" ? "page" : node && node.direction !== undefined ? node.direction : "rows"
}

function growOf(node) {
    return node && node.grow !== undefined ? node.grow : 1
}

//? Cells to show inside a node, each knowing how it is arranged. Of the pages
//? only the current one exists
function childCells(node, pageIndex) {
    const kind = nodeKind(node)
    if (kind === "pages")
        return [{ node: node.pages[pageIndex].child, flow: "page" }]
    if (kind === "children")
        return node.children.map(child => ({ node: child, flow: flowOf(node) }))
    return []
}

//? Layout hints of one cell; -1 asks for the implicit size. grow 0 keeps the
//? implicit size along the container, the other axis always fills
function cellSizing(node, flow) {
    const grow = growOf(node)
    const share = grow > 0 ? grow * growUnit : -1
    switch (flow) {
    case "rows":
        return { fillWidth: grow > 0, fillHeight: true, width: share, height: -1 }
    case "cols":
        return { fillWidth: true, fillHeight: grow > 0, width: -1, height: share }
    case "grid":
        return { fillWidth: true, fillHeight: grow > 0, width: growUnit, height: share }
    default:
        return { fillWidth: true, fillHeight: true, width: -1, height: -1 }
    }
}

//? Whether the cells use up all the space along the container. When none
//? does, they stay together at the start
function fillsAlong(cells) {
    return cells.length === 0 || cells.some(cell => cell.flow === "page" || growOf(cell.node) > 0)
}

//? Whether an item is a cell of the renderer, among the other items around it
function isCell(item) {
    return item.isLayoutCell === true
}

//? Cells of a container that are not hidden by their panel
function shownCells(items) {
    const shown = []
    for (let i = 0; i < items.length; ++i) {
        if (isCell(items[i]) && items[i].takesSpace)
            shown.push(items[i])
    }
    return shown
}

function largest(sizes) {
    return sizes.reduce((most, size) => Math.max(most, size), 0)
}

function stacked(sizes, gap) {
    return sizes.reduce((sum, size) => sum + size, 0) + Math.max(0, sizes.length - 1) * gap
}

//? Width a grid column needs; a panel that declares no minimum counts as one
//? unit of grow
function gridCellWidth(minimumWidths) {
    return Math.max(growUnit, largest(minimumWidths))
}

//? As many columns as fit, never more than there are cells
function gridColumns(available, cellWidth, gap, maxColumns, cellCount) {
    const most = Math.max(1, Math.min(maxColumns, cellCount))
    for (let columns = most; columns > 1; --columns) {
        if (columns * cellWidth + (columns - 1) * gap <= available)
            return columns
    }
    return 1
}

//? Where to scroll so that a part of the content comes into view, as little as
//? needed. Of a part higher than the view the top counts
function revealedY(contentY, viewHeight, contentHeight, top, height) {
    const lowest = Math.max(contentY, top + height - viewHeight)
    return Math.max(0, Math.min(lowest, top, contentHeight - viewHeight))
}

const noInsets = { left: 0, top: 0, right: 0, bottom: 0 }

//? Space the PageTabs widget needs around the current page
function pageInsets(style, bar) {
    if (bar !== "top")
        return noInsets
    if (style.tabs !== "raised")
        return { left: 0, top: style.controlHeight + style.gap, right: 0, bottom: 0 }
    return { left: style.pad, top: style.controlHeight + style.pad, right: style.pad, bottom: style.pad }
}

//? Line of a frame header for detail, value and controls: the title strip of a
//? card, or a line of its own below the title of a group box
function headerRow(style, hasTexts, hasControls) {
    if (style.frame !== "groupbox")
        return { y: 0, height: style.titleHeight, extra: 0 }
    const height = hasControls ? style.controlHeight : hasTexts ? style.rowHeight : 0
    return { y: style.titleHeight, height: height, extra: height }
}

//? Space the Frame widget needs around the framed content. `extra` is what
//? the header takes beyond its title strip
function frameInsets(style, titled, extra) {
    return {
        left: style.pad, top: (titled ? style.titleHeight + (extra ?? 0) : 0) + style.pad,
        right: style.pad, bottom: style.pad
    }
}

//? Room the icon takes before a frame title
function iconSpace(style, icon) {
    return icon === "" ? 0 : style.iconSize + style.pad / 2
}

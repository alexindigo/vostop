.pragma library

//? {pages, initialIndex} by group name for a layout tree. The first pages node
//? of a group names its pages and the one to start on; others with the same
//? group follow along. Group names are free text, so the map inherits nothing
function collectGroups(tree) {
    const groups = Object.create(null)
    visit(tree, groups)
    return groups
}

function visit(node, groups) {
    if (!node)
        return
    for (const child of node.children ?? [])
        visit(child, groups)
    if (node.pages === undefined)
        return
    if (groups[node.group] === undefined) {
        groups[node.group] = { pages: node.pages.map(pageEntry), initialIndex: node.initialIndex ?? 0 }
    }
    for (const page of node.pages)
        visit(page.child, groups)
}

function pageEntry(page) {
    const entry = { title: page.title, icon: page.icon ?? "" }
    if (page.onSelect !== undefined)
        entry.onSelect = page.onSelect
    return entry
}

//? Only a whole number within the group's pages names a page
function hasPage(groups, group, index) {
    if (typeof group !== "string" || !Number.isInteger(index))
        return false
    return index >= 0 && index < (groups[group]?.pages.length ?? 0)
}

//? A copy of the selections with this one changed. It inherits nothing either
function withSelection(selected, group, index) {
    const next = Object.assign(Object.create(null), selected)
    next[group] = index
    return next
}

//? The page to show, for the tabs and the renderer alike: the user's choice,
//? else where the layout starts
function shownIndex(selected, group, count) {
    return clampIndex(selected ?? group?.initialIndex, count)
}

//? A selection that no longer exists shows the last page there is
function clampIndex(index, count) {
    return Math.max(0, Math.min(index ?? 0, count - 1))
}

.pragma library

//? Menus as a layout writes them, [{title, items: [{text, action, arg?}]}],
//? against the actions there are. `actions` has supports, isPossible and mark,
//? as AppActions does.

function itemsOf(menu) {
    return menu?.items ?? []
}

//? What the menu widget draws: [{title, items: [{text, enabled, checked?}]}].
//? An item without a known action stays visible but cannot be chosen
function resolveMenus(menus, actions) {
    return (menus ?? []).map(menu => ({
        title: String(menu?.title ?? ""),
        items: itemsOf(menu).map(item => resolveItem(item ?? {}, actions))
    }))
}

function resolveItem(item, actions) {
    const entry = { text: String(item.text ?? item.action ?? ""), enabled: actions.isPossible(item.action) }
    const checked = actions.mark(item.action, item.arg)
    if (checked !== undefined)
        entry.checked = checked
    return entry
}

function unknownActions(menus, actions) {
    const unknown = []
    for (const menu of menus ?? []) {
        for (const item of itemsOf(menu)) {
            if (!actions.supports(item?.action))
                unknown.push(String(item?.action ?? item?.text ?? ""))
        }
    }
    return unknown
}

//? The item at a place the widget reports, or null
function itemAt(menus, place) {
    return itemsOf((menus ?? [])[place?.menu])[place?.item] ?? null
}

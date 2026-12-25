.pragma library

//? Sets the layout's props on a panel. Only properties the panel itself
//? declares count: `plainItem` tells what every item has anyway, such as
//? width or visible. Values are taken as they are, including 0, false and "".
//? Returns {applied: [name], ignored: [{name, reason}]}
function applyPanelProps(panel, props, plainItem) {
    const applied = []
    const ignored = []
    for (const name of Object.keys(props ?? {})) {
        if (!(name in panel) || name in plainItem) {
            ignored.push({ name: name, reason: "the panel has no such property" })
            continue
        }
        try {
            panel[name] = props[name]
            applied.push(name)
        } catch (error) {
            ignored.push({ name: name, reason: error.message })
        }
    }
    return { applied: applied, ignored: ignored }
}

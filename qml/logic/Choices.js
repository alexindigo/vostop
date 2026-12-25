.pragma library
.import "Presets.js" as Presets

//? Rows for the Settings choosers: {id, label}

function themeChoices(themes) {
    return themes.map(theme => ({
        id: theme.id,
        label: theme.origin === "personal" ? qsTr("%1 (personal)").arg(theme.title) : theme.title
    }))
}

function layoutChoices(layouts) {
    return [{ id: "auto", label: qsTr("Automatic") }].concat(layouts.map(layout => ({
        id: layout.name,
        label: layout.origin === "personal"
            ? qsTr("%1 (personal)").arg(Presets.layoutTitle(layout.name)) : Presets.layoutTitle(layout.name)
    })))
}

//? A stored id that no longer exists stays visible instead of looking unset
function withStored(choices, storedId) {
    if (indexOfId(choices, storedId) >= 0)
        return choices
    return choices.concat([{ id: storedId, label: qsTr("%1 (not available)").arg(storedId) }])
}

function indexOfId(choices, id) {
    return choices.findIndex(choice => choice.id === id)
}

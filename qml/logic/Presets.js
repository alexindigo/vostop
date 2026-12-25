.pragma library

//? A preset is a shortcut that sets two independent preferences, the theme and
//? the layout: {id, title, theme, layout}. Which one is active follows from
//? that pair, so it is never stored.

function shippedPresets() {
    return [
        { id: "task-manager", title: qsTr("Task Manager"), theme: "classic", layout: "task-manager" },
        { id: "activity-monitor", title: qsTr("Activity Monitor"), theme: "graphite", layout: "activity-monitor" },
        { id: "system-monitor", title: qsTr("System Monitor"), theme: "instrumental", layout: "dashboard" }
    ]
}

//? Shipped layouts go by the name of their preset, others by their file
function layoutTitle(name) {
    return shippedPresets().find(preset => preset.layout === name)?.title ?? name
}

//? The layout a preset can claim: what the stored choice really shows, or
//? empty when that choice cannot be shown
function chosenLayout(storedId, activeId, shownName) {
    return storedId === activeId ? shownName : ""
}

//? One sentence about what is on screen, whatever was chosen. `shownName` is
//? that of PanelLayoutBackend
function shownText(themeId, themes, shownName) {
    const theme = themes.find(entry => entry.id === themeId)?.title ?? themeId
    if (shownName === "")
        return qsTr("Showing the %1 theme with the built-in layout.").arg(theme)
    if (shownName === "layout.json")
        return qsTr("Showing the %1 theme with your layout.json.").arg(theme)
    return qsTr("Showing the %1 theme with the %2 layout.").arg(theme).arg(layoutTitle(shownName))
}

function availablePresets(presets, themes, layouts) {
    return presets.filter(preset => themes.some(theme => theme.id === preset.theme)
        && layouts.some(layout => layout.name === preset.layout))
}

//? Empty for a custom pair
function activePresetId(presets, themeId, layoutId) {
    const match = presets.find(preset => preset.theme === themeId && preset.layout === layoutId)
    return match ? match.id : ""
}

function applyPreset(preset, settings) {
    settings.uiThemeId = preset.theme
    settings.uiLayoutId = preset.layout
}

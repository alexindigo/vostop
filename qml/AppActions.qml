pragma Singleton

import QtQuick
import Vostop

//? Everything a layout, menu or widget can ask vostop to do, by name. Layout
//? files use these names, so they are stable.
//?   app.preferences  opens Settings
//?   app.quit         closes the window
//?   page.select      {group, index}
//?   proc.search      moves the keyboard to the process search
//?   proc.sort        a column, highest first, or {key, descending}
//?   proc.view        "grouped" or "details"
//?   proc.pause       stops or resumes the process list
//?   proc.hideKernel  hides or shows kernel threads
//?   proc.info        moves the keyboard to the details of the selected process
//?   proc.endTask     asks, then ends the selected process
//?   proc.renice      priority for the selected process, -20 to 19
QtObject {
    id: root

    //? The shell owns the Settings dialog and opens it on this
    signal settingsRequested()
    //? The shell closes its window on this
    signal quitRequested()
    //? A visible process search takes the keyboard on this
    signal searchRequested()
    //? Visible process details take the keyboard on this
    signal detailsRequested()

    readonly property var actions: ({
        "app.preferences": () => root.settingsRequested(),
        "app.quit": () => root.quitRequested(),
        "page.select": target => root.selectPage(target),
        "proc.search": () => root.searchRequested(),
        "proc.sort": order => root.sortProcesses(order),
        "proc.view": view => ProcView.grouped = view === "grouped",
        "proc.pause": () => Settings.pauseProcList = !Settings.pauseProcList,
        "proc.hideKernel": () => Settings.procFilterKernel = !Settings.procFilterKernel,
        "proc.info": () => root.detailsRequested(),
        "proc.endTask": () => ProcessActions.requestEnd(),
        "proc.renice": value => ProcessActions.renice(value)
    })

    //? What a menu marks as chosen, for the actions that switch something
    readonly property var marks: ({
        "proc.view": view => ProcView.grouped === (view === "grouped"),
        "proc.pause": () => Settings.pauseProcList,
        "proc.hideKernel": () => Settings.procFilterKernel
    })
    //? When an action has something to act on, for those that need it
    readonly property var conditions: ({
        "proc.info": () => ProcView.selectedState !== "none",
        "proc.endTask": () => ProcView.selectedState === "running",
        "proc.renice": () => ProcView.selectedState === "running"
    })

    //? True or false for an action that switches something, else undefined
    function mark(name, argument) {
        if (!root.supports(name))
            return undefined
        const readMark = root.marks[name]
        if (!readMark)
            return undefined
        return readMark(argument)
    }

    function isPossible(name) {
        if (!root.supports(name))
            return false
        const condition = root.conditions[name]
        if (!condition)
            return true
        return condition()
    }

    function supports(name) {
        return Object.keys(root.actions).includes(name)
    }

    //? False when there is no such action
    function dispatch(name, argument) {
        if (!root.supports(name)) {
            console.warn("no such action:", name)
            return false
        }
        root.actions[name](argument)
        return true
    }

    function sortProcesses(order) {
        const wanted = typeof order === "string" ? { key: order } : order ?? {}
        if (!ProcView.sortBy(wanted.key ?? "", wanted.descending ?? true))
            console.warn("no such process column:", wanted.key)
    }

    //? The page's own action runs only when the page changes. Pages can select
    //? further pages; each is selected at most once, so a loop in a layout ends
    function selectPage(target) {
        const visited = new Set()
        let onSelect = { action: "page.select", arg: target }
        while (onSelect?.action === "page.select") {
            const group = onSelect.arg?.group
            const index = onSelect.arg?.index
            if (!PageState.hasPage(group, index))
                return
            const key = JSON.stringify([group, index])
            if (visited.has(key) || !PageState.select(group, index))
                return
            visited.add(key)
            onSelect = PageState.pages(group)[index].onSelect
        }
        if (onSelect)
            root.dispatch(onSelect.action, onSelect.arg)
    }
}

pragma Singleton

import QtQuick
import "logic/Pages.js" as Pages

//? Which page each page group shows. Shared by the tabs inside a pages node,
//? PageTabs panels elsewhere and the renderer; kept while vostop runs. To
//? change the page for the user, dispatch "page.select" of AppActions, which
//? also runs what the layout attached to the page.
QtObject {
    id: root

    //? group -> {pages: [{title, icon, onSelect?}], initialIndex} of the layout
    //? being shown
    property var groups: ({})
    //? group -> index as last selected by the user, absent before that
    property var selected: ({})

    function pages(group) {
        return root.groups[group]?.pages ?? []
    }

    function currentIndex(group) {
        return Pages.shownIndex(root.selected[group], root.groups[group], root.pages(group).length)
    }

    //? Whether the group now shows another page
    function select(group, index) {
        if (root.pages(group)[index] === undefined || root.currentIndex(group) === index)
            return false
        const next = Object.assign({}, root.selected)
        next[group] = index
        root.selected = next
        return true
    }
}

import QtQuick
import Vostop
import "logic/Menus.js" as Menus

//? Menus over the named actions. The layout says what is in them.
Item {
    id: root

    //? [{title, items: [{text, action, arg?}]}]
    property var menus: []

    readonly property real minimumWidth: 120

    implicitWidth: bar.implicitWidth
    implicitHeight: bar.implicitHeight

    onMenusChanged: {
        for (const name of Menus.unknownActions(root.menus, AppActions))
            console.warn("menu bar: no such action:", name)
    }

    function forward(intent, place) {
        const item = intent === "choose" ? Menus.itemAt(root.menus, place) : null
        if (item && AppActions.isPossible(item.action))
            AppActions.dispatch(item.action, item.arg)
    }

    WidgetHost {
        id: bar
        objectName: "menuBar"
        anchors.fill: parent
        widget: "MenuBar"
        modelData: ({ menus: Menus.resolveMenus(root.menus, AppActions) })
        dispatch: root.forward
    }
}

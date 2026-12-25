import QtQuick
import Vostop

//? Shows one catalogue widget. The widget file knows nothing about vostop: it
//? gets a plain theme map, its data, and a function for named intents. All
//? three are set when it is created, so its own preview inputs never appear
//? here, and later changes are assigned to the same item.
Item {
    id: root

    required property string widget
    property var modelData: ({})
    property var style: Theme.tokens
    //? (intent: string, payload: any) => void
    property var dispatch: null

    readonly property var item: content.item
    readonly property bool failed: content.failed

    implicitWidth: content.implicitWidth
    implicitHeight: content.implicitHeight

    function ignoreIntent(intent, payload) {}

    //? Moves the keyboard to the widget
    function focusContent() {
        content.item?.forceActiveFocus(Qt.OtherFocusReason)
    }

    function inputs() {
        return {
            style: root.style,
            modelData: root.modelData ?? {},
            dispatch: root.dispatch ?? root.ignoreIntent
        }
    }

    //? A widget may leave out inputs it does not use
    function assignInput(target, input, value) {
        if (target && input in target)
            target[input] = value
    }

    onStyleChanged: root.assignInput(content.item, "style", root.style)
    onModelDataChanged: root.assignInput(content.item, "modelData", root.modelData ?? {})
    onDispatchChanged: root.assignInput(content.item, "dispatch", root.dispatch ?? root.ignoreIntent)

    CatalogueLoader {
        id: content
        anchors.fill: parent
        kind: "widgets"
        name: root.widget
        initialInputs: root.inputs
        //? Inputs may have moved on while the item was being created
        onLoaded: loadedItem => {
            const current = root.inputs()
            for (const input in current)
                root.assignInput(loadedItem, input, current[input])
        }
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import Vostop

//? Loads one QML resource of the catalogue by kind and name, follows changes
//? to its file, and shows an error tile in its place when it cannot be
//? loaded. Only a change to this very resource reloads it.
//?
//? It stands in for a Loader, which can take a component or first inputs but
//? not both: the item gets its size and inputs before it is completed.
Item {
    id: root

    required property string kind
    required property string name
    property bool asynchronous: false
    //? Called at load time: the properties the item is created with
    property var initialInputs: () => ({})

    readonly property var item: root.loadedObject
    readonly property bool missing: root.started && String(root.source) === ""
    readonly property bool failed: root.missing || root.failure !== ""

    property url source: ""
    property string failure: ""
    readonly property string missingText: root.describeMissing()
    property bool started: false

    property QtObject loadedObject: null
    readonly property Item visualItem: root.loadedObject as Item

    signal loaded(var loadedItem)

    implicitWidth: root.failed ? tile.implicitWidth : holder.implicitWidth
    implicitHeight: root.failed ? tile.implicitHeight : holder.implicitHeight
    readonly property real minimumWidth: root.failed ? tile.minimumWidth : Number(root.item?.minimumWidth ?? 0)

    function describeMissing() {
        return qsTr("Not found in your %1 or the installed ones.").arg(root.kind)
    }

    //? The catalogue lists the current failure of this loader, or none. Works
    //? from the source itself: the bindings may not have followed it yet
    function reportState() {
        const message = String(root.source) === "" ? root.describeMissing() : root.failure
        if (message !== "" && root.name !== "")
            Catalogue.reportFailure(root, root.kind, root.name, message)
        else
            Catalogue.clearFailure(root)
    }

    //? The revisioned URL is equal unless this file changed, so assigning it
    //? is what keeps every other loader untouched
    function refresh() {
        if (!root.started)
            return
        root.source = Catalogue.sourceUrl(root.kind, root.name)
        root.reportState()
    }

    function load() {
        root.loadedObject = null
        root.failure = ""
        creator.clear()
        if (String(root.source) === "")
            return
        //? Null when the file has just gone; resourceChanged then follows
        creator.start(Catalogue.component(root.kind, root.name, creator, root.asynchronous),
            holder, root.initialInputs(), root.asynchronous)
    }

    function finish(object) {
        root.loadedObject = object
        root.fitItem()
        root.measureItem()
        root.reportState()
        root.loaded(object)
    }

    function fail(message) {
        const text = message.trim()
        if (text !== "")
            console.warn(text)
        root.failure = text !== "" ? text : qsTr("The file loaded but its item could not be created.")
        root.reportState()
    }

    function fitItem() {
        if (!root.visualItem)
            return
        root.visualItem.width = holder.width
        root.visualItem.height = holder.height
    }

    //? The last size stays while the next item is being created, so the
    //? layout around it does not jump
    function measureItem() {
        if (!root.visualItem)
            return
        holder.implicitWidth = root.visualItem.implicitWidth
        holder.implicitHeight = root.visualItem.implicitHeight
    }

    onKindChanged: root.refresh()
    onNameChanged: root.refresh()
    onSourceChanged: root.load()
    Component.onCompleted: {
        root.started = true
        root.refresh()
    }

    Connections {
        target: Catalogue
        function onResourceChanged(kind, name) {
            if (kind === root.kind && name === root.name)
                root.refresh()
        }
    }

    CatalogueCreator {
        id: creator
        onCreated: object => root.finish(object)
        onFailed: message => root.fail(message)
    }

    Connections {
        target: root.visualItem
        function onImplicitWidthChanged() { root.measureItem() }
        function onImplicitHeightChanged() { root.measureItem() }
    }

    FocusScope {
        id: holder
        anchors.fill: parent
        onWidthChanged: root.fitItem()
        onHeightChanged: root.fitItem()
    }

    ErrorTile {
        id: tile
        objectName: "errorTile"
        anchors.fill: parent
        visible: root.failed
        title: qsTr("%1 could not be shown").arg(root.name)
        message: root.missing ? root.missingText : root.failure
    }
}

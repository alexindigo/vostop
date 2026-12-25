import QtQuick
import Vostop
import "logic/PanelProps.js" as PanelProps

//? Panel wrapper: one catalogue panel plus the gap around it. The user's
//? panels shadow the built-in ones; a panel that cannot be loaded becomes an
//? error tile (post-load exceptions surface via the engine log).
//?
//? A panel may declare these, all optional:
//?   panelTitle    string, unused visually in v1 view mode
//?   minimumWidth  least usable width; nothing is assumed without it
//?   takesSpace    false hides the panel and gives its place to the others
//?   any property  set from the layout's `props`
Item {
    id: root
    required property string sourceName
    property int panelGap: 0
    property var props: ({})

    //? Content size propagates up to the layout engine
    implicitWidth: content.implicitWidth + root.panelGap * 2
    implicitHeight: content.implicitHeight + root.panelGap * 2

    //? File of the panel, empty without one. The loader's URL is new whenever
    //? the catalogue has another file or content for this name
    readonly property string resolvedPath: String(content.source) === ""
        ? "" : PanelLayoutBackend.resolveSource(root.sourceName)

    //? Loaded panel item (var so qmllint stays quiet about the optional
    //? properties of user panels)
    readonly property var panelItem: content.item
    readonly property string panelTitle: root.panelItem && root.panelItem.panelTitle !== undefined
        ? String(root.panelItem.panelTitle) : ""
    readonly property real minimumWidth: (root.panelItem ? Number(root.panelItem.minimumWidth ?? 0) : 0) + root.panelGap * 2
    readonly property bool takesSpace: !root.panelItem || root.panelItem.takesSpace !== false

    function applyProps(panel) {
        const result = PanelProps.applyPanelProps(panel, root.props, plainItem)
        for (const entry of result.ignored)
            console.warn("layout props of " + root.sourceName + ": ignored " + entry.name + ", " + entry.reason)
    }

    //? Created anew, so a prop that is gone returns to the panel's default
    onPropsChanged: content.load()

    //? What any item has, to tell a panel's own properties apart
    Item { id: plainItem }

    CatalogueLoader {
        id: content
        anchors.fill: parent
        anchors.margins: root.panelGap
        //? An asynchronous panel is in the scene while it is still being built,
        //? without the layout's props. Shown only once it has them, or failed
        visible: root.sourceName !== "" && (root.panelItem !== null || content.failed)
        kind: "panels"
        name: root.sourceName
        asynchronous: true
        onLoaded: loadedItem => root.applyProps(loadedItem)
    }
}

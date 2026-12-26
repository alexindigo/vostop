pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Vostop
import "logic/LayoutTree.js" as LayoutTree
import "logic/Pages.js" as Pages

//? Recursive layout renderer over PanelLayoutBackend.tree (v1 view mode).
//? Every node is a cell of one grid mechanism: "rows" is a single row, "cols"
//? a single column, "grid" as many columns as fit, and a pages node holds its
//? current page. The ONLY gap mechanism is spacing between siblings. grow
//? splits extra space along the container, the cross axis always fills.
//?
//? Sizes: a cell never gets less than its content needs, and what does not fit
//? the height scrolls here, in the only scroll area of the layout. Panels
//? with long lists keep a viewport of their own (minHeight).
Item {
    id: root

    property var tree: PanelLayoutBackend.tree
    //? Edge inset, owned by the shell. It scrolls with the content, and the
    //? scroll bar is drawn on it, so showing the bar never changes the width
    property int inset: 0

    //? The tree and what follows from it change together, so no cell is ever
    //? built for a page of the previous layout
    readonly property var plan: ({ tree: root.tree, groups: Pages.collectGroups(root.tree) })

    //? Least width without cutting content. The implicit size is what the
    //? panels would like, and the height without scrolling
    readonly property real minimumWidth: LayoutTree.largest(
        LayoutTree.shownCells(rootArea.children).map(cell => cell.minimumWidth)) + root.inset * 2
    implicitWidth: rootArea.implicitWidth + root.inset * 2
    implicitHeight: rootArea.implicitHeight + root.inset * 2

    Binding {
        target: PageState
        property: "groups"
        value: root.plan.groups
    }

    //? The area to show for the item with the keyboard: its whole panel where
    //? that fits. Null when the item is elsewhere
    function focusArea() {
        const focused = root.Window.activeFocusItem
        let cell = null
        for (let item = focused; item; item = item.parent) {
            if (item === rootArea)
                return cell && cell.height <= scroller.height ? cell : focused
            if (!cell && LayoutTree.isCell(item))
                cell = item
        }
        return null
    }

    //? Details can grow after the keyboard gets there, for example when
    //? open files arrive. Follow only a requested reveal, until the user
    //? scrolls or moves focus elsewhere.
    property Item revealTarget: null

    function revealFocus() {
        root.revealTarget = root.focusArea() ? root.Window.activeFocusItem : null
        root.updateReveal()
    }

    function updateReveal() {
        if (!root.revealTarget || !root.revealTarget.activeFocus)
            return
        const area = root.focusArea()
        if (area)
            scroller.contentY = LayoutTree.revealedY(scroller.contentY, scroller.height, scroller.contentHeight,
                area.mapToItem(scroller.contentItem, 0, 0).y, area.height)
    }

    Connections {
        target: root.revealTarget
        function onActiveFocusChanged() {
            root.revealTarget = null
        }
    }

    Connections {
        target: root.revealTarget ? root.focusArea() : null
        function onHeightChanged() {
            Qt.callLater(root.updateReveal)
        }
        function onYChanged() {
            Qt.callLater(root.updateReveal)
        }
    }

    //? These move the keyboard to a panel that may be out of view. Later,
    //? because the panel gets the same signal
    Connections {
        target: AppActions
        function onSearchRequested() {
            Qt.callLater(root.revealFocus)
        }
        function onDetailsRequested() {
            Qt.callLater(root.revealFocus)
        }
    }

    Component {
        id: nodeComponent

        Item {
            id: cell

            //? {node, flow}: the node, and how the container arranges it
            required property var modelData

            readonly property bool isLayoutCell: true
            readonly property var node: cell.modelData.node
            readonly property string kind: LayoutTree.nodeKind(cell.node)
            readonly property string flow: LayoutTree.flowOf(cell.node)
            readonly property int gap: cell.node?.gap ?? 0
            readonly property var sizing: LayoutTree.cellSizing(cell.node, cell.modelData.flow)

            readonly property bool isPages: cell.kind === "pages"
            readonly property bool hasTabs: cell.isPages && cell.node.bar === "top"
            readonly property int pageIndex: cell.isPages
                ? Pages.shownIndex(PageState.selected[cell.node.group], root.plan.groups[cell.node.group],
                    cell.node.pages.length) : 0
            readonly property var insets: LayoutTree.pageInsets(Theme.tokens, cell.hasTabs ? "top" : "none")

            readonly property bool isLeaf: cell.kind === "panel" || cell.kind === "error"
            readonly property bool isFramed: cell.kind === "panel"
                && (cell.node.title !== undefined || cell.node.icon !== undefined)
            readonly property var leafItem: leaf.item

            readonly property var childCells: LayoutTree.childCells(cell.node, cell.pageIndex)
            readonly property var shown: LayoutTree.shownCells(grid.children)
            readonly property real gridCellWidth: LayoutTree.gridCellWidth(cell.shown.map(item => item.minimumWidth))

            readonly property bool takesSpace: cell.isLeaf ? (cell.leafItem ? cell.leafItem.takesSpace !== false : true)
                : cell.hasTabs || cell.childCells.length === 0 || cell.shown.length > 0

            readonly property real contentMinimumWidth: {
                if (cell.isLeaf)
                    return cell.leafItem?.minimumWidth ?? 0
                const widths = cell.shown.map(item => item.leastWidth)
                return (cell.flow === "rows" ? LayoutTree.stacked(widths, cell.gap) : LayoutTree.largest(widths))
                    + cell.insets.left + cell.insets.right
            }
            readonly property real contentMinimumHeight: {
                if (cell.isLeaf)
                    return leaf.implicitHeight
                if (cell.flow === "grid")
                    return grid.implicitHeight
                const heights = cell.shown.map(item => item.minimumHeight)
                return (cell.flow === "rows" ? LayoutTree.largest(heights) : LayoutTree.stacked(heights, cell.gap))
                    + cell.insets.top + cell.insets.bottom
            }
            readonly property real minimumWidth: Math.max(cell.node?.minWidth ?? 0, cell.contentMinimumWidth)
            //? Without a share of the width a cell keeps its own and never shrinks
            readonly property real leastWidth: cell.sizing.fillWidth ? cell.minimumWidth
                : Math.max(cell.minimumWidth, cell.implicitWidth)
            readonly property real minimumHeight: Math.max(cell.node?.minHeight ?? 0, cell.contentMinimumHeight)

            //? A grid reports one column: its columns follow from the width
            implicitWidth: cell.isLeaf ? leaf.implicitWidth
                : (cell.flow === "grid" ? cell.gridCellWidth : grid.implicitWidth) + cell.insets.left + cell.insets.right
            implicitHeight: cell.isLeaf ? leaf.implicitHeight
                : grid.implicitHeight + cell.insets.top + cell.insets.bottom

            visible: cell.takesSpace
            Layout.fillWidth: cell.sizing.fillWidth
            Layout.fillHeight: cell.sizing.fillHeight
            Layout.preferredWidth: cell.sizing.width
            Layout.preferredHeight: cell.sizing.height
            Layout.minimumWidth: cell.minimumWidth
            Layout.minimumHeight: cell.minimumHeight

            Loader {
                id: leaf
                anchors.fill: parent
                active: cell.isLeaf
                sourceComponent: cell.kind === "error" ? errorTile : cell.isFramed ? framedPanel : barePanel
            }

            Component {
                id: errorTile
                ErrorTile {
                    objectName: "layoutError"
                    title: qsTr("invalid layout node")
                    message: cell.node._error ?? qsTr("unknown error")
                }
            }

            //? gap pads a panel on all sides (spec section 2)
            Component {
                id: barePanel
                VostopPanel {
                    sourceName: cell.node.source
                    props: cell.node.props ?? {}
                    panelGap: cell.gap
                }
            }

            Component {
                id: framedPanel
                Item {
                    id: framed
                    readonly property real minimumWidth: panel.minimumWidth + frame.sideInsets + cell.gap * 2
                    readonly property bool takesSpace: panel.takesSpace
                    implicitWidth: frame.implicitWidth + cell.gap * 2
                    implicitHeight: frame.implicitHeight + cell.gap * 2

                    PanelFrame {
                        id: frame
                        anchors.fill: parent
                        anchors.margins: cell.gap
                        title: cell.node.title ?? ""
                        icon: cell.node.icon ?? ""

                        VostopPanel {
                            id: panel
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            sourceName: cell.node.source
                            props: cell.node.props ?? {}
                        }
                    }
                }
            }

            //? Tabs and page background; the page itself lies above
            Loader {
                id: tabs
                readonly property var bar: tabs.item
                anchors.fill: parent
                active: cell.hasTabs
                sourceComponent: PageBar {
                    group: cell.node.group
                    framed: true
                }
            }

            Item {
                id: area
                anchors.fill: parent
                anchors.leftMargin: cell.insets.left
                anchors.topMargin: cell.insets.top
                anchors.rightMargin: cell.insets.right
                anchors.bottomMargin: cell.insets.bottom
                //? Tabs that cannot be drawn show their error instead
                visible: !(tabs.bar?.failed ?? false)

                GridLayout {
                    id: grid

                    readonly property bool fillsAlong: LayoutTree.fillsAlong(cell.childCells)

                    //? Cells that all keep their own size stay together at
                    //? the start instead of spreading out
                    width: cell.flow === "rows" && !grid.fillsAlong
                        ? Math.min(grid.implicitWidth, area.width) : area.width
                    height: cell.flow !== "rows" && !grid.fillsAlong
                        ? Math.min(grid.implicitHeight, area.height) : area.height
                    uniformCellWidths: cell.flow === "grid"
                    columnSpacing: cell.gap
                    rowSpacing: cell.gap
                    columns: cell.flow === "rows" ? Math.max(1, cell.childCells.length)
                        : cell.flow === "grid" ? LayoutTree.gridColumns(area.width, cell.gridCellWidth, cell.gap,
                            cell.node.maxColumns, cell.shown.length)
                        : 1

                    Repeater {
                        model: cell.childCells
                        delegate: nodeComponent
                    }
                }
            }
        }
    }

    Flickable {
        id: scroller
        objectName: "layoutScroller"
        anchors.fill: parent
        clip: true
        contentWidth: scroller.width
        contentHeight: rootArea.height + root.inset * 2
        boundsBehavior: Flickable.StopAtBounds
        interactive: scroller.contentHeight > scroller.height
        onMovementStarted: root.revealTarget = null

        ScrollBar.vertical: ScrollBar {
            id: scrollBar
            objectName: "layoutScrollBar"
            onPressedChanged: if (scrollBar.pressed) root.revealTarget = null
            policy: scroller.interactive ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
            palette.mid: Theme.text2
            padding: 1
        }

        GridLayout {
            id: rootArea
            x: root.inset
            y: root.inset
            width: scroller.width - root.inset * 2
            height: Math.max(scroller.height - root.inset * 2, rootArea.implicitHeight)
            columns: 1

            Repeater {
                model: [{ node: root.plan.tree, flow: "page" }]
                delegate: nodeComponent
            }
        }
    }
}

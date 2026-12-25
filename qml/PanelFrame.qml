pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Vostop
import "logic/LayoutTree.js" as LayoutTree

//? Titled frame around panel content. The editable Frame widget draws the
//? background and header texts, the content sits above it inside insets both
//? take from the theme. Children are placed in a column and use Layout
//? properties.
Item {
    id: root

    property string title: ""
    property string icon: ""
    //? Header slots: a quiet text that shortens first, a strong one, and
    //? controls at the end
    property string detail: ""
    property string value: ""
    property alias controls: controlRow.data
    default property alias content: body.data

    readonly property bool hasTexts: root.detail !== "" || root.value !== ""
    readonly property bool hasControls: controlRow.implicitWidth > 0
    readonly property bool titled: root.title !== "" || root.icon !== "" || root.hasTexts || root.hasControls
    readonly property var headerRow: LayoutTree.headerRow(Theme.tokens, root.hasTexts, root.hasControls)
    readonly property var insets: LayoutTree.frameInsets(Theme.tokens, root.titled, root.headerRow.extra)
    readonly property real sideInsets: root.insets.left + root.insets.right

    implicitWidth: Math.max(frame.implicitWidth, body.implicitWidth + root.sideInsets)
    //? The frame's own height counts only when it is the error in its place
    implicitHeight: Math.max(body.implicitHeight + root.insets.top + root.insets.bottom,
        frame.failed ? frame.implicitHeight : 0)

    WidgetHost {
        id: frame
        objectName: "frame"
        anchors.fill: parent
        widget: "Frame"
        modelData: ({
            title: root.title,
            titled: root.titled,
            iconSpace: LayoutTree.iconSpace(Theme.tokens, root.icon),
            detail: root.detail,
            value: root.value,
            rowY: root.headerRow.y,
            rowHeight: root.headerRow.height,
            controlsSpace: root.hasControls ? controlRow.implicitWidth + 8 : 0
        })
    }

    Item {
        anchors.left: parent.left
        anchors.leftMargin: Theme.pad
        width: Theme.iconSize
        height: Theme.titleHeight
        visible: root.icon !== "" && !frame.failed

        Loader {
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.iconSize
            height: Theme.iconSize
            active: root.icon !== ""
            sourceComponent: WidgetHost {
                widget: "Icon"
                modelData: ({ name: root.icon, color: Theme.text2 })
            }
        }
    }

    Item {
        anchors.right: parent.right
        anchors.rightMargin: Theme.pad
        y: root.headerRow.y
        width: controlRow.implicitWidth
        height: root.headerRow.height
        visible: !frame.failed

        RowLayout {
            id: controlRow
            objectName: "frameControls"
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.gap / 2
        }
    }

    //? A frame that cannot be drawn shows its error instead of the content
    ColumnLayout {
        id: body
        anchors.fill: parent
        anchors.leftMargin: root.insets.left
        anchors.topMargin: root.insets.top
        anchors.rightMargin: root.insets.right
        anchors.bottomMargin: root.insets.bottom
        spacing: Theme.gap / 2
        visible: !frame.failed
    }
}

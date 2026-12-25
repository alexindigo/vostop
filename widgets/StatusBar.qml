pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

//? Short texts in a row at the edge of a window. The last cell takes the rest.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  cells  [{text}]
//?   dispatch   (intent, payload) => void, not used by this widget
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property bool classic: root.style.bevel === "classic"
    readonly property var cells: root.modelData.cells ?? []
    readonly property int cellPadding: root.classic ? 6 : 10

    implicitWidth: line.implicitWidth
    implicitHeight: Math.ceil(metrics.height) + (root.classic ? 4 : 10)

    function previewStyle() {
        return {
            chrome: "#292c30", stroke: "#3b3f44", text: "#fcfcfc", radiusControl: 4, borderWidth: 1, bevel: "none",
            bevelHighlight: "#4d5157", bevelShadow: "#1b1e20", fontFamily: "Noto Sans", fontBody: 13
        }
    }

    function previewData() {
        return { cells: [{ text: "Processes: 412" }, { text: "CPU Usage: 21%" }, { text: "Mem Usage: 21.4 / 62.6 GiB" }] }
    }

    FontMetrics {
        id: metrics
        font.family: root.style.fontFamily
        font.pixelSize: root.style.fontBody
    }

    Rectangle {
        anchors.fill: parent
        visible: !root.classic
        color: root.style.chrome
        border.color: root.style.stroke
        border.width: root.style.borderWidth
        radius: root.style.radiusControl
    }

    RowLayout {
        id: line
        anchors.fill: parent
        spacing: root.classic ? 2 : 0

        Repeater {
            //? A count, so new data keeps the items
            model: root.cells.length

            delegate: Item {
                id: cell

                required property int index
                readonly property bool isLast: cell.index === root.cells.length - 1

                objectName: "cell" + cell.index
                implicitWidth: Math.max(root.classic ? 150 : 0, Math.ceil(label.implicitWidth) + root.cellPadding * 2)
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 0
                Layout.maximumWidth: cell.isLast ? Number.POSITIVE_INFINITY : cell.implicitWidth

                Item {
                    anchors.fill: parent
                    visible: root.classic

                    Rectangle { width: parent.width; height: 1; color: root.style.bevelShadow }
                    Rectangle { width: 1; height: parent.height; color: root.style.bevelShadow }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.style.bevelHighlight }
                    Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: root.style.bevelHighlight }
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: parent.height - 10
                    visible: !root.classic && !cell.isLast
                    color: root.style.stroke
                }

                Text {
                    id: label
                    objectName: "text"
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: root.cellPadding
                    anchors.rightMargin: root.cellPadding
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.cells[cell.index]?.text ?? ""
                    textFormat: Text.PlainText
                    color: root.style.text
                    font.family: root.style.fontFamily
                    font.pixelSize: root.style.fontBody
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }
            }
        }
    }
}

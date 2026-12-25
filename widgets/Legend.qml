pragma ComponentBehavior: Bound

import QtQuick

//? Names the colors of a chart or bar. Entries wrap where the width ends.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  items  [{label, value, color}], the value may be missing
//?   dispatch   (intent, payload) => void, not used by this widget
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property var items: root.modelData.items ?? []
    readonly property int swatchSize: 8
    readonly property int partGap: 6

    implicitWidth: root.naturalWidth(root.items, metrics.font)
    implicitHeight: flow.implicitHeight

    function previewStyle() {
        return { text: "#fcfcfc", text2: "#bdc3c7", strokeStrong: "#4d5157", fontFamily: "Noto Sans", fontSmall: 12 }
    }

    function previewData() {
        return { items: [{ label: "Memory", value: "34%", color: "#81c784" }, { label: "Swap", value: "2%", color: "#c9a227" }] }
    }

    function entryText(item) {
        return [item.label, item.value].filter(text => text).join(" ")
    }

    //? All entries on one line. `font` is an input, so it follows the theme
    function naturalWidth(items, font) {
        const widths = items.map(item => Math.ceil(metrics.advanceWidth(root.entryText(item))) + root.swatchSize + root.partGap + 1)
        return widths.reduce((sum, width) => sum + width, 0) + Math.max(0, items.length - 1) * flow.spacing
    }

    FontMetrics {
        id: metrics
        font.family: root.style.fontFamily
        font.pixelSize: root.style.fontSmall
    }

    Flow {
        id: flow
        width: root.width
        spacing: 12

        Repeater {
            //? A count, so new data keeps the items
            model: root.items.length

            delegate: Row {
                id: entry

                required property int index
                readonly property var item: root.items[entry.index] ?? {}

                spacing: root.partGap

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.swatchSize
                    height: root.swatchSize
                    color: entry.item.color ?? "transparent"
                    border.width: 1
                    border.color: root.style.strokeStrong
                }
                Text {
                    objectName: "entry" + entry.index
                    width: Math.min(Math.ceil(implicitWidth), Math.max(0, root.width - root.swatchSize - root.partGap))
                    text: root.entryText(entry.item)
                    textFormat: Text.PlainText
                    color: root.style.text2
                    font.family: root.style.fontFamily
                    font.pixelSize: root.style.fontSmall
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                }
            }
        }
    }
}

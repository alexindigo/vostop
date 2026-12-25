pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

//? One line: a title, a detail that shortens first, and values at the end that
//? are never shortened.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  title   strong text, may be missing
//?              detail  quiet text, may be missing
//?              detailColor  in place of the quiet color
//?              values  [{text, label?, swatch?, color?, sample?}]
//?                      swatch  color of a small square before the label
//?                      sample  widest text to expect, which keeps the values
//?                              of several rows in one column
//?   dispatch   (intent, payload) => void, not used by this widget
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property string titleText: root.modelData.title ?? ""
    readonly property string detailText: root.modelData.detail ?? ""
    readonly property var values: root.modelData.values ?? []

    implicitWidth: line.implicitWidth
    implicitHeight: Math.ceil(metrics.height)

    function previewStyle() {
        return {
            text: "#fcfcfc", text2: "#bdc3c7", text3: "#a1a9b1", strokeStrong: "#4d5157",
            fontFamily: "Noto Sans", fontBody: 13, bevel: "none"
        }
    }

    function previewData() {
        return {
            title: "wlan0", detail: "192.168.1.42",
            values: [{ label: "Down", text: "2.4 MiB/s", swatch: "#4fc3f7" }, { label: "Up", text: "180 KiB/s", swatch: "#81c784" }]
        }
    }

    //? `font` is an input, so the width follows the theme's font
    function sampleWidth(sample, font) {
        return sample ? Math.ceil(metrics.advanceWidth(sample)) : 0
    }

    //? What the title keeps when the line is short: up to 30% of it, but
    //? never space the values need. In whole pixels, like the layout's cells: it
    //? rounds every minimum up, and the sum must not outgrow the line
    function titleRoom(width, valuesWidth, spacing) {
        return Math.max(0, Math.floor(Math.min(width * 0.3, width - Math.ceil(valuesWidth) - spacing * 2)))
    }

    FontMetrics {
        id: metrics
        font.family: root.style.fontFamily
        font.pixelSize: root.style.fontBody
    }

    RowLayout {
        id: line
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        //? The layout places cells on whole pixels, so a fraction of one at the
        //? end could round the values out of the row
        width: Math.floor(root.width)
        spacing: 8

        Text {
            objectName: "title"
            Layout.fillWidth: true
            Layout.maximumWidth: Math.ceil(implicitWidth)
            Layout.minimumWidth: Math.min(Math.ceil(implicitWidth), root.titleRoom(line.width, valueRow.implicitWidth, line.spacing))
            visible: root.titleText !== ""
            text: root.titleText
            textFormat: Text.PlainText
            color: root.style.text
            font.family: root.style.fontFamily
            font.pixelSize: root.style.fontBody
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        Text {
            objectName: "detail"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            //? Said outright because an empty text has no implicit width, and the
            //? layout would then take the width it last stretched the text to
            Layout.preferredWidth: Math.ceil(implicitWidth)
            text: root.detailText
            textFormat: Text.PlainText
            color: root.modelData.detailColor ?? root.style.text2
            font.family: root.style.fontFamily
            font.pixelSize: root.style.fontBody
            elide: Text.ElideRight
        }

        Row {
            id: valueRow
            visible: root.values.length > 0
            spacing: line.spacing

            Repeater {
                //? A count, so new data keeps the items
                model: root.values.length

                delegate: Row {
                    id: entry

                    required property int index
                    readonly property var value: root.values[entry.index] ?? {}

                    spacing: 5

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8
                        height: 8
                        visible: entry.value.swatch !== undefined
                        color: entry.value.swatch ?? "transparent"
                        border.width: root.style.bevel === "classic" ? 1 : 0
                        border.color: root.style.strokeStrong
                    }
                    Text {
                        visible: text !== ""
                        text: entry.value.label ?? ""
                        textFormat: Text.PlainText
                        color: root.style.text2
                        font.family: root.style.fontFamily
                        font.pixelSize: root.style.fontBody
                    }
                    Text {
                        objectName: "value" + entry.index
                        width: Math.max(Math.ceil(implicitWidth), root.sampleWidth(entry.value.sample, metrics.font))
                        horizontalAlignment: Text.AlignRight
                        text: entry.value.text ?? ""
                        textFormat: Text.PlainText
                        color: entry.value.color ?? root.style.text
                        font.family: root.style.fontFamily
                        font.pixelSize: root.style.fontBody
                        font.features: ({ "tnum": 1 })
                    }
                }
            }
        }
    }
}

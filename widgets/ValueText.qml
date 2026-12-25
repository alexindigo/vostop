import QtQuick

//? One reading in large type.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  text
//?   dispatch   (intent, payload) => void, not used by this widget
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    implicitWidth: Math.ceil(label.implicitWidth)
    implicitHeight: Math.ceil(label.implicitHeight)

    function previewStyle() {
        return { text: "#fcfcfc", valueFamily: "Hack", fontValue: 22 }
    }

    function previewData() {
        return { text: "21.4 / 62.6 GiB" }
    }

    Text {
        id: label
        objectName: "reading"
        anchors.fill: parent
        verticalAlignment: Text.AlignVCenter
        text: root.modelData.text ?? ""
        textFormat: Text.PlainText
        color: root.style.text
        font.family: root.style.valueFamily
        font.pixelSize: root.style.fontValue
        font.weight: Font.Medium
        font.features: ({ "tnum": 1 })
        elide: Text.ElideRight
    }
}

import QtQuick

//? Says why there is nothing to show.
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

    implicitWidth: 120
    implicitHeight: Math.ceil(label.implicitHeight) + root.style.pad * 2

    function previewStyle() {
        return { text2: "#bdc3c7", fontFamily: "Noto Sans", fontBody: 13, pad: 12 }
    }

    function previewData() {
        return { text: "no sensors found" }
    }

    Text {
        id: label
        objectName: "message"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignHCenter
        text: root.modelData.text ?? ""
        textFormat: Text.PlainText
        color: root.style.text2
        font.family: root.style.fontFamily
        font.pixelSize: root.style.fontBody
        wrapMode: Text.Wrap
    }
}

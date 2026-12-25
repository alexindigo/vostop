import QtQuick

//? Title with an optional line below it.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  title, subtitle  texts, the subtitle may be empty
//?   dispatch   (intent, payload) => void, not used by this widget
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property string subtitleText: root.modelData.subtitle ?? ""

    //? An empty text has no width
    implicitWidth: Math.max(title.implicitWidth, subtitle.implicitWidth)
    implicitHeight: lines.implicitHeight

    function previewStyle() {
        return { text: "#fcfcfc", text2: "#bdc3c7", fontFamily: "Noto Sans", fontTitle: 14, fontSmall: 12 }
    }

    function previewData() {
        return { title: "System Monitor", subtitle: "All processes" }
    }

    Column {
        id: lines
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        Text {
            id: title
            width: parent.width
            text: root.modelData.title ?? ""
            textFormat: Text.PlainText
            color: root.style.text
            font.family: root.style.fontFamily
            font.pixelSize: root.style.fontTitle
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            id: subtitle
            width: parent.width
            visible: root.subtitleText !== ""
            text: root.subtitleText
            textFormat: Text.PlainText
            color: root.style.text2
            font.family: root.style.fontFamily
            font.pixelSize: root.style.fontSmall
            elide: Text.ElideRight
        }
    }
}

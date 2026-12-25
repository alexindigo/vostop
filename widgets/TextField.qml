import QtQuick

//? One line of text to type, with a mark that clears it.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  text         current value
//?              placeholder  shown while it is empty
//?              description  name for screen readers, else the placeholder
//?              width        natural width, may be missing
//?   dispatch   (intent, payload) => void
//?              "edit", text    after every change by the user
//?              "commit", text  on Enter, on leaving the field and on clearing
FocusScope {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property bool classic: root.style.bevel === "classic"
    readonly property int inset: root.classic ? 4 : 8

    implicitWidth: root.modelData.width ?? 180
    implicitHeight: root.style.controlHeight

    onModelDataChanged: root.followText()
    Component.onCompleted: root.followText()

    function previewStyle() {
        return {
            bevel: "none", controlHeight: 28, radiusControl: 4, borderWidth: 1, fieldBg: "#1b1e20", controlBorder: "#4d5157",
            text: "#fcfcfc", text2: "#bdc3c7", accent: "#3daee9", onAccent: "#0b1d27", focus: "#3daee9", focusWidth: 2,
            fontFamily: "Noto Sans", fontBody: 13, bevelHighlight: "#4d5157", bevelShadow: "#1b1e20", bevelDark: "#16191b"
        }
    }

    function previewData() {
        return { text: "", placeholder: "Search processes", width: 200 }
    }

    function send(intent) {
        if (root.dispatch)
            root.dispatch(intent, input.text)
    }

    //? Only a different text is assigned, so other changes leave the cursor
    //? and the selection alone
    function followText() {
        const text = root.modelData.text ?? ""
        if (input.text !== text)
            input.text = text
    }

    function clear() {
        input.text = ""
        root.send("edit")
        root.send("commit")
        input.forceActiveFocus()
    }

    Rectangle {
        anchors.fill: parent
        color: root.style.fieldBg
        border.color: root.classic ? root.style.bevelShadow : root.style.controlBorder
        border.width: root.style.borderWidth
        radius: root.style.radiusControl

        Rectangle {
            anchors.right: parent.right
            width: 1
            height: parent.height
            visible: root.classic
            color: root.style.bevelHighlight
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            visible: root.classic
            color: root.style.bevelHighlight
        }
    }

    Text {
        objectName: "placeholder"
        anchors.fill: input
        verticalAlignment: Text.AlignVCenter
        visible: input.text === "" && input.preeditText === ""
        text: root.modelData.placeholder ?? ""
        textFormat: Text.PlainText
        color: root.style.text2
        font: input.font
        elide: Text.ElideRight
    }

    TextInput {
        id: input
        objectName: "input"
        anchors.left: parent.left
        anchors.leftMargin: root.inset
        anchors.right: clearMark.left
        height: parent.height
        verticalAlignment: TextInput.AlignVCenter
        focus: true
        activeFocusOnTab: true
        clip: true
        selectByMouse: true
        color: root.style.text
        selectionColor: root.style.accent
        selectedTextColor: root.style.onAccent
        font.family: root.style.fontFamily
        font.pixelSize: root.style.fontBody

        Accessible.role: Accessible.EditableText
        Accessible.name: root.modelData.description ?? root.modelData.placeholder ?? ""

        onTextEdited: root.send("edit")
        onEditingFinished: root.send("commit")
    }

    Item {
        id: clearMark
        objectName: "clearMark"
        anchors.right: parent.right
        width: input.text !== "" ? root.style.controlHeight : root.inset
        height: parent.height

        Accessible.role: Accessible.Button
        Accessible.name: qsTr("Clear")
        Accessible.ignored: !cross.visible
        Accessible.onPressAction: root.clear()

        Item {
            id: cross
            anchors.centerIn: parent
            width: 10
            height: 10
            visible: input.text !== ""

            Rectangle { anchors.centerIn: parent; width: 12; height: 1.5; rotation: 45; color: root.style.text2; antialiasing: true }
            Rectangle { anchors.centerIn: parent; width: 12; height: 1.5; rotation: -45; color: root.style.text2; antialiasing: true }
        }

        TapHandler {
            enabled: cross.visible
            onTapped: root.clear()
        }
    }

    Rectangle {
        objectName: "focusFrame"
        anchors.fill: parent
        visible: input.activeFocus
        color: "transparent"
        border.color: root.style.focus
        border.width: root.style.focusWidth
        radius: root.style.radiusControl
    }
}

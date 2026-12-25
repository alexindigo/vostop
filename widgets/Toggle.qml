import QtQuick

//? Something that is on or off, as a check box or a switch.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  text, checked
//?   dispatch   (intent, payload) => void
//?              "toggle", the new state
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property bool isSwitch: root.style.toggle === "switch"
    readonly property bool isOn: root.modelData.checked === true

    implicitWidth: mark.width + 6 + Math.ceil(label.implicitWidth) + 4
    implicitHeight: root.style.controlHeight
    activeFocusOnTab: true

    Accessible.role: Accessible.CheckBox
    Accessible.name: root.modelData.text ?? ""
    Accessible.checkable: true
    Accessible.checked: root.isOn
    Accessible.onPressAction: root.flip()

    Keys.onSpacePressed: event => root.flipKey(event)
    Keys.onReturnPressed: event => root.flipKey(event)
    Keys.onEnterPressed: event => root.flipKey(event)

    function previewStyle() {
        return {
            toggle: "switch", controlHeight: 28, radiusControl: 4, fieldBg: "#1b1e20", track: "#3b3f44", accent: "#3daee9",
            onAccent: "#0b1d27", text: "#fcfcfc", controlBorderStrong: "#7f8c8d", focus: "#3daee9", focusWidth: 2,
            fontFamily: "Noto Sans", fontBody: 13
        }
    }

    function previewData() {
        return { text: "Hide kernel threads", checked: true }
    }

    function flip() {
        if (root.dispatch)
            root.dispatch("toggle", !root.isOn)
    }

    //? A held key flips once
    function flipKey(event) {
        if (!event.isAutoRepeat)
            root.flip()
    }

    Item {
        id: mark
        x: 2
        anchors.verticalCenter: parent.verticalCenter
        width: root.isSwitch ? 30 : 13
        height: root.isSwitch ? 16 : 13

        Rectangle {
            anchors.fill: parent
            visible: root.isSwitch
            radius: height / 2
            color: root.isOn ? root.style.accent : root.style.track
            border.color: root.isOn ? root.style.accent : root.style.controlBorderStrong
            border.width: 1

            Rectangle {
                objectName: "knob"
                x: root.isOn ? parent.width - width - 3 : 3
                anchors.verticalCenter: parent.verticalCenter
                width: 10
                height: 10
                radius: 5
                color: root.isOn ? root.style.onAccent : root.style.controlBorderStrong
            }
        }

        Rectangle {
            anchors.fill: parent
            visible: !root.isSwitch
            color: root.style.fieldBg
            border.color: root.style.controlBorderStrong
            border.width: 1

            Item {
                objectName: "check"
                anchors.fill: parent
                visible: root.isOn

                Rectangle { x: 2; y: 7; width: 4; height: 2; rotation: 45; color: root.style.text; antialiasing: true }
                Rectangle { x: 4; y: 5; width: 7; height: 2; rotation: -45; color: root.style.text; antialiasing: true }
            }
        }
    }

    Text {
        id: label
        objectName: "text"
        anchors.left: mark.right
        anchors.leftMargin: 6
        anchors.right: parent.right
        anchors.rightMargin: 2
        height: parent.height
        verticalAlignment: Text.AlignVCenter
        text: root.modelData.text ?? ""
        textFormat: Text.PlainText
        color: root.style.text
        font.family: root.style.fontFamily
        font.pixelSize: root.style.fontBody
        elide: Text.ElideRight
    }

    Rectangle {
        objectName: "focusFrame"
        anchors.fill: parent
        visible: root.activeFocus
        color: "transparent"
        border.color: root.style.focus
        border.width: root.style.focusWidth
        radius: root.style.radiusControl
    }

    TapHandler { onTapped: root.flip() }
}

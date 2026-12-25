import QtQuick

//? Push button, flat or with a classic bevel. With `checked` it stays down.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  text
//?              description  longer text for screen readers, may be missing
//?              checked      true or false makes it a toggle
//?              enabled      false turns it off
//?              danger       true for an action that cannot be undone
//?   dispatch   (intent, payload) => void
//?              "press"
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property bool classic: root.style.bevel === "classic"
    readonly property bool usable: root.modelData.enabled !== false
    readonly property bool isChecked: root.modelData.checked === true
    readonly property bool isDanger: root.modelData.danger === true
    readonly property bool isDown: tap.pressed || root.isChecked

    implicitWidth: Math.ceil(label.implicitWidth) + root.style.controlPadding * 2
    implicitHeight: root.style.controlHeight
    //? A button turned off while it has the keyboard stays a tab stop until the
    //? keyboard moves on; Qt refuses to drop the item that has it
    activeFocusOnTab: root.usable || root.activeFocus

    Keys.onSpacePressed: event => root.pressKey(event)
    Keys.onReturnPressed: event => root.pressKey(event)
    Keys.onEnterPressed: event => root.pressKey(event)

    function previewStyle() {
        return {
            bevel: "none", hover: true, controlHeight: 28, controlPadding: 10, radiusControl: 4, borderWidth: 1,
            controlBg: "#31363b", controlBorder: "#4d5157", controlHover: "#3a4148", segmentOn: "#3e444a",
            text: "#fcfcfc", textDisabled: "#6d757c", dangerBg: "#bf2633", onDanger: "#ffffff", dangerText: "#f08a95",
            focus: "#3daee9", focusWidth: 2, fontFamily: "Noto Sans", fontBody: 13,
            bevelHighlight: "#4d5157", bevelLight: "#3b3f44", bevelShadow: "#1b1e20", bevelDark: "#16191b"
        }
    }

    function previewData() {
        return { text: "Pause", checked: false }
    }

    function press() {
        if (root.usable && root.dispatch)
            root.dispatch("press", undefined)
    }

    //? A held key presses once
    function pressKey(event) {
        if (!event.isAutoRepeat)
            root.press()
    }

    function fillColor(danger, down, hovered) {
        if (danger && root.usable)
            return root.style.dangerBg
        return down ? root.style.segmentOn : hovered ? root.style.controlHover : root.style.controlBg
    }

    component Bevel: Item {
        id: bevel
        required property color light
        required property color dark
        Rectangle { width: parent.width; height: 1; color: bevel.light }
        Rectangle { width: 1; height: parent.height; color: bevel.light }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: bevel.dark }
        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: bevel.dark }
    }

    Rectangle {
        anchors.fill: parent
        visible: !root.classic
        color: root.fillColor(root.isDanger, root.isDown, hover.hovered && root.style.hover && root.usable)
        border.color: root.style.controlBorder
        border.width: root.style.borderWidth
        radius: root.style.radiusControl
    }

    Rectangle {
        anchors.fill: parent
        visible: root.classic
        color: root.style.controlBg

        Bevel {
            anchors.fill: parent
            light: root.isDown ? root.style.bevelDark : root.style.bevelHighlight
            dark: root.isDown ? root.style.bevelHighlight : root.style.bevelDark
        }
        Bevel {
            anchors.fill: parent
            anchors.margins: 1
            light: root.isDown ? root.style.bevelShadow : root.style.bevelLight
            dark: root.isDown ? root.style.bevelLight : root.style.bevelShadow
        }
    }

    //? The button for screen readers. They read `enabled` of the item, and the
    //? root has to stay enabled to keep the keyboard while it is turned off
    Item {
        id: control
        objectName: "control"
        anchors.fill: parent
        enabled: root.usable

        Accessible.role: Accessible.Button
        Accessible.name: root.modelData.text ?? ""
        Accessible.description: root.modelData.description ?? ""
        Accessible.checkable: root.modelData.checked !== undefined
        Accessible.checked: root.isChecked
        Accessible.focusable: root.usable
        Accessible.focused: root.activeFocus
        Accessible.onPressAction: root.press()

        onActiveFocusChanged: {
            if (control.activeFocus)
                root.forceActiveFocus()
        }

        Text {
            id: label
            objectName: "text"
            anchors.fill: parent
            anchors.leftMargin: root.style.controlPadding + (root.classic && root.isDown ? 1 : 0)
            anchors.rightMargin: root.style.controlPadding - (root.classic && root.isDown ? 1 : 0)
            anchors.topMargin: root.classic && root.isDown ? 1 : 0
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: root.modelData.text ?? ""
            textFormat: Text.PlainText
            color: !root.usable ? root.style.textDisabled
                : !root.isDanger ? root.style.text : root.classic ? root.style.dangerText : root.style.onDanger
            font.family: root.style.fontFamily
            font.pixelSize: root.style.fontBody
            elide: Text.ElideRight
        }
    }

    Rectangle {
        objectName: "focusFrame"
        anchors.fill: parent
        anchors.margins: root.classic ? 4 : 0
        visible: root.activeFocus
        color: "transparent"
        border.color: root.style.focus
        border.width: root.style.focusWidth
        radius: root.style.radiusControl
    }

    HoverHandler {
        id: hover
        enabled: root.usable
    }
    TapHandler {
        id: tap
        enabled: root.usable
        onTapped: root.press()
    }
}

pragma ComponentBehavior: Bound

import QtQuick

//? A whole number to type or to step, with a label before it.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  label, value, from, to
//?   dispatch   (intent, payload) => void
//?              "change", number inside the range
FocusScope {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property int value: root.modelData.value ?? 0
    readonly property int from: root.modelData.from ?? 0
    readonly property int to: root.modelData.to ?? 100
    readonly property bool classic: root.style.bevel === "classic"
    readonly property int stepWidth: 18

    implicitWidth: Math.ceil(label.implicitWidth) + 6 + box.width
    implicitHeight: root.style.controlHeight

    onValueChanged: root.showValue()
    Component.onCompleted: root.showValue()

    function previewStyle() {
        return {
            bevel: "none", hover: true, controlHeight: 28, radiusControl: 4, borderWidth: 1, fieldBg: "#1b1e20",
            controlBorder: "#4d5157", controlHover: "#3a4148", text: "#fcfcfc", text2: "#bdc3c7", dangerText: "#f08a95",
            accent: "#3daee9", onAccent: "#0b1d27", focus: "#3daee9", focusWidth: 2, fontFamily: "Noto Sans", fontBody: 13,
            bevelShadow: "#1b1e20"
        }
    }

    function previewData() {
        return { label: "Nice", value: 0, from: -20, to: 19 }
    }

    function showValue() {
        input.text = String(root.value)
    }

    function change(number) {
        if (!Number.isInteger(number))
            return
        const next = Math.max(root.from, Math.min(root.to, number))
        if (next !== root.value && root.dispatch)
            root.dispatch("change", next)
    }

    //? The number a text means in a locale, or else in the C locale, as the
    //? validator reads it. NaN when it is none
    function numberIn(text, localeName) {
        for (const name of [localeName, "C"]) {
            try {
                return Number.fromLocaleString(Qt.locale(name), text)
            } catch (error) {
                continue
            }
        }
        return NaN
    }

    //? A complete number inside the range counts while typing, so an action
    //? next to the field never works with an older one
    function readTyped() {
        if (input.acceptableInput)
            root.change(root.numberIn(input.text, numbers.locale))
    }

    FontMetrics {
        id: metrics
        font.family: root.style.fontFamily
        font.pixelSize: root.style.fontBody
    }

    Text {
        id: label
        objectName: "text"
        height: parent.height
        verticalAlignment: Text.AlignVCenter
        text: root.modelData.label ?? ""
        textFormat: Text.PlainText
        color: root.style.text2
        font.family: root.style.fontFamily
        font.pixelSize: root.style.fontBody
    }

    component Step: Item {
        id: step
        required property int by
        required property var tokens
        signal stepped()

        Accessible.role: Accessible.Button
        Accessible.name: step.by > 0 ? qsTr("Increase") : qsTr("Decrease")
        Accessible.onPressAction: step.stepped()

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            color: stepHover.hovered && step.tokens.hover ? step.tokens.controlHover : "transparent"
        }
        Item {
            anchors.centerIn: parent
            width: 8
            height: 4
            rotation: step.by > 0 ? 180 : 0

            Rectangle { x: -0.5; y: 1; width: 5; height: 1.5; rotation: 45; color: step.tokens.text2; antialiasing: true }
            Rectangle { x: 3; y: 1; width: 5; height: 1.5; rotation: -45; color: step.tokens.text2; antialiasing: true }
        }
        HoverHandler { id: stepHover }
        TapHandler { onTapped: step.stepped() }
    }

    Rectangle {
        id: box
        anchors.right: parent.right
        width: 16 + root.stepWidth + Math.ceil(Math.max(metrics.advanceWidth(String(root.from)), metrics.advanceWidth(String(root.to))))
        height: parent.height
        color: root.style.fieldBg
        border.color: root.classic ? root.style.bevelShadow : root.style.controlBorder
        border.width: root.style.borderWidth
        radius: root.style.radiusControl

        TextInput {
            id: input
            objectName: "input"
            anchors.left: parent.left
            anchors.leftMargin: 6
            anchors.right: parent.right
            anchors.rightMargin: root.stepWidth + 6
            height: parent.height
            horizontalAlignment: TextInput.AlignRight
            verticalAlignment: TextInput.AlignVCenter
            focus: true
            activeFocusOnTab: true
            selectByMouse: true
            clip: true
            inputMethodHints: Qt.ImhFormattedNumbersOnly
            validator: IntValidator {
                id: numbers
                bottom: root.from
                top: root.to
            }
            color: input.acceptableInput ? root.style.text : root.style.dangerText
            selectionColor: root.style.accent
            selectedTextColor: root.style.onAccent
            font.family: root.style.fontFamily
            font.pixelSize: root.style.fontBody

            Accessible.role: Accessible.SpinBox
            Accessible.name: label.text

            onTextEdited: root.readTyped()
            //? What is not a number in the range goes back
            onActiveFocusChanged: {
                if (!input.activeFocus)
                    root.showValue()
            }
            Keys.onUpPressed: root.change(root.value + 1)
            Keys.onDownPressed: root.change(root.value - 1)
        }

        Column {
            anchors.right: parent.right
            Step {
                objectName: "up"
                width: root.stepWidth
                height: box.height / 2
                by: 1
                tokens: root.style
                onStepped: root.change(root.value + 1)
            }
            Step {
                objectName: "down"
                width: root.stepWidth
                height: box.height / 2
                by: -1
                tokens: root.style
                onStepped: root.change(root.value - 1)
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
}

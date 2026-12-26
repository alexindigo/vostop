import QtQuick
import QtQuick.Controls
import QtTest
import Vostop

//? Colors that Qt's own controls receive in the real window, whatever the
//? desktop reports about light and dark
TestCase {
    id: testCase
    name: "ResourcePalette"
    when: windowShown

    Component {
        id: windowComponent
        Main {}
    }

    Component {
        id: controlsComponent
        Item {
            readonly property alias button: enabledButton
            readonly property alias disabledButton: offButton
            readonly property alias field: textField
            readonly property alias disabledField: offField
            readonly property alias disabledLabel: offLabel

            Button { id: enabledButton }
            Button { id: offButton; enabled: false }
            TextField { id: textField }
            TextField { id: offField; enabled: false }
            Label { id: offLabel; enabled: false }
        }
    }

    function cleanup() {
        Settings.uiThemeId = "instrumental"
        Settings.uiColorScheme = "system"
    }

    //? 0 to 1
    function brightness(color) {
        return (color.r * 11 + color.g * 16 + color.b * 5) / 32
    }

    function contrast(first, second) {
        return Math.abs(brightness(first) - brightness(second))
    }

    //? One window for all of them: the colors have to follow a change as well
    function test_controlsFollowTheTheme() {
        const window = createTemporaryObject(windowComponent, null)
        verify(window)
        const controls = createTemporaryObject(controlsComponent, window.contentItem)
        verify(controls)
        const dialog = findChild(window, "preferences")
        verify(dialog)
        for (const theme of ["classic", "graphite", "instrumental"]) {
            for (const scheme of ["light", "dark"]) {
                Settings.uiThemeId = theme
                Settings.uiColorScheme = scheme
                const context = theme + " " + scheme
                compare(controls.button.palette.button, Theme.controlBg, context)
                compare(controls.button.palette.buttonText, Theme.text, context)
                compare(controls.field.palette.base, Theme.fieldBg, context)
                compare(controls.field.palette.text, Theme.text, context)
                compare(dialog.palette.window, Theme.bg, context)
                compare(dialog.palette.windowText, Theme.text, context)
                verify(contrast(Theme.text, Theme.controlBg) > 0.49, context + ": button")
                verify(contrast(Theme.text, Theme.fieldBg) > 0.49, context + ": field")
                verify(contrast(Theme.text, Theme.bg) > 0.49, context + ": dialog")
                compare(controls.disabledButton.palette.buttonText, Theme.textDisabled, context)
                compare(controls.disabledField.palette.text, Theme.textDisabled, context)
                compare(controls.disabledLabel.palette.windowText, Theme.textDisabled, context)
            }
        }
    }
}

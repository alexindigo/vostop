pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Vostop

ApplicationWindow {
    id: root
    width: 1400
    height: 950
    //? Never let the window eat content: the width holds the least the layout and the footer
    //? need, and what does not fit the height scrolls, so only the shell's own parts count
    minimumWidth: Math.ceil(Math.max(panelGrid.minimumWidth, shellFooter.minimumWidth))
    minimumHeight: panelGrid.inset * 2 + shellFooter.implicitHeight
    visible: true
    title: "vostop"
    color: Theme.bg

    //? Controls take their look from here; no control sets its own theme color
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontBody
    palette {
        window: Theme.bg
        base: Theme.fieldBg
        alternateBase: Theme.rowAlt
        button: Theme.controlBg
        brightText: Theme.onAccent
        placeholderText: Theme.text3
        highlight: Theme.accent
        highlightedText: Theme.onAccent
        accent: Theme.accent
        link: Theme.accent
        light: Theme.controlHover
        midlight: Theme.controlHover
        mid: Theme.controlBorder
        dark: Theme.accent
        shadow: Theme.strokeStrong
        toolTipBase: Theme.surface
        toolTipText: Theme.text
        //? Ungrouped roles would also write the disabled colors on a theme change.
        active {
            windowText: Theme.text
            text: Theme.text
            buttonText: Theme.text
        }
        inactive {
            windowText: Theme.text
            text: Theme.text
            buttonText: Theme.text
        }
        disabled {
            windowText: Theme.textDisabled
            text: Theme.textDisabled
            buttonText: Theme.textDisabled
        }
    }

    Shortcut {
        sequence: "Ctrl+,"
        onActivated: preferences.open()
    }

    //? The shell owns the window frame inset — the single outer margin; the
    //? panel engine owns only spacing between siblings (gap single-ownership)
    PanelLayout {
        id: panelGrid
        anchors.fill: parent
        inset: 8
    }

    Connections {
        target: AppActions
        function onSettingsRequested() {
            preferences.open()
        }
        function onQuitRequested() {
            root.close()
        }
    }

    //? Always present, whatever the layout contains, so a broken layout or
    //? panel can never hide the way to fix it
    footer: RowLayout {
        id: shellFooter
        //? Without the text, which shortens to nothing
        readonly property real minimumWidth: problemLabel.Layout.leftMargin + shellFooter.spacing
            + settingsButton.implicitWidth + settingsButton.Layout.rightMargin
        spacing: 8

        Label {
            id: problemLabel
            objectName: "problemLabel"
            Layout.fillWidth: true
            Layout.leftMargin: 8
            text: preferences.problemCount > 0
                ? qsTr("Problems with your files: %1. Details are in Settings.").arg(preferences.problemCount) : ""
            color: Theme.dangerText
            font.pixelSize: Theme.fontSmall
            elide: Text.ElideRight
        }
        Button {
            id: settingsButton
            objectName: "settingsButton"
            Layout.rightMargin: 8
            Layout.bottomMargin: 4
            implicitHeight: Theme.controlHeight
            flat: true
            text: qsTr("Settings")
            ToolTip.visible: hovered
            ToolTip.delay: 500
            ToolTip.text: qsTr("Settings (Ctrl+,)")
            onClicked: preferences.open()
        }
    }

    PreferencesDialog {
        id: preferences
        objectName: "preferences"
        openEditor: (name, path) => WidgetEditor.open(name, path)
    }

    Connections {
        target: WidgetEditor
        function onCompleted(requestId, name, path, accepted, error) {
            preferences.takeEditorReply(requestId, name, path, accepted, error)
        }
    }

    //? Here and not in a panel, so changing the page or the layout cannot
    //? close or redirect an open question
    EndTaskDialog {
        target: ProcessActions.pending
        onConfirmed: ProcessActions.confirmEnd()
        onCancelled: ProcessActions.cancelEnd()
    }
}

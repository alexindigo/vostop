pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Vostop
import "logic/Choices.js" as Choices
import "logic/LayoutTree.js" as LayoutTree
import "logic/Presets.js" as Presets

//? Settings: theme, color scheme and layout as independent choices, presets
//? as a shortcut for a theme and layout pair, and the widget files.
Dialog {
    id: root

    readonly property var themeChoices: Choices.withStored(Choices.themeChoices(Theme.available), Settings.uiThemeId)
    readonly property var layoutChoices: Choices.withStored(Choices.layoutChoices(Catalogue.layouts), Settings.uiLayoutId)
    readonly property var schemeChoices: Choices.withStored([
        { id: "system", label: qsTr("Follow the desktop") },
        { id: "light", label: qsTr("Light") },
        { id: "dark", label: qsTr("Dark") }
    ], Settings.uiColorScheme)
    property var presets: Presets.shippedPresets()
    readonly property var usablePresets: Presets.availablePresets(root.presets, Theme.available, Catalogue.layouts)
    readonly property string activePreset: Presets.activePresetId(root.usablePresets, Settings.uiThemeId,
        Presets.chosenLayout(Settings.uiLayoutId, PanelLayoutBackend.activeId, PanelLayoutBackend.shownName))
    readonly property string shownText: Presets.shownText(Theme.activeId, Theme.available, PanelLayoutBackend.shownName)

    readonly property int problemCount: Catalogue.problems.length + (Settings.storageError !== "" ? 1 : 0)
    //? (name, path) => request id above 0. Asks for the file to be opened; the
    //? answer goes to takeEditorReply later, never from inside this call
    required property var openEditor

    readonly property var widgets: Catalogue.widgets
    readonly property var noWidget: ({ name: "", origin: "", path: "", personalPath: "", bundled: false, personal: false })
    //? What came of the last Edit or Reset, by widget name, so it outlives the
    //? list: {requestId, failed, text, path, help}. requestId is that of the
    //? open question to the editor, 0 without one
    property var widgetFeedback: ({})

    function showFeedback(name, feedback) {
        root.widgetFeedback = Object.assign({}, root.widgetFeedback, { [name]: feedback })
    }

    function editWidget(name) {
        const result = Catalogue.ensurePersonalWidget(name)
        if (result.ok)
            root.requestEditor(name, result.path)
        else
            root.showFeedback(name, { requestId: 0, failed: true, text: result.error, path: "", help: "" })
    }

    function requestEditor(name, path) {
        root.showFeedback(name, {
            requestId: root.openEditor(name, path), failed: false,
            text: qsTr("Asking QML Playground to open your copy..."), path: path, help: ""
        })
    }

    //? Only the newest request of a widget may speak: a later Edit or Reset
    //? has replaced its id
    function takeEditorReply(requestId, name, path, accepted, error) {
        if (root.widgetFeedback[name]?.requestId !== requestId)
            return
        root.showFeedback(name, {
            requestId: 0, failed: !accepted, path: path,
            text: accepted ? qsTr("QML Playground accepted the request to open your copy.") : error,
            help: accepted
                ? qsTr("If it does not appear, choose \"Open a QML file\" in QML Playground and pick the path above. \"Apply to disk\" there updates vostop.")
                : qsTr("Your copy is kept. To edit it, choose \"Open a QML file\" in QML Playground and pick the path above, or use any text editor.")
        })
    }

    function resetWidget(name) {
        const result = Catalogue.resetPersonalWidget(name)
        root.showFeedback(name, {
            requestId: 0, failed: !result.ok, path: "",
            text: result.ok ? qsTr("Uses the installed widget again.") : result.error, help: ""
        })
    }

    //? Feedback grows below the buttons, so it could end up under the edge.
    //? A row the user has scrolled away from is left alone
    function revealRow(row) {
        if (!row || !root.flickable)
            return
        const top = row.mapToItem(root.flickable.contentItem, 0, 0).y
        const isInView = top < root.flickable.contentY + root.flickable.height && top + row.height > root.flickable.contentY
        if (isInView)
            root.flickable.contentY = LayoutTree.revealedY(root.flickable.contentY, root.flickable.height,
                root.flickable.contentHeight, top, row.height)
    }

    function confirmReset(widget) {
        resetDialog.widgetName = widget.name
        resetDialog.widgetPath = widget.personalPath
        resetDialog.open()
    }

    //? Both follow the window alone. Wrapped text must not read the dialog's own
    //? width or availableWidth: it would wrap again while the dialog is still
    //? being resized, and change its height in the middle of that
    readonly property real outerWidth: parent ? Math.min(640, parent.width - 32) : 640
    readonly property real textWidth: Math.max(0, root.outerWidth - root.leftPadding - root.rightPadding)

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: root.outerWidth
    height: parent ? Math.min(implicitHeight, parent.height - 32) : implicitHeight
    modal: true
    title: qsTr("Settings")
    standardButtons: Dialog.Close
    padding: Theme.pad

    background: Rectangle {
        color: Theme.surface
        border.color: Theme.strokeStrong
        border.width: Theme.borderWidth
        radius: Theme.radiusCard
    }

    component SectionTitle: Label {
        color: Theme.text
        font.bold: true
        font.pixelSize: Theme.fontTitle
        Layout.fillWidth: true
        Layout.topMargin: Theme.gap
    }

    component Note: Label {
        textFormat: Text.PlainText
        color: Theme.text2
        font.pixelSize: Theme.fontSmall
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }

    component ChoiceRow: RowLayout {
        id: choiceRow
        required property string label
        required property var choices
        required property string chosen
        signal picked(string choiceId)

        Layout.fillWidth: true
        spacing: Theme.gap

        Label {
            text: choiceRow.label
            color: Theme.text
            Layout.preferredWidth: 120
        }
        ComboBox {
            id: choiceBox
            objectName: "choiceBox"
            //? Basic draws the highlighted delegate on light or midlight.
            //? Keep the selection background and its text a pair.
            palette.light: Theme.sel
            palette.midlight: Theme.sel
            palette.highlight: Theme.sel
            palette.highlightedText: Theme.selText
            Layout.fillWidth: true
            Accessible.name: choiceRow.label
            model: choiceRow.choices
            textRole: "label"
            valueRole: "id"
            //? Follows the box's own model: replacing that resets the index
            currentIndex: Choices.indexOfId(choiceBox.model, choiceRow.chosen)
            onActivated: index => choiceRow.picked(choiceRow.choices[index].id)
        }
    }

    readonly property Flickable flickable: scroller.contentItem as Flickable

    contentItem: ScrollView {
        id: scroller
        clip: true
        contentWidth: root.textWidth

        ColumnLayout {
            width: root.textWidth
            spacing: 6

            SectionTitle {
                visible: root.usablePresets.length > 0
                text: qsTr("Starting points")
            }
            Flow {
                visible: root.usablePresets.length > 0
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: root.usablePresets
                    delegate: Button {
                        id: presetButton
                        required property var modelData
                        objectName: "preset-" + presetButton.modelData.id
                        text: presetButton.modelData.title
                        highlighted: root.activePreset === presetButton.modelData.id
                        onClicked: Presets.applyPreset(presetButton.modelData, Settings)
                    }
                }
            }
            Note {
                objectName: "shownNote"
                text: root.shownText
            }
            Note {
                visible: root.usablePresets.length > 0
                text: qsTr("A starting point sets the theme and the layout. You can change either one.")
            }

            SectionTitle { text: qsTr("Appearance") }
            ChoiceRow {
                objectName: "themeRow"
                label: qsTr("Theme")
                choices: root.themeChoices
                chosen: Settings.uiThemeId
                onPicked: choiceId => Settings.uiThemeId = choiceId
            }
            ChoiceRow {
                objectName: "schemeRow"
                label: qsTr("Colors")
                choices: root.schemeChoices
                chosen: Settings.uiColorScheme
                onPicked: choiceId => Settings.uiColorScheme = choiceId
            }

            SectionTitle { text: qsTr("Layout") }
            ChoiceRow {
                objectName: "layoutRow"
                label: qsTr("Layout")
                choices: root.layoutChoices
                chosen: Settings.uiLayoutId
                onPicked: choiceId => Settings.uiLayoutId = choiceId
            }
            Note { text: qsTr("Automatic uses your layout.json when there is one, else System Monitor. vostop never changes that file.") }

            SectionTitle { text: qsTr("Widgets") }
            Note { text: qsTr("Edit makes your own copy of a widget file and opens it in Atmosphera's QML Playground. Its preview shows sample data. vostop changes when you use \"Apply to disk\" there, or save the file in any editor.") }
            Repeater {
                //? A count, so a new list keeps the rows, the scroll place and the keyboard
                model: root.widgets.length
                delegate: ColumnLayout {
                    id: widgetRow
                    required property int index
                    readonly property var widget: root.widgets[widgetRow.index] ?? root.noWidget
                    readonly property var feedback: root.widgetFeedback[widgetRow.widget.name] ?? null
                    objectName: "widgetRow_" + widgetRow.widget.name
                    Layout.fillWidth: true
                    spacing: 2

                    onHeightChanged: {
                        if (widgetRow.feedback !== null)
                            Qt.callLater(root.revealRow, widgetRow)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.gap

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Label {
                                text: widgetRow.widget.origin === "personal"
                                    ? qsTr("%1 (your copy)").arg(widgetRow.widget.name) : widgetRow.widget.name
                                textFormat: Text.PlainText
                                color: Theme.text
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Label {
                                text: widgetRow.widget.path
                                textFormat: Text.PlainText
                                color: Theme.text3
                                font.pixelSize: Theme.fontSmall
                                elide: Text.ElideMiddle
                                Layout.fillWidth: true
                            }
                        }
                        Button {
                            objectName: "editButton"
                            implicitHeight: Theme.controlHeight
                            text: qsTr("Edit")
                            Accessible.name: qsTr("Edit %1").arg(widgetRow.widget.name)
                            onClicked: root.editWidget(widgetRow.widget.name)
                        }
                        Button {
                            objectName: "resetButton"
                            implicitHeight: Theme.controlHeight
                            text: qsTr("Reset")
                            Accessible.name: qsTr("Reset %1").arg(widgetRow.widget.name)
                            enabled: widgetRow.widget.personal && widgetRow.widget.bundled
                            onClicked: root.confirmReset(widgetRow.widget)
                        }
                    }
                    Note {
                        objectName: "feedbackText"
                        visible: widgetRow.feedback !== null
                        text: widgetRow.feedback?.text ?? ""
                        color: widgetRow.feedback?.failed ? Theme.dangerText : Theme.text2
                    }
                    TextEdit {
                        id: feedbackPath
                        objectName: "feedbackPath"
                        Layout.fillWidth: true
                        visible: feedbackPath.text !== ""
                        text: widgetRow.feedback?.path ?? ""
                        textFormat: TextEdit.PlainText
                        wrapMode: TextEdit.WrapAnywhere
                        readOnly: true
                        selectByMouse: true
                        selectByKeyboard: true
                        activeFocusOnTab: true
                        color: Theme.text
                        selectionColor: Theme.sel
                        selectedTextColor: Theme.selText
                        font.family: Theme.monoFamily
                        font.pixelSize: Theme.fontSmall
                        Accessible.name: qsTr("Path of your copy of %1").arg(widgetRow.widget.name)

                        //? A read-only text shows no cursor
                        Rectangle {
                            anchors.fill: parent
                            visible: feedbackPath.activeFocus
                            color: "transparent"
                            border.color: Theme.focus
                            border.width: Theme.focusWidth
                        }
                    }
                    Note {
                        objectName: "feedbackHelp"
                        visible: widgetRow.feedback !== null && widgetRow.feedback.help !== ""
                        text: widgetRow.feedback?.help ?? ""
                    }
                }
            }

            SectionTitle {
                visible: root.problemCount > 0
                text: qsTr("Problems")
            }
            Note {
                visible: Settings.storageError !== ""
                text: Settings.storageError
                color: Theme.dangerText
            }
            Repeater {
                model: Catalogue.problems
                delegate: Note {
                    id: problemNote
                    required property var modelData
                    text: problemNote.modelData.kind + " / " + problemNote.modelData.name + "\n" + problemNote.modelData.message
                    color: Theme.dangerText
                }
            }
        }
    }

    readonly property Dialog confirmation: Dialog {
        id: resetDialog
        objectName: "resetDialog"

        property string widgetName: ""
        property string widgetPath: ""
        //? As in Settings itself
        readonly property real outerWidth: parent ? Math.min(440, parent.width - 32) : 440
        readonly property real textWidth: Math.max(0, resetDialog.outerWidth - resetDialog.leftPadding - resetDialog.rightPadding)

        parent: root.parent
        anchors.centerIn: parent
        width: resetDialog.outerWidth
        height: parent ? Math.min(implicitHeight, parent.height - 32) : implicitHeight
        modal: true
        title: qsTr("Discard your copy of %1?").arg(resetDialog.widgetName)
        standardButtons: Dialog.Cancel | Dialog.Discard

        background: Rectangle {
            color: Theme.surface
            border.color: Theme.strokeStrong
            border.width: Theme.borderWidth
            radius: Theme.radiusCard
        }

        onOpened: resetDialog.standardButton(Dialog.Cancel).forceActiveFocus()
        onDiscarded: {
            resetDialog.close()
            root.resetWidget(resetDialog.widgetName)
        }

        //? Scrolls, so a very long path cannot run over the buttons
        contentItem: ScrollView {
            clip: true
            contentWidth: resetDialog.textWidth

            Label {
                objectName: "resetText"
                width: resetDialog.textWidth
                text: qsTr("This deletes %1 and your changes in it. vostop goes back to the installed widget.\n\nA draft and the versions in QML Playground are not erased. Using \"Apply to disk\" there later creates your copy again.").arg(resetDialog.widgetPath)
                textFormat: Text.PlainText
                color: Theme.text
                wrapMode: Text.Wrap
            }
        }
    }
}

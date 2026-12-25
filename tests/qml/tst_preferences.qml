import QtQuick
import QtQuick.Controls
import QtTest
import Vostop
import VostopTest
import "../../qml/logic/Choices.js" as Choices
import "../../qml/logic/Presets.js" as Presets

Item {
    id: scene
    width: 800
    height: 700

    //? A stand-in for the editor: it only notes the requests, and the tests answer them
    QtObject {
        id: editor
        property var requests: []

        function open(name, path) {
            editor.requests = editor.requests.concat([{ id: editor.requests.length + 1, name: name, path: path }])
            return editor.requests.length
        }

        function reply(request, error) {
            dialog.takeEditorReply(request.id, request.name, request.path, error === "", error)
        }
    }

    PreferencesDialog {
        id: dialog
        openEditor: (name, path) => editor.open(name, path)
    }

    Component {
        id: preferencesComponent
        PreferencesDialog {
            openEditor: (name, path) => editor.open(name, path)
        }
    }

    //? Stands in for the overlay of a window that has no size yet
    Component {
        id: unsizedComponent
        Item {
            id: host
            readonly property alias preferences: hosted
            PreferencesDialog {
                id: hosted
                parent: host
                openEditor: (name, path) => editor.open(name, path)
            }
        }
    }

    Component {
        id: windowComponent
        Main {}
    }

    Component {
        id: spyComponent
        SignalSpy {}
    }

    SignalSpy {
        id: editorSpy
        target: WidgetEditor
        signalName: "completed"
    }

    TestCase {
        name: "Preferences"
        when: windowShown

        readonly property var samplePresets: [
            { id: "a", title: "A", theme: "classic", layout: "tasks" },
            { id: "b", title: "B", theme: "graphite", layout: "activity" }
        ]

        function init() {
            failOnWarning(/TypeError|ReferenceError|Unable to assign|[Bb]inding loop/)
        }

        function cleanup() {
            dialog.confirmation.close()
            dialog.close()
            Settings.uiThemeId = "instrumental"
            Settings.uiColorScheme = "system"
            Settings.uiLayoutId = "auto"
            dialog.widgetFeedback = {}
            editor.requests = []
            scrollToTop()
        }

        //? The dialogs are shared, and closing keeps their scroll position
        function scrollToTop() {
            for (const view of [dialog.flickable, dialog.confirmation.contentItem.contentItem])
                view.contentY = 0
        }

        function widgetEntry(name) {
            return Catalogue.widgets.find(entry => entry.name === name)
        }

        function row(name) {
            const found = findChild(dialog.contentItem, "widgetRow_" + name)
            verify(found, name)
            return found
        }

        //? A text of the feedback in the widget's own row, empty while hidden
        function shown(name, part) {
            const item = findChild(row(name), part)
            verify(item, part)
            return item.visible ? item.text : ""
        }

        function edit(name) {
            findChild(row(name), "editButton").clicked()
            return editor.requests[editor.requests.length - 1]
        }

        function openDialog() {
            dialog.open()
            tryCompare(dialog, "opened", true)
        }

        function test_themeChoicesNamePersonalCopies() {
            const choices = Choices.themeChoices([
                { id: "classic", title: "Classic 3D", origin: "installed" },
                { id: "mine", title: "Mine", origin: "personal" }
            ])
            compare(choices[0], { id: "classic", label: "Classic 3D" })
            compare(choices[1].id, "mine")
            verify(choices[1].label !== "Mine")
        }

        function test_layoutChoicesStartWithAutomatic() {
            const choices = Choices.layoutChoices([{ name: "mine", origin: "installed" }])
            compare(choices.map(choice => choice.id), ["auto", "mine"])
        }

        function test_unknownStoredIdStaysListed() {
            const choices = [{ id: "a", label: "A" }]
            compare(Choices.withStored(choices, "a"), choices)
            const extended = Choices.withStored(choices, "gone")
            compare(Choices.indexOfId(extended, "gone"), 1)
            compare(Choices.indexOfId(choices, "gone"), -1)
        }

        function test_presetsNeedThemeAndLayout() {
            const usable = Presets.availablePresets(samplePresets, [{ id: "classic" }, { id: "graphite" }], [{ name: "tasks" }])
            compare(usable.map(preset => preset.id), ["a"])
        }

        function test_presetIsAPairOfChoices() {
            const settings = { uiThemeId: "x", uiLayoutId: "y" }
            Presets.applyPreset(samplePresets[1], settings)
            compare(settings, { uiThemeId: "graphite", uiLayoutId: "activity" })
            compare(Presets.activePresetId(samplePresets, "graphite", "activity"), "b")
            compare(Presets.activePresetId(samplePresets, "classic", "activity"), "")
        }

        function test_onlyWhatIsShownCounts() {
            compare(Presets.chosenLayout("auto", "auto", "dashboard"), "dashboard")
            compare(Presets.chosenLayout("auto", "auto", "layout.json"), "layout.json")
            compare(Presets.chosenLayout("mine", "mine", "mine"), "mine")
            compare(Presets.chosenLayout("gone", "auto", "dashboard"), "", "a missing choice is no preset")
            const presets = Presets.shippedPresets()
            compare(Presets.activePresetId(presets, "instrumental", "dashboard"), "system-monitor")
            for (const name of ["", "layout.json", "mine"])
                compare(Presets.activePresetId(presets, "instrumental", name), "")
        }

        function test_shownTextNamesThePair() {
            const themes = [{ id: "classic", title: "Classic 3D" }]
            verify(Presets.shownText("classic", themes, "dashboard").includes("Classic 3D"))
            verify(Presets.shownText("classic", themes, "dashboard").includes("System Monitor"))
            verify(Presets.shownText("classic", themes, "layout.json").includes("your layout.json"))
            verify(Presets.shownText("classic", themes, "").includes("built-in"))
            verify(Presets.shownText("other", themes, "mine").includes("mine"))
        }

        function test_shippedLayoutsHaveNames() {
            const labels = Choices.layoutChoices(["dashboard", "task-manager", "activity-monitor", "mine"]
                .map(name => ({ name: name, origin: "installed" }))).map(choice => choice.label)
            compare(labels, ["Automatic", "System Monitor", "Task Manager", "Activity Monitor", "mine"])
        }

        function presetButton(id) {
            const button = findChild(dialog.contentItem, "preset-" + id)
            verify(button, id)
            return button
        }

        //? Automatic stays the choice while its pair is marked as shown
        function test_freshProfileShowsItsPair() {
            Settings.uiThemeId = "instrumental"
            Settings.uiLayoutId = "auto"
            openDialog()
            compare(PanelLayoutBackend.shownName, "dashboard")
            compare(dialog.activePreset, "system-monitor")
            verify(presetButton("system-monitor").highlighted)
            compare(findChild(findChild(dialog.contentItem, "layoutRow"), "choiceBox").currentValue, "auto")
            verify(findChild(dialog.contentItem, "shownNote").text.includes("System Monitor"))
        }

        function test_presetsAndMixedPairs() {
            openDialog()
            for (const preset of Presets.shippedPresets()) {
                presetButton(preset.id).clicked()
                compare([Settings.uiThemeId, Settings.uiLayoutId], [preset.theme, preset.layout])
                compare(PanelLayoutBackend.shownName, preset.layout)
                compare(dialog.activePreset, preset.id)
            }
            findChild(dialog.contentItem, "themeRow").picked("classic")
            compare(Settings.uiLayoutId, "dashboard")
            compare(dialog.activePreset, "")
            const shown = findChild(dialog.contentItem, "shownNote").text
            verify(shown.includes("Classic 3D") && shown.includes("System Monitor"))
        }

        function test_missingLayoutIsNoPreset() {
            Settings.uiLayoutId = "future-y"
            compare(PanelLayoutBackend.shownName, "dashboard")
            compare(dialog.activePreset, "")
            compare(Settings.uiLayoutId, "future-y")
        }

        function test_choosersChangeOneSettingEach() {
            Settings.uiThemeId = "instrumental"
            Settings.uiColorScheme = "system"
            Settings.uiLayoutId = "auto"
            openDialog()
            findChild(dialog.contentItem, "themeRow").picked("classic")
            compare(Settings.uiThemeId, "classic")
            compare(Settings.uiLayoutId, "auto")
            compare(Settings.uiColorScheme, "system")
            findChild(dialog.contentItem, "schemeRow").picked("dark")
            compare(Settings.uiColorScheme, "dark")
            compare(Settings.uiThemeId, "classic")
            const box = findChild(findChild(dialog.contentItem, "themeRow"), "choiceBox")
            compare(box.currentValue, "classic")
        }

        function test_selectedChoiceUsesSelectionColors() {
            Settings.uiThemeId = "graphite"
            Settings.uiColorScheme = "light"
            openDialog()
            const box = findChild(findChild(dialog.contentItem, "themeRow"), "choiceBox")
            mouseClick(box)
            tryVerify(() => box.popup.opened && box.popup.contentItem.currentItem !== null)
            const choice = box.popup.contentItem.currentItem
            verify(choice.highlighted)
            compare(choice.background.color, Theme.sel)
            compare(choice.contentItem.color, Theme.selText)
            box.popup.close()
        }

        function test_unavailableChoiceIsShown() {
            Settings.uiThemeId = "future-x"
            openDialog()
            const box = findChild(findChild(dialog.contentItem, "themeRow"), "choiceBox")
            compare(box.currentValue, "future-x")
            compare(Settings.uiThemeId, "future-x")
            verify(dialog.problemCount > 0)
            Settings.uiThemeId = "instrumental"
        }

        function test_unavailableSchemeIsShown() {
            Settings.uiColorScheme = "sepia"
            openDialog()
            const box = findChild(findChild(dialog.contentItem, "schemeRow"), "choiceBox")
            compare(box.currentValue, "sepia")
            verify(box.currentText.includes("not available"))
            compare(box.count, 4)
            compare(Settings.uiColorScheme, "sepia")
            findChild(dialog.contentItem, "schemeRow").picked("light")
            compare(Settings.uiColorScheme, "light")
            compare(box.currentValue, "light")
            compare(box.count, 3)
        }

        function test_editKeepsAnExistingCopy() {
            const content = ConfigFiles.read("widgets/HistoryGraph.qml")
            openDialog()
            const request = edit("HistoryGraph")
            compare(editor.requests.length, 1)
            compare(request.name, "HistoryGraph")
            compare(request.path, widgetEntry("HistoryGraph").personalPath)
            compare(ConfigFiles.read("widgets/HistoryGraph.qml"), content)
        }

        function test_failedCopyOpensNothing() {
            dialog.editWidget("NoSuchWidget")
            compare(editor.requests.length, 0)
            verify(dialog.widgetFeedback.NoSuchWidget.failed)
            verify(dialog.widgetFeedback.NoSuchWidget.text !== "")
        }

        //? Taking the request is all the reply says, so no text claims more
        function test_acceptedIsNotOpened() {
            openDialog()
            const request = edit("Heading")
            compare(shown("Heading", "feedbackPath"), request.path)
            const waiting = shown("Heading", "feedbackText")
            editor.reply(request, "")
            verify(shown("Heading", "feedbackText") !== waiting)
            verify(shown("Heading", "feedbackText").includes("accepted"))
            verify(shown("Heading", "feedbackHelp").includes("If it does not appear"))
            compare(shown("Heading", "feedbackPath"), request.path)
        }

        function test_refusalShowsPathAndOtherRoute() {
            openDialog()
            const request = edit("Heading")
            const error = "<b>not</b> enabled"
            editor.reply(request, error)
            const text = findChild(row("Heading"), "feedbackText")
            verify(text.visible)
            compare(text.text, error)
            compare(text.textFormat, Text.PlainText)
            compare(text.color, Theme.dangerText)
            verify(shown("Heading", "feedbackHelp").includes("Open a QML file"))

            const path = findChild(row("Heading"), "feedbackPath")
            compare(path.text, request.path)
            verify(path.readOnly)
            path.forceActiveFocus()
            keyClick(Qt.Key_A, Qt.ControlModifier)
            compare(path.selectedText, request.path)
            verify(ConfigFiles.read("widgets/Heading.qml") !== "")
        }

        function test_repliesOutOfOrderReachTheirWidget() {
            openDialog()
            const first = edit("Heading")
            const second = edit("ValueText")
            editor.reply(second, "")
            editor.reply(first, "refused")
            compare(shown("Heading", "feedbackText"), "refused")
            compare(shown("Heading", "feedbackPath"), widgetEntry("Heading").personalPath)
            verify(shown("ValueText", "feedbackText").includes("accepted"))
            compare(shown("ValueText", "feedbackPath"), widgetEntry("ValueText").personalPath)
            verify(first.path !== second.path)
        }

        function test_sameFileTwiceHearsTheNewestOnly() {
            openDialog()
            const first = edit("Heading")
            const second = edit("Heading")
            compare(first.path, second.path)
            verify(first.id !== second.id)
            const waiting = shown("Heading", "feedbackText")
            editor.reply(first, "too late")
            compare(shown("Heading", "feedbackText"), waiting)
            editor.reply(second, "")
            verify(shown("Heading", "feedbackText").includes("accepted"))
            editor.reply(first, "too late")
            verify(shown("Heading", "feedbackText").includes("accepted"))
        }

        //? A new list keeps the rows, so also the keyboard, and the feedback
        function test_feedbackOutlivesANewList() {
            openDialog()
            const request = edit("Heading")
            const before = row("Heading")
            findChild(before, "editButton").forceActiveFocus()
            const content = ConfigFiles.read("widgets/ValueText.qml")
            const lists = createTemporaryObject(spyComponent, scene, { target: Catalogue, signalName: "entriesChanged" })
            verify(ConfigFiles.save("widgets/ValueText.qml", content + "\n"))
            tryVerify(() => lists.count > 0)
            verify(row("Heading") === before)
            verify(findChild(before, "editButton").activeFocus)
            editor.reply(request, "refused")
            compare(shown("Heading", "feedbackText"), "refused")
            verify(ConfigFiles.save("widgets/ValueText.qml", content))
        }

        //? A widget that sorts in before moves the rows, not the feedback
        function test_feedbackFollowsTheNameInTheList() {
            openDialog()
            const request = edit("Heading")
            verify(ConfigFiles.save("widgets/AaOwn.qml", "import QtQuick\nItem {}\n"))
            tryVerify(() => widgetEntry("AaOwn") !== undefined)
            editor.reply(request, "refused")
            compare(shown("Heading", "feedbackText"), "refused")
            compare(shown("AaOwn", "feedbackText"), "")
            verify(ConfigFiles.remove("widgets/AaOwn.qml"))
            tryVerify(() => widgetEntry("AaOwn") === undefined)
            compare(shown("Heading", "feedbackText"), "refused")
        }

        function isInView(item) {
            const top = item.mapToItem(dialog.flickable, 0, 0).y
            return top >= -0.5 && top + item.height <= dialog.flickable.height + 0.5
        }

        //? With the last row at the lower edge, all of its feedback comes into view
        function test_feedbackIsInViewWhereEditWasPressed() {
            openDialog()
            const flickable = dialog.flickable
            verify(flickable)
            const button = findChild(row("ValueText"), "editButton")
            tryVerify(() => flickable.contentHeight > flickable.height)
            flickable.contentY = row("ValueText").mapToItem(flickable.contentItem, 0, 0).y + row("ValueText").height - flickable.height
            tryVerify(() => isInView(button))
            const request = edit("ValueText")
            tryVerify(() => isInView(row("ValueText")))
            editor.reply(request, "refused")
            tryVerify(() => shown("ValueText", "feedbackHelp") !== "" && isInView(findChild(row("ValueText"), "feedbackHelp")))
        }

        function test_nextTestStartsAtTheTop() {
            openDialog()
            const flickable = dialog.flickable
            tryVerify(() => flickable.contentHeight > flickable.height)
            flickable.contentY = flickable.contentHeight - flickable.height
            verify(!isInView(findChild(dialog.contentItem, "themeRow")))
            cleanup()
            openDialog()
            compare(flickable.contentY, 0)
            verify(isInView(findChild(dialog.contentItem, "themeRow")))
        }

        function test_resetSilencesALateReply() {
            const content = ConfigFiles.read("widgets/Heading.qml")
            openDialog()
            const request = edit("Heading")
            const canReset = widgetEntry("Heading").bundled
            dialog.resetWidget("Heading")
            compare(dialog.widgetFeedback.Heading.failed, !canReset)
            const outcome = shown("Heading", "feedbackText")
            compare(shown("Heading", "feedbackPath"), "")
            editor.reply(request, "too late")
            compare(shown("Heading", "feedbackText"), outcome)
            verify(ConfigFiles.save("widgets/Heading.qml", content))
            tryVerify(() => widgetEntry("Heading").personal)
        }

        function test_resetTellsAboutDrafts() {
            openDialog()
            dialog.confirmReset(widgetEntry("Heading"))
            tryCompare(dialog.confirmation, "opened", true)
            const text = findChild(dialog.confirmation.contentItem, "resetText").text
            verify(text.includes(widgetEntry("Heading").personalPath))
            verify(text.includes("draft") && text.includes("Apply to disk"))
        }

        //? The registered type itself. A path that is not absolute is refused
        //? before any command starts, so nothing opens on any machine
        function test_editorIsRegistered() {
            editorSpy.clear()
            const first = WidgetEditor.open("Heading", "Heading.qml")
            const second = WidgetEditor.open("ValueText", "ValueText.qml")
            verify(first > 0 && second > 0 && first !== second)
            compare(editorSpy.count, 0)
            tryCompare(editorSpy, "count", 2)
            const reply = editorSpy.signalArguments[0]
            compare([reply[0], reply[1], reply[2], reply[3]], [first, "Heading", "Heading.qml", false])
            verify(reply[4].includes("Heading.qml"))
            compare(editorSpy.signalArguments[1][0], second)
        }

        function test_shellConnectsTheEditor() {
            const window = createTemporaryObject(windowComponent, null, { visible: false })
            verify(window)
            const preferences = findChild(window, "preferences")
            verify(preferences)
            preferences.requestEditor("Heading", "Heading.qml")
            verify(preferences.widgetFeedback.Heading.requestId > 0)
            tryVerify(() => preferences.widgetFeedback.Heading.failed)
            compare(preferences.widgetFeedback.Heading.path, "Heading.qml")
            compare(dialog.widgetFeedback.Heading, undefined)
        }

        function longPath(folders) {
            return "/home/" + "a-rather-long-folder/".repeat(folders) + "Heading.qml"
        }

        //? Made inside the test, so a binding loop at creation fails it too
        function test_newDialogsHaveNoSizingLoop() {
            const fresh = createTemporaryObject(preferencesComponent, scene)
            verify(fresh)
            fresh.open()
            tryCompare(fresh, "opened", true)
            fresh.confirmReset({ name: "Heading", personalPath: longPath(4) })
            tryCompare(fresh.confirmation, "opened", true)
            fresh.confirmation.close()
            fresh.close()
            tryCompare(fresh, "visible", false)
        }

        //? At startup the overlay is empty until the window gets its size, and
        //? the closed dialogs follow it. The height goes first: an overlay
        //? already has its new height when it reports the new width
        function test_closedDialogsFollowAnOverlayWithoutSize() {
            const host = createTemporaryObject(unsizedComponent, scene)
            verify(host)
            const settings = host.preferences
            const question = settings.confirmation
            compare([host.width, host.height], [0, 0])
            verify(settings.parent === host && question.parent === host)
            const text = findChild(question.contentItem, "resetText")
            verify(text)

            for (const size of [[1400, 950], [300, 400], [0, 0], [1400, 950]]) {
                host.height = size[1]
                host.width = size[0]
                compare(settings.width, Math.min(640, size[0] - 32))
                compare(question.width, Math.min(440, size[0] - 32))
                compare(question.height, Math.min(question.implicitHeight, size[1] - 32))
                compare(text.width, question.availableWidth)
            }
            verify(text.lineCount > 3, "the text is wrapped")
            verify(!settings.visible && !question.visible)
        }

        //? The real window, from hidden to shown
        function test_windowStartHasNoSizingLoop() {
            const window = createTemporaryObject(windowComponent, null, { visible: false })
            verify(window)
            const preferences = findChild(window, "preferences")
            verify(preferences)
            window.show()
            tryVerify(() => preferences.parent !== null && preferences.parent.width > 472)
            compare(preferences.confirmation.width, 440)
            const text = findChild(preferences.confirmation.contentItem, "resetText")
            compare(text.width, preferences.confirmation.availableWidth)
        }

        function test_settingsWrapInsideTheDialog() {
            openDialog()
            const request = edit("Heading")
            dialog.takeEditorReply(request.id, "Heading", longPath(20), false, "refused")
            const path = findChild(row("Heading"), "feedbackPath")
            compare(path.text, longPath(20))
            tryVerify(() => path.lineCount > 1 && path.height >= path.contentHeight)
            verify(path.width <= dialog.availableWidth)
            compare(dialog.flickable.contentWidth, dialog.availableWidth)
            compare(dialog.flickable.width, dialog.availableWidth)
        }

        function test_resetQuestionStaysReadable_data() {
            return [
                { tag: "short path", folders: 1, scrolls: false },
                { tag: "long path", folders: 20, scrolls: false },
                { tag: "path taller than the window", folders: 400, scrolls: true }
            ]
        }

        //? All of the text can be reached, and the buttons stay below it in the window
        function test_resetQuestionStaysReadable(data) {
            openDialog()
            const question = dialog.confirmation
            dialog.confirmReset({ name: "Heading", personalPath: longPath(data.folders) })
            tryCompare(question, "opened", true)
            const text = findChild(question.contentItem, "resetText")
            verify(text)
            verify(text.text.includes(longPath(data.folders)))
            compare(text.width, question.availableWidth)
            verify(text.contentWidth <= text.width + 0.5)

            const view = question.contentItem.contentItem
            tryCompare(view, "contentHeight", text.implicitHeight)
            compare(view.contentHeight > view.height + 0.5, data.scrolls)
            view.contentY = Math.max(0, view.contentHeight - view.height)
            const textEnd = text.mapToItem(question.footer, 0, text.height).y
            verify(textEnd <= 0.5, "the text ends above the buttons")

            for (const which of [Dialog.Cancel, Dialog.Discard]) {
                const button = question.standardButton(which)
                verify(button.visible)
                const top = button.mapToItem(question.parent, 0, 0).y
                verify(top >= 0 && top + button.height <= question.parent.height)
            }
            const cancel = question.standardButton(Dialog.Cancel)
            tryCompare(cancel, "activeFocus", true)
            keyClick(Qt.Key_Space)
            tryCompare(question, "visible", false)
            compare(dialog.widgetFeedback.Heading, undefined, "nothing was reset")
        }

        function test_resetAsksFirst() {
            openDialog()
            const widget = Catalogue.widgets.find(entry => entry.name === "HistoryGraph")
            dialog.confirmReset(widget)
            tryCompare(dialog.confirmation, "opened", true)
            dialog.confirmation.reject()
            tryCompare(dialog.confirmation, "visible", false)
            verify(Catalogue.widgets.find(entry => entry.name === "HistoryGraph").personal)
        }
    }
}

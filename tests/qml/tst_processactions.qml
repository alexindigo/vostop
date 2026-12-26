import QtQuick
import QtTest
import Vostop
import Top
import "LayoutFixture.js" as Fixture
import "ProcessFixture.js" as Processes
import "../../qml/logic/ProcText.js" as ProcText

//? The open question, the shared actions and the panels together, with the
//? live list but without a real signal: every send goes to a fake
Item {
    id: scene
    width: 1000
    height: 800

    PanelLayout {
        id: layout
        anchors.fill: parent
        tree: Fixture.node({ source: "ProcessList" })
    }

    EndTaskDialog {
        id: dialog
        target: ProcessActions.pending
        onConfirmed: ProcessActions.confirmEnd()
        onCancelled: ProcessActions.cancelEnd()
    }

    TestCase {
        name: "ProcessActions"
        when: windowShown

        property var sent: []
        property var niced: []

        function initTestCase() {
            ProcessActions.send = (identity, name) => sent.push([identity, name])
            ProcessActions.apply = (identity, nice) => niced.push([identity, nice])
            tryVerify(() => ProcView.list("all").processCount > 1, 20000)
            settle()
        }

        function init() {
            failOnWarning(/TypeError|ReferenceError|Unable to assign|[Bb]inding loop/)
            sent = []
            niced = []
            ProcessActions.outcome = {}
            ProcView.grouped = false
            ProcView.filter = ""
            ProcView.sortBy("pid", false)
            Settings.pauseProcList = false
            ProcessModel.selectedPid = 0
        }

        function cleanup() {
            ProcessActions.cancelEnd()
            tryCompare(dialog, "visible", false)
            ProcessActions.outcome = {}
            ProcessModel.selectedPid = 0
            Settings.procFilterKernel = false
            Settings.uiThemeId = "instrumental"
        }

        //? Every VostopPanel below that
        function panelsIn(item) {
            if (item.sourceName !== undefined && item.panelItem !== undefined)
                return [item]
            let found = []
            for (let i = 0; i < item.children.length; ++i)
                found = found.concat(panelsIn(item.children[i]))
            return found
        }

        //? Panels are created asynchronously and their parts can be found
        //? before the rest exists, so one part says nothing about the others.
        //? A panel hands out its item once all of it is there
        function settle() {
            tryVerify(() => {
                const panels = panelsIn(layout)
                return panels.length > 0 && panels.every(panel => panel.panelItem !== null)
            }, 10000, "every panel is complete")
            verify(waitForPolish(layout.Window.window))
        }

        function show(tree) {
            layout.tree = tree
            settle()
        }

        //? Where the item is drawn, after any pending layout
        function click(item) {
            verify(item)
            verify(waitForPolish(layout.Window.window))
            mouseClick(item)
        }

        //? Lowest ids first, so these stay for the whole test
        function selectFirst() {
            tryVerify(() => {
                ProcessModel.selectedPid = 0
                ProcView.moveSelection("all", 1)
                return ProcView.selectedState === "running"
            })
            return ProcessModel.selectedPid
        }

        function ask() {
            const pid = selectFirst()
            AppActions.dispatch("proc.endTask")
            tryCompare(dialog, "opened", true)
            return pid
        }

        function button(name) {
            return findChild(dialog.footer, name).item
        }

        //? The keyboard goes to the details, which scroll into view
        function test_infoGoesToTheDetails() {
            show(Fixture.box("cols", [
                Fixture.node({ source: "ProcessToolbar", grow: 0, props: { items: ["info", "filter"] } }),
                Fixture.node({ source: "ProcessTable", minHeight: 900 }),
                Fixture.node({ source: "ProcessDetail", grow: 0 })]))
            const info = findChild(layout, "toolbarInfo")
            verify(!info.modelData.enabled)
            verify(!AppActions.isPossible("proc.info"))
            const pid = selectFirst()
            verify(info.modelData.enabled)
            tryVerify(() => findChild(layout, "niceBox") !== null)
            const scroller = findChild(layout, "layoutScroller")
            tryVerify(() => scroller.contentHeight > scroller.height)
            compare(scroller.contentY, 0)
            click(info)
            const input = findChild(findChild(layout, "niceBox"), "input")
            tryCompare(input, "activeFocus", true)
            const details = findChild(layout, "processDetail")
            tryVerify(() => {
                const top = details.mapToItem(layout, 0, 0).y
                return top >= 0 && top + details.height <= layout.height + 0.5
            })
            compare(ProcessModel.selectedPid, pid)
            compare(sent, [])
            AppActions.dispatch("proc.search")
            tryVerify(() => findChild(findChild(layout, "processFilter"), "input").activeFocus)
            tryCompare(scroller, "contentY", 0)
            show(Fixture.node({ source: "ProcessList" }))
        }

        function detailLine(name) {
            return findChild(findChild(layout, "processDetail"), name).text
        }

        //? Hiding the kernel threads takes the selected one off the list, which
        //? ends the selection. Its last details stay, also when its id is back
        function test_lastDetailsStay() {
            ProcView.select(2)
            if (ProcView.selectedName !== "kthreadd")
                skip("no kernel threads here")
            compare(detailLine("facts"), "Reading details...")
            tryVerify(() => ProcessModel.detailValid && detailLine("facts").includes("threads: "), 20000)
            compare(detailLine("facts"), ProcText.detailFacts(ProcessModel, "running"))

            Settings.procFilterKernel = true
            tryCompare(ProcView, "selectedState", "gone", 20000)
            const last = detailLine("facts")
            verify(last.includes("threads: "))
            verify(detailLine("notice") !== "")
            verify(detailLine("title").includes("kthreadd") && detailLine("title").includes("PID 2"))
            compare(detailLine("files"), "")
            compare(ProcessModel.selectedPid, 0)
            verify(!AppActions.isPossible("proc.endTask"))

            Settings.procFilterKernel = false
            tryVerify(() => ProcView.list("all").rowOfPid(2) >= 0, 20000)
            verify(!findChild(layout, "process-2")?.selected, "nothing is highlighted")
            compare(ProcView.selectedState, "gone")
            compare(detailLine("facts"), last)
            show(Fixture.node({ source: "CpuCard" }))
            show(Fixture.node({ source: "ProcessList" }))
            compare(detailLine("facts"), last)

            ProcView.select(2)
            compare(ProcView.selectedState, "running")
            compare(detailLine("facts"), "Reading details...")
            tryVerify(() => detailLine("facts").startsWith(ProcessModel.detailStatus + ", threads: "), 20000)
        }

        function test_nothingSelectedAsksNothing() {
            AppActions.dispatch("proc.endTask", 1)
            AppActions.dispatch("proc.renice", 5)
            compare(ProcessActions.pending, null)
            verify(!dialog.visible)
            compare(sent, [])
            compare(niced, [])
        }

        function test_cancelHasTheFocusAndSendsNothing() {
            ask()
            verify(button("cancelButton").activeFocus)
            keyClick(Qt.Key_Return)
            tryCompare(dialog, "visible", false)
            compare(ProcessActions.pending, null)
            compare(sent, [])
        }

        function test_escapeSendsNothing() {
            ask()
            keyClick(Qt.Key_Escape)
            tryCompare(dialog, "visible", false)
            compare(ProcessActions.pending, null)
            compare(sent, [])
        }

        function test_questionKeepsItsProcess() {
            const pid = ask()
            const target = ProcessActions.pending
            const name = ProcView.selectedName
            compare(target.identity, ProcessModel.selectedIdentity)
            ProcView.moveSelection("all", 1)
            verify(ProcessModel.selectedPid !== pid)
            AppActions.dispatch("proc.endTask")
            compare(ProcessActions.pending.pid, pid)
            verify(dialog.contentItem.text.includes(name) && dialog.contentItem.text.includes(String(pid)))
            button("endButton").forceActiveFocus()
            keyClick(Qt.Key_Return)
            tryCompare(dialog, "visible", false)
            compare(sent, [[target.identity, name]])
            keyClick(Qt.Key_Return)
            compare(sent.length, 1)
        }

        function test_failureIsReported() {
            ask()
            const target = ProcessActions.pending
            ProcessActions.confirmEnd()
            compare(sent.length, 1)
            ProcessActions.outcome = Processes.outcome(target, "failed", false, "Cannot send TERM")
            verify(ProcessActions.result.failed)
            compare(detailLine("message"), ProcessActions.result.text)
            verify(detailLine("message").includes("Cannot send TERM"))
        }

        //? Each step replaces the one before, whatever is selected by then
        function test_outcomeOutlivesTheSelection() {
            ask()
            const target = ProcessActions.pending
            ProcessActions.confirmEnd()
            ProcessActions.outcome = Processes.outcome(target, "signal-sent", true, "TERM sent; waiting for exit")
            verify(detailLine("message").includes("waiting for exit"))
            ProcView.moveSelection("all", 1)
            verify(ProcessModel.selectedIdentity !== target.identity)
            verify(detailLine("message").includes("waiting for exit"))
            ProcessModel.selectedPid = 0
            tryCompare(ProcView, "selectedState", "none")
            ProcessActions.outcome = Processes.outcome(target, "exited", true, "Process exited")
            const details = findChild(layout, "processDetail")
            verify(details.visible, "the outcome shows without a selection")
            compare(detailLine("title"), "")
            compare(detailLine("message"), ProcessActions.result.text)
            verify(detailLine("message").includes(target.name) && detailLine("message").includes("Process exited"))
            verify(!findChild(layout, "endTask").visible)
            ProcessActions.outcome = {}
            tryCompare(details, "visible", false)
        }

        //? Widgets made before there were identities send the process id
        function test_selectByIdentityOrPid() {
            const pid = selectFirst()
            const identity = ProcessModel.selectedIdentity
            const table = findChild(layout, "processTable")
            for (const payload of [identity, pid]) {
                ProcessModel.selectedPid = 0
                table.dispatch("select", payload)
                compare(ProcessModel.selectedIdentity, identity)
            }
            ProcessModel.selectedPid = 0
            table.dispatch("select", identity + "0")
            compare(ProcessModel.selectedPid, 0, "another process with that id")
        }

        function test_reniceTheSelected() {
            selectFirst()
            const target = ProcView.selectedTarget()
            AppActions.dispatch("proc.renice", 5)
            compare(niced, [[ProcessModel.selectedIdentity, 5]])
            ProcessActions.outcome = Processes.outcome(target, "accepted", true, "Priority changed to 5")
            verify(!ProcessActions.result.failed)
            for (const value of [25, -21, 1.5, "5", undefined])
                AppActions.dispatch("proc.renice", value)
            compare(niced.length, 1)
            verify(ProcessActions.result.failed)
            verify(ProcessActions.result.text.includes(target.name))
            ProcessActions.outcome = Processes.outcome(target, "accepted", true, "Priority changed to 6")
            verify(!ProcessActions.result.failed, "the latest outcome counts")
        }

        function test_openQuestionOutlivesTheLayout() {
            const pid = ask()
            show(Fixture.node({ source: "CpuCard" }))
            compare(findChild(layout, "processTable"), null)
            verify(dialog.visible)
            compare(ProcessActions.pending.pid, pid)
            show(Fixture.node({ source: "ProcessList" }))
        }

        //? Key, shared state, selection and highlight in one go
        function test_keysDriveTheRealList() {
            for (const grouped of [false, true]) {
                AppActions.dispatch("proc.view", grouped ? "grouped" : "details")
                compare(ProcView.grouped, grouped)
                ProcessModel.selectedPid = 0
                const keys = findChild(layout, "keys")
                keys.forceActiveFocus()
                keyClick(Qt.Key_Down)
                const pid = ProcessModel.selectedPid
                verify(pid > 0)
                tryVerify(() => findChild(layout, "process-" + pid)?.selected === true)
                keyClick(Qt.Key_Slash)
                verify(findChild(findChild(layout, "processFilter"), "input").activeFocus)
                keyClick(Qt.Key_K)
                verify(!dialog.visible, "typed into the search")
                compare(ProcView.filter, "k")
                ProcView.filter = ""
                compare(findChild(findChild(layout, "processFilter"), "input").text, "")
            }
        }

        function test_searchWithoutMatch() {
            ProcView.filter = "no process is called this"
            const message = findChild(layout, "message")
            tryVerify(() => message.visible && message.text === "no matching processes")
            AppActions.dispatch("proc.view", "grouped")
            for (const category of [0, 1, 2])
                tryVerify(() => findChild(layout, "heading-" + category) !== null)
            verify(findChild(layout, "message").visible)
        }

        function test_collapsedSectionKeepsItsControls() {
            AppActions.dispatch("proc.view", "grouped")
            tryVerify(() => findChild(layout, "heading-1") !== null)
            const heading = findChild(layout, "heading-1")
            const filter = findChild(heading, "sectionFilter")
            ProcView.setSectionCollapsed(1, true)
            verify(heading.section.collapsed)
            compare(findChild(layout, "heading-1"), heading)
            compare(findChild(heading, "sectionFilter"), filter)
            ProcView.setSectionCollapsed(1, false)
        }

        function test_sortFromAPage() {
            AppActions.dispatch("proc.sort", "memory")
            AppActions.dispatch("proc.sort", "memory")
            compare(ProcView.sortKey, "memory")
            verify(ProcView.sortDescending, "a page does not turn the order around")
            ignoreWarning(/no such process column: nonsense/)
            AppActions.dispatch("proc.sort", "nonsense")
            compare(ProcView.sortKey, "memory")
        }

        function test_themesKeepTheProcessState() {
            const pid = selectFirst()
            ProcView.filter = String(pid)
            const table = findChild(layout, "processTable").item
            const details = findChild(layout, "processDetail").item
            for (const theme of ["classic", "graphite", "instrumental"]) {
                Settings.uiThemeId = theme
                compare(findChild(layout, "processTable").item, table)
                compare(findChild(layout, "processDetail").item, details)
                compare(ProcessModel.selectedPid, pid)
                compare(ProcView.filter, String(pid))
                compare(ProcView.sortKey, "pid")
            }
        }

        function test_pauseIsShown() {
            const pause = findChild(layout, "pause")
            click(pause)
            verify(Settings.pauseProcList)
            compare(pause.modelData.text, "Resume")
            verify(Resources.processSummary().endsWith("paused"))
            click(pause)
            verify(!Settings.pauseProcList)
        }
    }
}

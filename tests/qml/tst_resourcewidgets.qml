import QtQuick
import QtTest
import Vostop

//? The resource widgets on their own data, in every theme and scheme
TestCase {
    id: testCase
    name: "ResourceWidgets"
    width: 800
    height: 600
    visible: true
    when: windowShown

    readonly property var names: ["Button", "EmptyState", "Equalizer", "Frame", "Heading", "HistoryGraph", "InfoRow",
        "Legend", "MenuBar", "ProcessDetail", "SegmentMeter", "SpinBox", "StackedBar", "StatRows", "StatusBar", "TextField", "Toggle",
        "UsageBar", "ValueText"]
    readonly property var statRows: [
        { label: "Used", value: "21.4", unit: "GiB", fraction: 0.34 },
        { label: "Rate", value: "180", unit: "KiB/s", fraction: 0 },
        { label: "Load average", value: "1.24 0.96 0.81", unit: "" }]

    Component {
        id: hostComponent
        WidgetHost {}
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Unable to assign|[Bb]inding loop|Incorrect argument|activeFocusOnTab/)
    }

    function cleanup() {
        Settings.uiThemeId = "instrumental"
        Settings.uiColorScheme = "system"
    }

    function show(widget, modelData, width, height) {
        const host = createTemporaryObject(hostComponent, testCase, { widget: widget, modelData: modelData })
        verify(host.item, widget)
        host.width = width ?? host.implicitWidth
        host.height = Qt.binding(() => height ?? host.implicitHeight)
        return host
    }

    function forEachTheme(check) {
        for (const theme of ["classic", "graphite", "instrumental"]) {
            for (const scheme of ["light", "dark"]) {
                Settings.uiThemeId = theme
                Settings.uiColorScheme = scheme
                check(theme + " " + scheme)
            }
        }
    }

    //? Layouts and positioners place their items when the window polishes them
    function settle(context) {
        verify(waitForPolish(testCase.Window.window), context)
    }

    //? Visible texts stay inside the widget
    function checkTexts(item, area, context) {
        for (let i = 0; i < item.children.length; ++i) {
            const child = item.children[i]
            if (!child.visible)
                continue
            if (child.text !== undefined && child.elide !== undefined && child.text !== "") {
                const at = child.mapToItem(area, 0, 0)
                verify(at.x >= -0.5 && at.x + Math.min(child.width, child.contentWidth) <= area.width + 0.5, context + ": " + child.text)
            }
            checkTexts(child, area, context)
        }
    }

    //? The sample data of a widget is real enough to lay it out
    function test_widgetsFitInEveryTheme() {
        for (const name of names) {
            const sample = show(name, {}).item.previewData()
            const host = show(name, sample)
            const item = host.item
            forEachTheme(theme => {
                const context = name + " in " + theme
                settle(context)
                const natural = host.implicitWidth
                compare(host.item, item, context)
                verify(host.implicitWidth > 0 && host.implicitHeight > 0, context)
                for (const width of [natural, natural * 0.8, 600]) {
                    host.width = width
                    settle(context)
                    checkTexts(host, host, context + " at " + width)
                }
            })
        }
    }

    function test_previewsNeedNoVostop() {
        for (const name of names) {
            const item = show(name, {}).item
            const style = item.previewStyle()
            for (const token of Object.keys(style))
                verify(token in Theme.tokens, name + " uses the token " + token)
            item.style = style
            item.modelData = item.previewData()
        }
    }

    function test_digitsLineUp() {
        const host = show("StatRows", { rows: statRows, maxColumns: 1 }, 300)
        forEachTheme(theme => {
            const cells = [0, 1, 2].map(i => findChild(host, "row" + i))
            const ends = cells.map(cell => {
                const value = findChild(cell, "value")
                return value.x + value.width
            })
            const starts = cells.map(cell => findChild(cell, "unit").x)
            for (let i = 1; i < 3; ++i) {
                fuzzyCompare(ends[i], ends[0], 0.5, theme)
                fuzzyCompare(starts[i], starts[0], 0.5, theme)
                compare(findChild(cells[i], "label").x, findChild(cells[0], "label").x, theme)
            }
            verify(starts[0] >= ends[0], theme)
        })
    }

    function test_fontsStayTheSameSize() {
        const host = show("StatRows", { rows: statRows, maxColumns: 1 }, 1400)
        const size = findChild(host, "label").font.pixelSize
        compare(size, Theme.fontBody)
        host.width = 200
        compare(findChild(host, "label").font.pixelSize, size)
    }

    function test_statRowsFlowIntoColumns() {
        const rows = [0, 1, 2, 3, 4].map(i => ({ label: "Core " + i, value: "50", unit: "C" }))
        const host = show("StatRows", { rows: rows, maxColumns: 4 }, 780)
        compare(host.item.columns, 4)
        compare(host.item.lines, 2)
        const wide = host.implicitHeight
        host.width = host.item.cellWidth
        compare(host.item.columns, 1)
        verify(host.implicitHeight > wide)
        compare(host.item.columnsFor(1000, 100, 4, 2), 2)
    }

    function test_statRowsKeepTheirItems() {
        const host = show("StatRows", { rows: statRows, maxColumns: 1 }, 300)
        const cell = findChild(host, "row0")
        host.modelData = { rows: statRows.map(row => Object.assign({}, row, { value: "9" })), maxColumns: 1 }
        compare(findChild(host, "row0"), cell)
        compare(findChild(cell, "value").text, "9")
    }

    function test_statIndicators() {
        const item = show("StatRows", { rows: statRows, maxColumns: 1 }).item
        compare(item.indicatorWidth("none", statRows, 13), 0)
        compare(item.indicatorWidth("ring", [{ label: "a" }], 13), 0)
        compare(item.indicatorWidth("swatch", statRows, 13), 8)
        compare(item.indicatorWidth("bar", statRows, 13), 32)
        verify(item.indicatorWidth("ring", statRows, 13) > 8)
        verify(findChild(findChild(item, "row0"), "ring").visible)
        verify(!findChild(findChild(item, "row2"), "ring").visible)
    }

    //? The ring's column comes and goes with the theme and with the data
    function test_ringSurvivesLosingItsRoom() {
        const scaled = { rows: statRows, maxColumns: 1 }
        const plain = { rows: statRows.map(row => ({ label: row.label, value: row.value, unit: row.unit })), maxColumns: 1 }
        const host = show("StatRows", scaled, 300)
        compare([0, 1, 2, 12].map(size => host.item.ringRadius(size)), [0, 0, 0, 5])
        const ring = findChild(findChild(host, "row0"), "ring")
        settle("start")
        forEachTheme(theme => {
            settle(theme)
            host.modelData = plain
            settle(theme + " without a scale")
            compare(ring.width, 0, theme)
            host.modelData = scaled
            settle(theme + " with a scale")
            compare(ring.visible, Theme.tokens.statIndicator === "ring", theme)
            verify(!ring.visible || host.item.ringRadius(ring.width) > 0, theme)
        })
    }

    function test_infoRowShortensTheDetailFirst() {
        const data = { title: "wlan0", detail: "a rather long address", values: [{ label: "Down", text: "2.4 MiB/s" }] }
        const host = show("InfoRow", data)
        const title = findChild(host, "title")
        const value = findChild(host, "value0")
        const full = title.width
        host.width = host.implicitWidth - 60
        waitForRendering(host)
        tryVerify(() => findChild(host, "detail").width < findChild(host, "detail").implicitWidth)
        verify(value.width >= value.implicitWidth)
        verify(title.width > full * 0.5)
    }

    //? Even the title gives way before a value is cut off
    function test_infoRowKeepsItsValuesWhole() {
        const host = show("InfoRow", { title: "a network interface with a long name", detail: "192.168.1.42",
            values: [{ label: "Down", text: "2.4 MiB/s", swatch: "red" }, { label: "Up", text: "180 KiB/s", swatch: "blue" }] })
        compare(host.item.titleRoom(400, 100, 8), 120)
        compare(host.item.titleRoom(200, 170, 8), 14)
        compare(host.item.titleRoom(100, 170, 8), 0)
        compare(host.item.titleRoom(200, 170.3, 8), 13)
        compare(host.item.titleRoom(200.6, 170.3, 8), 13)
        const values = [0, 1].map(i => findChild(host, "value" + i))
        forEachTheme(theme => {
            host.width = 600
            settle(theme)
            const left = values[0].parent.mapToItem(host, 0, 0).x
            //? Room for the values, the two gaps and a little of the title
            const narrow = Math.ceil(600 - left) + 16 + 20
            for (const fraction of [0, 0.25, 0.5, 0.75]) {
                host.width = narrow + fraction
                const context = theme + " at " + host.width
                settle(context)
                checkTexts(host, host, context)
                for (const value of values) {
                    verify(value.width >= value.implicitWidth, context + ": " + value.text + " has its full width")
                    const end = value.mapToItem(host, value.width, 0).x
                    verify(end <= host.width + 0.01, context + ": " + value.text + " ends at " + end)
                }
                const title = findChild(host, "title")
                verify(title.width > 0 && title.width < title.implicitWidth, context)
            }
        })
    }

    //? The space a detail was stretched to is not part of the row's own size
    function test_infoRowForgetsALostDetail() {
        const values = [{ text: "last 30 seconds" }]
        const plain = show("InfoRow", { values: values })
        const host = show("InfoRow", { detail: "Total CPU", values: values }, 600)
        settle("with a detail")
        const detail = findChild(host, "detail")
        verify(detail.width > detail.implicitWidth, "the detail takes the spare space")
        host.modelData = { values: values }
        settle("without a detail")
        compare(host.implicitWidth, plain.implicitWidth)
    }

    function test_infoRowValuesShareAColumn() {
        const value = text => ({ values: [{ label: "R", text: text, sample: "99.9 MiB/s" }] })
        const first = show("InfoRow", value("1.0 MiB/s"), 300)
        const second = show("InfoRow", value("0 B/s"), 300)
        fuzzyCompare(findChild(first, "value0").width, findChild(second, "value0").width, 0.5)
    }

    function test_barsStayInside() {
        const usage = show("UsageBar", { fraction: 1.7, color: "red" }, 100)
        compare(usage.item.fraction, 1)
        compare(findChild(usage, "fill").width, 100)
        compare(usage.item.blocks(20), [0, 9, 18])
        compare(usage.item.blocks(0), [])
        const stacked = show("StackedBar", { segments: [{ fraction: 0.5, color: "red" }, { fraction: 0.8, color: "blue" }] }, 200)
        compare(stacked.item.spans.map(span => span.end), [0.5, 1])
        const second = findChild(stacked, "segment1")
        fuzzyCompare(second.x, 100, 0.5)
        fuzzyCompare(second.width, 100, 0.5)
        compare(stacked.item.spansOf([{ fraction: -1 }])[0].end, 0)
    }

    function test_equalizerBars() {
        const item = show("Equalizer", { values: [0, 50, 200] }).item
        const bars = item.bars([0, 50, 200], 90, 40)
        compare(bars.map(bar => bar.lit), [0, 20, 40])
        compare(bars[1].x + bars[1].width / 2, 45)
        compare(item.bars([], 90, 40), [])
        const many = item.bars(new Array(200).fill(5), 100, 40)
        verify(many.every(bar => bar.width >= 1))
    }

    function test_meterSegments() {
        const item = show("SegmentMeter", { bars: [{ fraction: 0.5 }], text: "50%" }).item
        compare(item.litSegments(0, 20), 0)
        compare(item.litSegments(0.001, 20), 1)
        compare(item.litSegments(0.5, 20), 10)
        compare(item.litSegments(2, 20), 20)
        const single = item.columns([{ fraction: 0.5 }], 100)
        compare(single.length, 2)
        compare(single[0].x, 100 - single[1].x - single[1].width)
        for (const width of [41, 65]) {
            const pair = item.columns([{ fraction: 0.5 }], width)
            verify(pair.every(column => Number.isInteger(column.x) && Number.isInteger(column.width)))
            compare(pair[1].x - pair[0].x - pair[0].width, 2)
            verify(Math.abs(pair[0].x - (width - pair[1].x - pair[1].width)) <= 1)
        }
        compare(item.columns([{ fraction: 0 }, { fraction: 1 }, { fraction: 1 }], 90).map(column => column.x), [0, 30, 60])
        const reading = findChild(item, "reading")
        verify(findChild(item, "meter").y + findChild(item, "meter").height <= reading.y)
    }

    function test_legendWraps() {
        const items = ["Used", "Cached", "Free"].map(label => ({ label: label, value: "21.4 GiB", color: "red" }))
        const host = show("Legend", { items: items })
        const single = host.implicitHeight
        host.width = host.implicitWidth / 2
        tryVerify(() => host.implicitHeight > single)
        compare(host.item.entryText({ label: "Used" }), "Used")
    }

    function test_statusBarFillsTheWidth() {
        const host = show("StatusBar", { cells: [{ text: "Processes: 412" }, { text: "CPU Usage: 21%" }] }, 600)
        forEachTheme(theme => {
            tryVerify(() => {
                const last = findChild(host, "cell1")
                return Math.abs(last.x + last.width - 600) < 1 && findChild(host, "cell0").width < last.width
            }, 5000, theme)
        })
    }

    function test_button() {
        const intents = []
        const host = show("Button", { text: "Graphs", checked: false })
        host.dispatch = intent => intents.push(intent)
        waitForRendering(host)
        mouseClick(host)
        compare(intents, ["press"])
        host.item.forceActiveFocus()
        verify(findChild(host, "focusFrame").visible)
        keyClick(Qt.Key_Space)
        keyClick(Qt.Key_Return)
        compare(intents.length, 3)
        host.modelData = { text: "Graphs", checked: true }
        verify(host.item.isChecked)
        verify(host.item.activeFocus, "new data keeps the focus")
        host.modelData = { text: "Graphs", enabled: false }
        mouseClick(host)
        host.item.press()
        compare(intents.length, 3)
        verify(host.item.activeFocus, "turning it off keeps the focus")
        const next = show("Button", { text: "Next" })
        next.item.forceActiveFocus()
        verify(!host.item.activeFocus)
        verify(!host.item.activeFocusOnTab, "off and left, it is no tab stop")
        host.modelData = { text: "Graphs" }
        verify(host.item.activeFocusOnTab)
    }

    function test_frameHeader() {
        const data = { title: "CPU", titled: true, iconSpace: 20, detail: "A processor with a very long name", value: "21%",
            rowY: 0, rowHeight: Theme.titleHeight, controlsSpace: 60 }
        const host = show("Frame", data, 260, 160)
        const detail = findChild(host, "detail")
        const value = findChild(host, "headerValue")
        verify(host.item.titled)
        const right = item => item.mapToItem(host, item.width, 0).x
        fuzzyCompare(right(value), 260 - Theme.pad - 60, 0.5)
        verify(right(detail) <= value.mapToItem(host, 0, 0).x)
        verify(detail.mapToItem(host, 0, 0).x >= right(findChild(host, "title")))
        host.width = 170
        verify(!detail.visible, "no room is left for it")
        compare(right(value), 170 - Theme.pad - 60)
    }
}

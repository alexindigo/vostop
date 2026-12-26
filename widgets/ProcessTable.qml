pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Templates as T

//? Processes in rows, flat or in sections with headings that stay in view.
//? Header and rows share one set of column widths. Spare width goes to the
//? columns with text; when there is too little, the table scrolls sideways.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  rows      list model with the roles isHeader, category, pid,
//?                        identity, name, cpuPct, memBytes, readRate, writeRate, user,
//?                        threads, processState, ppid, gpuPct
//?              columns   [{id, role, label, sample, numeric?, grow?, strong?, heat?}]
//?              cellText  (column id, value) => string
//?              sortKey, sortDescending  the marked column, "" for none
//?              selectedPid
//?              rowOf     (pid) => row, -1 when it is not listed
//?              sections  [{category, title, row, collapsed}], row is that of
//?                        the heading; empty for a flat list
//?              sectionControls  Component for the end of a heading, may be
//?                        null; its property `category` is set
//?              message   shown while there is no process
//?   dispatch   (intent, payload) => void
//?              "sort", column id      "select", identity
//?              "move", rows           "section.toggle", category
//?              "search"               "endTask"
FocusScope {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property bool classic: root.style.bevel === "classic"
    readonly property var columns: root.modelData.columns ?? []
    readonly property var sections: root.modelData.sections ?? []
    readonly property var emptyColumn: ({ id: "", role: "name", label: "", sample: "" })
    readonly property int cellPadding: root.classic ? 6 : 8
    readonly property int glyphSize: 8
    readonly property int barSize: 10
    readonly property int edge: root.classic ? 2 : 1
    readonly property real rowHeight: root.style.rowHeight
    readonly property real sectionHeight: root.style.controlHeight + 6

    readonly property var naturalWidths: root.measure(root.columns, metrics.font, root.cellPadding)
    readonly property var widths: root.fitWidths(root.naturalWidths, root.columns, sideways.width)
    readonly property real tableWidth: root.total(root.widths)
    readonly property bool overflows: root.tableWidth > sideways.width
    readonly property var labelWidths: root.measureLabels(root.columns, metrics.font)
    readonly property var wholeArea: ({ left: root.cellPadding, right: root.cellPadding, shown: true })
    //? Where the text of each column goes, for its title and its cells alike
    readonly property var textAreas: root.overflows
        ? root.areasInView(root.widths, root.labelWidths, root.columns, sideways.contentX, sideways.width) : []

    //? category -> the row that keeps the place of a heading, while it exists
    property var places: ({})
    readonly property int topRow: root.rowAt(list.contentY, list.count, list.contentHeight)
    property int keptRow: 0
    property bool restoring: false
    property bool attached: false

    implicitWidth: 320
    implicitHeight: root.style.headerHeight + root.edge * 2 + root.rowHeight * 4

    onRowHeightChanged: root.keepPlace()
    onSectionHeightChanged: root.keepPlace()

    function previewStyle() {
        return {
            bevel: "none", hover: true, fontFamily: "Noto Sans", fontBody: 13, rowHeight: 24, headerHeight: 24, controlHeight: 28,
            borderWidth: 1, focusWidth: 2, focus: "#3daee9", text: "#fcfcfc", text2: "#bdc3c7", textDisabled: "#6d757c",
            surface: "#292c30", stroke: "#3b3f44", fieldBg: "#1b1e20", rowAlt: "#2d3135", headerBg: "#31363b", hoverBg: "#1a3daee9",
            sel: "#4d3daee9", selText: "#fcfcfc", controlBorderStrong: "#7f8c8d",
            heat1: "#1a4fc3f7", heat2: "#2e4fc3f7", heat3: "#474fc3f7",
            bevelHighlight: "#4d5157", bevelLight: "#3b3f44", bevelShadow: "#1b1e20", bevelDark: "#16191b"
        }
    }

    function previewData() {
        return {
            rows: previewRows.createObject(root),
            columns: [
                { id: "name", role: "name", label: "Name", sample: "a-process-name-16", grow: 3, strong: true },
                { id: "pid", role: "pid", label: "PID", sample: "4194304", numeric: true },
                { id: "cpu", role: "cpuPct", label: "CPU %", sample: "100.0", numeric: true, strong: true, heat: true },
                { id: "user", role: "user", label: "User", sample: "username", grow: 1 }],
            cellText: (id, value) => id === "cpu" ? Number(value).toFixed(1) : String(value),
            sortKey: "cpu", sortDescending: true, selectedPid: 4182, rowOf: pid => -1,
            sections: [
                { category: 0, title: "Apps (2)", row: 0, collapsed: false },
                { category: 1, title: "Background (1)", row: 3, collapsed: false }],
            sectionControls: null, message: ""
        }
    }

    function send(intent, payload) {
        if (root.dispatch)
            root.dispatch(intent, payload)
    }

    //? -- Columns ----------------------------------------------------------

    function total(widths) {
        return widths.reduce((sum, width) => sum + width, 0)
    }

    //? `font` is an input, so the widths follow the theme's font. A label
    //? always has room for the sort mark
    function measure(columns, font, padding) {
        return columns.map(column => padding * 2 + Math.ceil(Math.max(metrics.advanceWidth(column.sample),
            metrics.advanceWidth(column.label) + root.glyphSize + 4)))
    }

    //? Room for each label with the sort mark
    function measureLabels(columns, font) {
        return columns.map(column => Math.ceil(metrics.advanceWidth(column.label) + root.glyphSize + 4))
    }

    //? Spare width by share; what rounding leaves goes to the first column
    //? that grows
    function fitWidths(natural, columns, available) {
        const spare = Math.floor(available) - root.total(natural)
        const shares = columns.map(column => column.grow ?? 0)
        const allShares = root.total(shares)
        if (spare <= 0 || allShares <= 0)
            return natural
        const fitted = natural.map((width, i) => width + Math.floor(spare * shares[i] / allShares))
        const first = shares.findIndex(share => share > 0)
        fitted[first] += Math.floor(available) - root.total(fitted)
        return fitted
    }

    //? A viewport cutting a number in two can turn a PID into another PID.
    //? Title and numbers keep to the visible part of their column together. One
    //? too narrow for its title shows neither, as a number alone says nothing
    function areasInView(widths, labelWidths, columns, viewX, viewWidth) {
        let x = 0
        return columns.map((column, i) => {
            const start = x
            x += widths[i]
            if (!column.numeric)
                return root.wholeArea
            const left = root.visibleInset(viewX - start)
            const right = root.visibleInset(x - viewX - viewWidth)
            return widths[i] - left - right >= labelWidths[i] ? { left: left, right: right, shown: true }
                : Object.assign({}, root.wholeArea, { shown: false })
        })
    }

    function visibleInset(hidden) {
        return Math.max(root.cellPadding, Math.ceil(hidden))
    }

    function heatColor(percent) {
        return percent >= 10 ? root.style.heat3 : percent >= 5 ? root.style.heat2 : percent >= 1 ? root.style.heat1 : "transparent"
    }

    //? -- Place in the list -----------------------------------------------

    //? Until the view can lay out a row, ListView can take an insertion
    //? anywhere in the model as its first visible item. Attach once, with
    //? a viewport and outside the panel's incubation. Later resizes and
    //? temporary zero sizes keep the model and the user's place.
    function attachRows() {
        if (list.hasViewport)
            root.attached = true
    }

    //? The arguments are what the answer depends on
    function rowAt(contentY, count, contentHeight) {
        return list.indexAt(1, contentY + 1)
    }

    function setPlace(category, item) {
        root.places = Object.assign({}, root.places, { [category]: item })
    }

    function dropPlace(category, item) {
        if (root.places[category] === item)
            root.setPlace(category, undefined)
    }

    //? Where the list has a heading, relative to the top of the view. One that
    //? the list does not hold right now is far above or below
    function headingTop(section, contentY, topRow) {
        if (section === undefined)
            return Number.MAX_VALUE
        const place = root.places[section.category]
        if (place)
            return place.y - contentY
        return section.row <= topRow ? -Number.MAX_VALUE : Number.MAX_VALUE
    }

    //? Stays at the top until the next heading pushes it out. Out of view it
    //? is just outside, so what is being typed there keeps the focus
    function stickyY(top, nextTop, height, viewHeight) {
        return Math.min(Math.max(Math.min(Math.max(top, 0), nextTop - height), -height), viewHeight)
    }

    function isHeading(row) {
        return root.sections.some(section => section.row === row)
    }

    //? Scrolls as little as needed, and not below the heading at the top
    function reveal(row) {
        if (row < 0)
            return
        list.positionViewAtIndex(row, ListView.Contain)
        const item = list.itemAtIndex(row)
        const covered = item && root.sections.length > 0 && !root.isHeading(row)
            ? list.contentY + root.sectionHeight - item.y : 0
        if (covered > 0)
            list.contentY = Math.max(list.originY, list.contentY - covered)
    }

    //? Other heights keep the same rows in view
    function keepPlace() {
        if (root.restoring)
            return
        root.restoring = true
        Qt.callLater(root.restorePlace)
    }

    function restorePlace() {
        list.forceLayout()
        if (root.keptRow > 0)
            list.positionViewAtIndex(root.keptRow, ListView.Beginning)
        root.restoring = false
    }

    function revealColumn(cell) {
        if (cell.x < sideways.contentX)
            sideways.contentX = cell.x
        else if (cell.x + cell.width > sideways.contentX + sideways.width)
            sideways.contentX = cell.x + cell.width - sideways.width
    }

    //? -- Keys --------------------------------------------------------------

    function move(steps) {
        root.send("move", steps)
        root.reveal(root.modelData.rowOf(root.modelData.selectedPid))
    }

    //? Only for the list itself: keys that a heading's text field or button
    //? leaves over arrive here as well
    function handleKey(event) {
        if (!keys.activeFocus || (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
            return
        switch (event.key) {
        case Qt.Key_Up:
            root.move(-1)
            break
        case Qt.Key_Down:
            root.move(1)
            break
        case Qt.Key_Slash:
            root.send("search", undefined)
            break
        case Qt.Key_K:
            if (!event.isAutoRepeat)
                root.send("endTask", undefined)
            break
        default:
            return
        }
        event.accepted = true
    }

    function isPress(event) {
        return !event.isAutoRepeat && (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
    }

    Component {
        id: previewRows
        ListModel {
            ListElement { isHeader: true; category: 0; pid: 0; identity: ""; name: ""; cpuPct: 0; memBytes: 0; readRate: -1; writeRate: -1; user: ""; threads: 0; processState: ""; ppid: 0; gpuPct: -1 }
            ListElement { isHeader: false; category: 0; pid: 4182; identity: "4182:100"; name: "firefox"; cpuPct: 6.4; memBytes: 2040109465; readRate: 1258291; writeRate: 348160; user: "user"; threads: 142; processState: "S"; ppid: 1; gpuPct: -1 }
            ListElement { isHeader: false; category: 0; pid: 6301; identity: "6301:100"; name: "vostop"; cpuPct: 2.7; memBytes: 147849216; readRate: 0; writeRate: 0; user: "user"; threads: 12; processState: "S"; ppid: 1880; gpuPct: -1 }
            ListElement { isHeader: true; category: 1; pid: 0; identity: ""; name: ""; cpuPct: 0; memBytes: 0; readRate: -1; writeRate: -1; user: ""; threads: 0; processState: ""; ppid: 0; gpuPct: -1 }
            ListElement { isHeader: false; category: 1; pid: 7802; identity: "7802:100"; name: "cc1plus"; cpuPct: 12.8; memBytes: 671088640; readRate: 8808038; writeRate: 2202009; user: "user"; threads: 1; processState: "R"; ppid: 7740; gpuPct: -1 }
        }
    }

    FontMetrics {
        id: metrics
        font.family: root.style.fontFamily
        font.pixelSize: root.style.fontBody
    }

    component Triangle: Canvas {
        id: triangle
        //? "up", "down" or "right"
        required property string pointing
        required property color ink
        width: 8
        height: 8
        onPointingChanged: triangle.requestPaint()
        onInkChanged: triangle.requestPaint()
        onPaint: {
            const corners = {
                up: [[0, 6], [4, 2], [8, 6]], down: [[0, 2], [4, 6], [8, 2]], right: [[2, 0], [6, 4], [2, 8]]
            }[triangle.pointing]
            const ctx = triangle.getContext("2d")
            ctx.reset()
            ctx.fillStyle = triangle.ink
            ctx.beginPath()
            ctx.moveTo(corners[0][0], corners[0][1])
            ctx.lineTo(corners[1][0], corners[1][1])
            ctx.lineTo(corners[2][0], corners[2][1])
            ctx.fill()
        }
    }

    component Label: Text {
        id: line
        required property var tokens
        textFormat: Text.PlainText
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        font.family: line.tokens.fontFamily
        font.pixelSize: line.tokens.fontBody
    }

    component FocusFrame: Rectangle {
        id: focusFrame
        required property var tokens
        anchors.fill: parent
        color: "transparent"
        border.color: focusFrame.tokens.focus
        border.width: focusFrame.tokens.focusWidth
    }

    component Bar: T.ScrollBar {
        id: bar
        required property var tokens
        visible: bar.size < 1
        minimumSize: 0.05
        padding: 2
        contentItem: Rectangle {
            radius: bar.tokens.bevel === "classic" ? 0 : 3
            color: bar.tokens.bevel === "classic" ? bar.tokens.text2 : bar.tokens.controlBorderStrong
            opacity: bar.pressed || bar.hovered ? 1 : 0.7
        }
    }

    //? Sunken edge or a thin line
    Rectangle {
        anchors.fill: parent
        color: root.classic ? root.style.fieldBg : root.style.surface
        border.color: root.classic ? root.style.bevelShadow : root.style.stroke
        border.width: root.style.borderWidth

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

    Item {
        id: keys
        objectName: "keys"
        anchors.fill: parent
        anchors.margins: root.edge
        focus: true
        activeFocusOnTab: true

        Accessible.role: Accessible.Table
        Accessible.name: qsTr("Processes")
        Accessible.focusable: true

        Keys.onPressed: event => root.handleKey(event)

        Rectangle {
            width: parent.width
            height: root.style.headerHeight
            color: root.style.headerBg
        }

        Flickable {
            id: sideways
            objectName: "sideways"
            anchors.fill: parent
            anchors.rightMargin: root.barSize
            anchors.bottomMargin: root.overflows ? root.barSize : 0
            contentWidth: root.tableWidth
            contentHeight: sideways.height
            flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
            interactive: root.overflows
            clip: true

            T.ScrollBar.horizontal: Bar {
                tokens: root.style
                parent: keys
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.rightMargin: root.barSize
                anchors.bottom: parent.bottom
                height: root.barSize
            }

            Row {
                id: header
                objectName: "tableHeader"
                height: root.style.headerHeight

                Repeater {
                    //? A count, so new data or colors keep the cells
                    model: root.columns.length

                    delegate: Item {
                        id: title

                        required property int index
                        readonly property var column: root.columns[title.index] ?? root.emptyColumn
                        readonly property bool isSorted: root.modelData.sortKey === title.column.id
                        readonly property var area: root.textAreas[title.index] ?? root.wholeArea

                        objectName: "title-" + title.column.id
                        width: root.widths[title.index] ?? 0
                        height: root.style.headerHeight
                        activeFocusOnTab: true

                        Accessible.role: Accessible.ColumnHeader
                        Accessible.name: title.column.label
                        Accessible.description: !title.isSorted ? ""
                            : root.modelData.sortDescending ? qsTr("sorted, descending") : qsTr("sorted, ascending")
                        Accessible.onPressAction: root.send("sort", title.column.id)

                        onActiveFocusChanged: {
                            if (title.activeFocus)
                                root.revealColumn(title)
                        }
                        Keys.onPressed: event => {
                            if (root.isPress(event)) {
                                root.send("sort", title.column.id)
                                event.accepted = true
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: titleHover.hovered && root.style.hover ? root.style.hoverBg : "transparent"
                        }

                        //? Label and mark sit at the same end as the numbers
                        Label {
                            tokens: root.style
                            objectName: "text"
                            anchors.fill: parent
                            anchors.leftMargin: title.area.left
                            anchors.rightMargin: title.area.right + (title.isSorted && title.column.numeric ? root.glyphSize + 4 : 0)
                            horizontalAlignment: title.column.numeric ? Text.AlignRight : Text.AlignLeft
                            visible: title.area.shown
                            text: title.column.label
                            color: title.isSorted ? root.style.text : root.style.text2
                        }
                        Triangle {
                            objectName: "sortMark"
                            anchors.right: parent.right
                            anchors.rightMargin: title.area.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: title.isSorted && title.area.shown
                            pointing: root.modelData.sortDescending ? "down" : "up"
                            ink: root.style.text
                        }
                        Rectangle {
                            anchors.right: parent.right
                            width: 1
                            height: parent.height
                            color: root.classic ? root.style.bevelShadow : root.style.stroke
                        }
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: 1
                            color: root.classic ? root.style.bevelDark : root.style.stroke
                        }
                        FocusFrame { tokens: root.style; visible: title.activeFocus }

                        HoverHandler { id: titleHover }
                        TapHandler { onTapped: root.send("sort", title.column.id) }
                    }
                }
            }

            ListView {
                id: list
                objectName: "rows"
                y: root.style.headerHeight
                width: root.tableWidth
                height: Math.max(0, sideways.height - root.style.headerHeight)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: false
                currentIndex: -1
                model: root.attached ? root.modelData.rows : null
                readonly property bool hasViewport: width > 0 && height > 0
                onHasViewportChanged: if (hasViewport && !root.attached) Qt.callLater(root.attachRows)

                onContentYChanged: {
                    if (!root.restoring)
                        root.keptRow = list.contentY > list.originY
                            ? Math.max(0, root.rowAt(list.contentY, list.count, list.contentHeight)) : 0
                }

                T.ScrollBar.vertical: Bar {
                    tokens: root.style
                    objectName: "rowsBar"
                    parent: keys
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.topMargin: root.style.headerHeight
                    anchors.bottom: parent.bottom
                    width: root.barSize
                }

                delegate: Item {
                    id: row

                    required property int index
                    required property bool isHeader
                    required property int category
                    required property real pid
                    required property string identity
                    required property string name
                    required property real cpuPct
                    required property real memBytes
                    required property real readRate
                    required property real writeRate
                    required property string user
                    required property real threads
                    required property string processState
                    required property real ppid
                    required property real gpuPct

                    readonly property bool selected: !row.isHeader && row.pid === root.modelData.selectedPid
                    //? Exited, but kept while the list is paused
                    readonly property bool exited: row.processState === "X"

                    objectName: row.isHeader ? "place-" + row.category : "process-" + row.pid
                    width: list.width
                    height: row.isHeader ? root.sectionHeight : root.rowHeight

                    Accessible.role: Accessible.Row
                    Accessible.ignored: row.isHeader
                    Accessible.name: qsTr("%2, PID %1").arg(row.pid).arg(row.name)
                    Accessible.selectable: true
                    Accessible.selected: row.selected
                    Accessible.onPressAction: root.send("select", row.identity)

                    Component.onCompleted: {
                        if (row.isHeader)
                            root.setPlace(row.category, row)
                    }
                    Component.onDestruction: {
                        if (row.isHeader)
                            root.dropPlace(row.category, row)
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: row.index % 2 === 1 ? root.style.rowAlt : root.classic ? root.style.fieldBg : root.style.surface
                    }
                    Rectangle {
                        objectName: "highlight"
                        anchors.fill: parent
                        color: row.selected ? root.style.sel
                            : rowHover.hovered && root.style.hover && !row.isHeader ? root.style.hoverBg : "transparent"
                    }

                    Row {
                        Repeater {
                            model: row.isHeader ? 0 : root.columns.length

                            delegate: Item {
                                id: cell

                                required property int index
                                readonly property var column: root.columns[cell.index] ?? root.emptyColumn
                                readonly property var area: root.textAreas[cell.index] ?? root.wholeArea

                                objectName: "cell-" + cell.column.id
                                width: root.widths[cell.index] ?? 0
                                height: row.height

                                Rectangle {
                                    anchors.fill: parent
                                    visible: cell.column.heat === true && !row.selected
                                    color: root.heatColor(row.cpuPct)
                                }
                                Label {
                                    tokens: root.style
                                    objectName: "text"
                                    anchors.fill: parent
                                    anchors.leftMargin: cell.area.left
                                    anchors.rightMargin: cell.area.right
                                    visible: cell.area.shown
                                    elide: cell.area.left > root.cellPadding ? Text.ElideLeft : Text.ElideRight
                                    horizontalAlignment: cell.column.numeric ? Text.AlignRight : Text.AlignLeft
                                    text: root.modelData.cellText(cell.column.id, row[cell.column.role])
                                    color: row.selected ? root.style.selText : row.exited ? root.style.textDisabled
                                        : cell.column.strong ? root.style.text : root.style.text2
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }
                    }

                    HoverHandler {
                        id: rowHover
                        enabled: !row.isHeader
                    }
                    //? A sort can put another process here before the release,
                    //? and a new process can get the same id
                    TapHandler {
                        id: rowTap
                        property string pressedIdentity: ""
                        enabled: !row.isHeader
                        onPressedChanged: {
                            if (rowTap.pressed)
                                rowTap.pressedIdentity = row.identity
                        }
                        onTapped: {
                            keys.forceActiveFocus(Qt.MouseFocusReason)
                            root.send("select", rowTap.pressedIdentity)
                        }
                    }
                }
            }
        }

        FocusFrame {
            tokens: root.style
            objectName: "focusFrame"
            visible: keys.activeFocus
        }
    }

    //? Headings live here and not in the list, so its changes and scrolling
    //? never touch what is typed in them. They stay put sideways
    Item {
        id: headings
        x: root.edge + root.style.focusWidth
        y: root.edge + root.style.headerHeight
        width: Math.max(0, sideways.width - root.style.focusWidth * 2)
        height: list.height
        clip: true

        Repeater {
            model: root.sections.length

            delegate: Item {
                id: heading

                required property int index
                readonly property var section: root.sections[heading.index]
                    ?? ({ category: -1, title: "", row: 0, collapsed: false })
                //? The last real one: a heading outlives its section for a moment
                property int controlsCategory: -1

                onSectionChanged: {
                    if (heading.section.category >= 0)
                        heading.controlsCategory = heading.section.category
                }

                objectName: "heading-" + heading.section.category
                width: headings.width
                height: root.sectionHeight
                y: root.stickyY(root.headingTop(heading.section, list.contentY, root.topRow),
                    root.headingTop(root.sections[heading.index + 1], list.contentY, root.topRow), heading.height, headings.height)

                function toggle() {
                    root.send("section.toggle", heading.section.category)
                }

                Rectangle {
                    anchors.fill: parent
                    color: root.style.headerBg

                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 1
                        color: root.classic ? root.style.bevelShadow : root.style.stroke
                    }
                }

                //? Also keeps clicks from the rows behind
                MouseArea {
                    anchors.fill: parent
                    onClicked: heading.toggle()
                }

                Item {
                    id: toggleArea
                    objectName: "toggle"
                    anchors.left: parent.left
                    anchors.right: controls.left
                    anchors.rightMargin: 6
                    height: parent.height
                    activeFocusOnTab: true

                    Accessible.role: Accessible.Button
                    Accessible.name: heading.section.title
                    Accessible.description: heading.section.collapsed ? qsTr("collapsed") : qsTr("expanded")
                    Accessible.onPressAction: heading.toggle()

                    onActiveFocusChanged: {
                        const hidden = heading.y < 0 || heading.y + heading.height > headings.height
                        if (toggleArea.activeFocus && hidden)
                            list.positionViewAtIndex(heading.section.row, ListView.Contain)
                    }
                    Keys.onPressed: event => {
                        if (root.isPress(event)) {
                            heading.toggle()
                            event.accepted = true
                        }
                    }

                    Triangle {
                        id: toggleGlyph
                        x: root.cellPadding
                        anchors.verticalCenter: parent.verticalCenter
                        pointing: heading.section.collapsed ? "right" : "down"
                        ink: root.style.text2
                    }
                    Label {
                        tokens: root.style
                        objectName: "text"
                        anchors.left: toggleGlyph.right
                        anchors.leftMargin: 6
                        anchors.right: parent.right
                        height: parent.height
                        text: heading.section.title
                        color: root.style.text
                        font.weight: Font.DemiBold
                    }
                    FocusFrame { tokens: root.style; visible: toggleArea.activeFocus }
                }

                Loader {
                    id: controls
                    objectName: "sectionControls"
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(controls.implicitWidth, heading.width * 0.7)
                    sourceComponent: root.modelData.sectionControls ?? null
                }
                Binding {
                    target: controls.item
                    property: "category"
                    value: heading.controlsCategory
                    when: controls.item !== null && heading.controlsCategory >= 0
                    restoreMode: Binding.RestoreNone
                }
            }
        }
    }

    Label {
        tokens: root.style
        objectName: "message"
        x: root.cellPadding
        y: headings.y + Math.max(root.sections.length * root.sectionHeight + 8, (headings.height - height) / 2)
        width: Math.max(0, root.width - root.cellPadding * 2)
        visible: text !== ""
        horizontalAlignment: Text.AlignHCenter
        text: root.modelData.message ?? ""
        color: root.style.text2
        wrapMode: Text.Wrap
    }
}

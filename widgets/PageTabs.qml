pragma ComponentBehavior: Bound

import QtQuick

//? Tabs that choose one page, as raised tabs or as a segmented control. With
//? `framed` the raised form also draws the page area below the tabs. Tabs
//? share a narrow width and shorten their titles.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  pages    [{title, icon}], only the title is drawn
//?              current  index of the page being shown
//?              framed   whether the page area is below the tabs
//?   dispatch   (intent, payload) => void
//?              "page.select", index
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property var pages: root.modelData.pages ?? []
    readonly property int current: root.modelData.current ?? 0
    readonly property bool raised: root.style.tabs === "raised"
    readonly property bool bevelled: root.style.bevel === "classic"
    readonly property color lightEdge: root.bevelled ? root.style.bevelHighlight : root.style.stroke
    readonly property color darkEdge: root.bevelled ? root.style.bevelDark : root.style.stroke
    readonly property int segmentInset: root.raised ? 0 : 2

    readonly property var naturalWidths: root.titleWidths(root.pages, metrics.font, root.style.controlPadding)
    readonly property var tabWidths: root.fitWidths(root.naturalWidths, root.width - root.segmentInset * 2)

    implicitWidth: root.total(root.naturalWidths) + root.segmentInset * 2
    implicitHeight: root.style.controlHeight
    activeFocusOnTab: true

    Accessible.role: Accessible.PageTabList

    function previewStyle() {
        return {
            tabs: "segmented", bevel: "none", hover: true, controlHeight: 28, controlPadding: 10,
            fontFamily: "Noto Sans", fontBody: 13, text: "#fcfcfc", text2: "#bdc3c7",
            surface: "#292c30", stroke: "#3b3f44", controlBorder: "#4d5157", controlHover: "#3a4148",
            segmentBg: "#1b1e20", segmentOn: "#3e444a", radiusControl: 4, borderWidth: 1,
            focus: "#3daee9", focusWidth: 2,
            bevelHighlight: "#4d5157", bevelShadow: "#1b1e20", bevelDark: "#16191b"
        }
    }

    function previewData() {
        return { pages: [{ title: "CPU" }, { title: "Memory" }, { title: "Network" }], current: 0, framed: false }
    }

    function total(widths) {
        return widths.reduce((sum, width) => sum + width, 0)
    }

    //? `font` is an input, so the widths follow the theme's font
    function titleWidths(pages, font, padding) {
        return pages.map(page => Math.ceil(metrics.advanceWidth(page.title)) + padding * 2)
    }

    //? Natural widths while they fit, else all shortened in proportion
    function fitWidths(natural, available) {
        const needed = root.total(natural)
        if (needed <= available || needed <= 0)
            return natural
        return natural.map(width => Math.max(0, Math.floor(width * available / needed)))
    }

    function choose(index) {
        if (index >= 0 && index < root.pages.length && index !== root.current && root.dispatch)
            root.dispatch("page.select", index)
    }

    Keys.onLeftPressed: root.choose(root.current - 1)
    Keys.onRightPressed: root.choose(root.current + 1)

    //? Measured in the widest weight, so selecting a tab moves nothing
    FontMetrics {
        id: metrics
        font.family: root.style.fontFamily
        font.pixelSize: root.style.fontBody
        font.weight: root.raised ? Font.Normal : Font.DemiBold
    }

    component Edge: Rectangle {
        color: "transparent"
    }

    //? Page area of the raised form
    Item {
        anchors.top: strip.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        visible: root.raised && root.modelData.framed === true

        Rectangle {
            anchors.fill: parent
            color: root.style.surface
        }
        Edge { width: parent.width; height: 1; color: root.lightEdge }
        Edge { width: 1; height: parent.height; color: root.lightEdge }
        Edge { anchors.right: parent.right; width: 1; height: parent.height; color: root.darkEdge }
        Edge { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.darkEdge }
    }

    Item {
        id: strip
        width: parent.width
        height: root.style.controlHeight

        Rectangle {
            width: root.total(root.tabWidths) + root.segmentInset * 2
            height: parent.height
            visible: !root.raised && root.pages.length > 0
            color: root.style.segmentBg
            border.color: root.style.controlBorder
            border.width: root.style.borderWidth
            radius: root.style.radiusControl
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: root.segmentInset
            anchors.topMargin: root.segmentInset
            anchors.bottomMargin: root.segmentInset

            Repeater {
                //? A count, so new data or colors keep the tabs
                model: root.pages.length

                delegate: Item {
                    id: tab

                    required property int index
                    readonly property string title: root.pages[tab.index]?.title ?? ""
                    readonly property bool isCurrent: tab.index === root.current

                    objectName: "tab" + tab.index
                    width: root.tabWidths[tab.index] ?? 0
                    height: parent ? parent.height : 0

                    Accessible.role: Accessible.PageTab
                    Accessible.name: tab.title
                    Accessible.selectable: true
                    Accessible.selected: tab.isCurrent
                    Accessible.onPressAction: root.choose(tab.index)

                    Rectangle {
                        anchors.fill: parent
                        visible: !root.raised && (tab.isCurrent || (hover.hovered && root.style.hover))
                        color: tab.isCurrent ? root.style.segmentOn : root.style.controlHover
                        radius: Math.max(0, root.style.radiusControl - root.segmentInset)
                    }

                    //? The current tab reaches over the edge of the page area
                    Item {
                        anchors.fill: parent
                        anchors.topMargin: tab.isCurrent ? 0 : 2
                        anchors.bottomMargin: tab.isCurrent ? -1 : 0
                        visible: root.raised

                        Rectangle {
                            anchors.fill: parent
                            color: root.style.surface
                        }
                        Edge { width: parent.width; height: 1; color: root.lightEdge }
                        Edge { width: 1; height: parent.height; color: root.lightEdge }
                        Edge { anchors.right: parent.right; width: 1; height: parent.height; color: root.darkEdge }
                    }

                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 4
                        anchors.rightMargin: 4
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: tab.title
                        textFormat: Text.PlainText
                        color: tab.isCurrent || root.raised ? root.style.text : root.style.text2
                        font.family: root.style.fontFamily
                        font.pixelSize: root.style.fontBody
                        font.weight: tab.isCurrent && !root.raised ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        objectName: "focusFrame"
                        anchors.fill: parent
                        anchors.margins: root.raised ? 3 : 0
                        visible: root.activeFocus && tab.isCurrent
                        color: "transparent"
                        border.color: root.style.focus
                        border.width: root.style.focusWidth
                        radius: root.style.radiusControl
                    }

                    HoverHandler { id: hover }
                    TapHandler { onTapped: root.choose(tab.index) }
                }
            }
        }
    }
}

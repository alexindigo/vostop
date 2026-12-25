pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Templates as T

//? One of several options, all in view or in a menu. In view they are radio
//? buttons or a segmented control, as the theme says.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  options       [{id, label}]
//?              current       id of the chosen option
//?              presentation  "inline" or "menu"
//?              description   name for screen readers
//?   dispatch   (intent, payload) => void
//?              "choose", id; a menu also reports the current option again
FocusScope {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property var options: root.modelData.options ?? []
    readonly property int current: root.indexIn(root.options)
    readonly property bool classic: root.style.bevel === "classic"
    readonly property bool radio: root.style.choiceInline === "radio"
    readonly property real popupLimit: root.menuLimit(Window.height)

    implicitWidth: content.implicitWidth
    implicitHeight: root.style.controlHeight

    function previewStyle() {
        return {
            choiceInline: "segmented", bevel: "none", hover: true, controlHeight: 28, controlPadding: 10, rowHeight: 24,
            radiusControl: 4, borderWidth: 1, controlBg: "#31363b", controlBorder: "#4d5157", controlHover: "#3a4148",
            segmentBg: "#1b1e20", segmentOn: "#3e444a", fieldBg: "#1b1e20", surface: "#292c30", strokeStrong: "#4d5157",
            text: "#fcfcfc", text2: "#bdc3c7", sel: "#4d3daee9", selText: "#fcfcfc", focus: "#3daee9", focusWidth: 2,
            fontFamily: "Noto Sans", fontBody: 13, bevelHighlight: "#4d5157", bevelShadow: "#1b1e20", bevelDark: "#16191b"
        }
    }

    function previewData() {
        return {
            options: [{ id: "grouped", label: "Grouped" }, { id: "details", label: "Details" }],
            current: "grouped", presentation: "inline", description: "View"
        }
    }

    function indexIn(options) {
        return options.findIndex(option => option.id === root.modelData.current)
    }

    function choose(index) {
        if (index >= 0 && index < root.options.length && root.dispatch)
            root.dispatch("choose", root.options[index].id)
    }

    function chooseOther(index) {
        if (index !== root.current)
            root.choose(index)
    }

    //? Room for the menu, also while there is no window yet
    function menuLimit(windowHeight) {
        return (windowHeight > 0 ? windowHeight : 480) - 16
    }

    component Label: Text {
        id: line
        required property var tokens
        textFormat: Text.PlainText
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        color: line.tokens.text
        font.family: line.tokens.fontFamily
        font.pixelSize: line.tokens.fontBody
    }

    component FocusFrame: Rectangle {
        id: focusFrame
        required property var tokens
        objectName: "focusFrame"
        anchors.fill: parent
        color: "transparent"
        border.color: focusFrame.tokens.focus
        border.width: focusFrame.tokens.focusWidth
        radius: focusFrame.tokens.radiusControl
    }

    Loader {
        id: content
        anchors.fill: parent
        focus: true
        sourceComponent: root.modelData.presentation === "menu" ? menuPart : inlinePart
    }

    Component {
        id: inlinePart

        Item {
            id: strip

            readonly property int inset: root.radio ? 0 : 2

            implicitWidth: segments.implicitWidth + strip.inset * 2
            implicitHeight: root.style.controlHeight
            focus: true
            activeFocusOnTab: true

            Accessible.role: Accessible.Grouping
            Accessible.name: root.modelData.description ?? ""

            Keys.onLeftPressed: root.chooseOther(Math.max(0, root.current - 1))
            Keys.onRightPressed: root.chooseOther(Math.min(root.options.length - 1, root.current + 1))

            Rectangle {
                width: segments.width + strip.inset * 2
                height: parent.height
                visible: !root.radio
                color: root.style.segmentBg
                border.color: root.style.controlBorder
                border.width: root.style.borderWidth
                radius: root.style.radiusControl
            }

            Row {
                id: segments
                x: strip.inset
                y: strip.inset
                height: parent.height - strip.inset * 2

                Repeater {
                    //? A count, so new data or colors keep the items
                    model: root.options.length

                    delegate: Item {
                        id: segment

                        required property int index
                        readonly property bool isCurrent: segment.index === root.current
                        readonly property int markSpace: root.radio ? 18 : root.style.controlPadding

                        objectName: "option" + segment.index
                        width: Math.ceil(label.implicitWidth) + segment.markSpace + root.style.controlPadding
                        height: segments.height

                        Accessible.role: Accessible.RadioButton
                        Accessible.name: label.text
                        Accessible.checkable: true
                        Accessible.checked: segment.isCurrent
                        Accessible.onPressAction: root.chooseOther(segment.index)
                        Accessible.onToggleAction: root.chooseOther(segment.index)

                        Rectangle {
                            anchors.fill: parent
                            visible: !root.radio && (segment.isCurrent || (hover.hovered && root.style.hover))
                            color: segment.isCurrent ? root.style.segmentOn : root.style.controlHover
                            radius: Math.max(0, root.style.radiusControl - strip.inset)
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 12
                            height: 12
                            radius: 6
                            visible: root.radio
                            color: root.style.fieldBg
                            border.color: root.style.controlBorder
                            border.width: 1

                            Rectangle {
                                anchors.centerIn: parent
                                width: 4
                                height: 4
                                radius: 2
                                visible: segment.isCurrent
                                color: root.style.text
                            }
                        }
                        Label {
                            tokens: root.style
                            id: label
                            objectName: "text"
                            x: segment.markSpace
                            height: parent.height
                            text: root.options[segment.index]?.label ?? ""
                            color: segment.isCurrent || root.radio ? root.style.text : root.style.text2
                        }
                        FocusFrame {
                            tokens: root.style
                            visible: strip.activeFocus && segment.isCurrent
                        }

                        HoverHandler { id: hover }
                        TapHandler { onTapped: root.chooseOther(segment.index) }
                    }
                }
            }
        }
    }

    Component {
        id: menuPart

        T.ComboBox {
            id: box
            objectName: "menu"

            //? Wide enough for every option, so choosing moves nothing
            implicitWidth: root.style.controlPadding * 2 + 14 + root.options.reduce(
                (widest, option) => Math.max(widest, Math.ceil(metrics.advanceWidth(option.label))), 0)
            implicitHeight: root.style.controlHeight
            focus: true
            leftPadding: root.style.controlPadding
            rightPadding: root.style.controlPadding + 14
            model: root.options
            textRole: "label"
            valueRole: "id"
            //? Follows the box's own model: replacing that resets the index
            currentIndex: root.indexIn(box.model)
            displayText: root.options[root.current]?.label ?? ""
            onActivated: index => root.choose(index)

            Accessible.name: (root.modelData.description ?? "") + ": " + box.displayText

            FontMetrics {
                id: metrics
                font.family: root.style.fontFamily
                font.pixelSize: root.style.fontBody
            }

            contentItem: Label {
                tokens: root.style
                objectName: "text"
                text: box.displayText
            }

            indicator: Item {
                x: box.width - width - root.style.controlPadding + 2
                width: 10
                height: box.height

                //? Two strokes that meet at the bottom
                Rectangle { x: 0; y: parent.height / 2 - 1; width: 6; height: 1.5; rotation: 45; color: root.style.text2; antialiasing: true }
                Rectangle { x: 4; y: parent.height / 2 - 1; width: 6; height: 1.5; rotation: -45; color: root.style.text2; antialiasing: true }
            }

            background: Rectangle {
                color: root.classic ? root.style.fieldBg
                    : box.hovered && root.style.hover ? root.style.controlHover : root.style.controlBg
                border.color: root.classic ? root.style.bevelShadow : root.style.controlBorder
                border.width: root.style.borderWidth
                radius: root.style.radiusControl

                FocusFrame { tokens: root.style; visible: box.activeFocus }
            }

            delegate: T.ItemDelegate {
                id: entry

                required property int index
                required property var modelData

                objectName: "entry" + entry.index
                width: ListView.view ? ListView.view.width : 0
                height: Math.max(root.style.rowHeight, root.style.controlHeight - 4)
                leftPadding: root.style.controlPadding
                rightPadding: root.style.controlPadding
                highlighted: box.highlightedIndex === entry.index
                text: entry.modelData.label
                contentItem: Label {
                    tokens: root.style
                    text: entry.text
                    color: entry.highlighted ? root.style.selText : root.style.text
                }
                background: Rectangle {
                    color: entry.highlighted ? root.style.sel : "transparent"
                }
            }

            popup: T.Popup {
                y: box.height
                width: box.width
                height: Math.min(contentItem.implicitHeight + 2, root.popupLimit)
                margins: 8
                padding: 1
                contentItem: ListView {
                    objectName: "entries"
                    clip: true
                    implicitHeight: contentHeight
                    boundsBehavior: Flickable.StopAtBounds
                    model: box.delegateModel
                    currentIndex: box.highlightedIndex
                }
                background: Rectangle {
                    color: root.classic ? root.style.fieldBg : root.style.surface
                    border.color: root.style.strokeStrong
                    border.width: 1
                }
            }
        }
    }
}

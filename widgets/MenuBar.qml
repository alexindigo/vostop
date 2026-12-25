pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Templates as T

//? Menu titles in a row, each with a list of entries that opens below it. With
//? the keyboard: Left and Right choose a menu, Down or Enter opens it, Up and
//? Down choose an entry, Escape closes. Titles wrap when space is short.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  menus  [{title, items: [{text, enabled, checked}]}], `checked`
//?              only for entries that switch something
//?   dispatch   (intent, payload) => void
//?              "choose", {menu, item}, both as places counted from 0
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property var menus: root.modelData.menus ?? []
    readonly property var entries: root.menus[root.current]?.items ?? []
    readonly property bool classic: root.style.bevel === "classic"
    readonly property bool opened: popup.visible
    readonly property int titleHeight: root.style.controlHeight - 4
    readonly property int titlePadding: root.classic ? 7 : root.style.controlPadding
    readonly property int entryHeight: Math.max(root.style.rowHeight, root.style.controlHeight - 4)
    readonly property int markSpace: 22
    readonly property var titleWidths: root.widthsOf(root.menus.map(menu => menu.title), metrics.font, root.titlePadding * 2)
    readonly property real entryWidth: root.largest(root.widthsOf(root.entries.map(entry => entry.text), metrics.font,
        root.markSpace + root.style.controlPadding * 2))

    //? Menu the keyboard is on, or that is open
    property int current: 0
    //? Entry the keyboard or pointer is on, -1 for none
    property int highlighted: -1
    //? Title the open menu hangs from
    property Item place: null

    implicitWidth: root.titleWidths.reduce((sum, width) => sum + width, 0)
    implicitHeight: titles.implicitHeight
    activeFocusOnTab: root.menus.length > 0

    Accessible.role: Accessible.MenuBar
    Accessible.focusable: true

    function previewStyle() {
        return {
            bevel: "none", hover: true, controlHeight: 28, controlPadding: 10, rowHeight: 24, radiusControl: 4,
            surface: "#292c30", strokeStrong: "#4d5157", hoverBg: "#1a3daee9", sel: "#4d3daee9", selText: "#fcfcfc",
            text: "#fcfcfc", textDisabled: "#6d757c", focus: "#3daee9", focusWidth: 2, fontFamily: "Noto Sans", fontBody: 13,
            bevelHighlight: "#4d5157", bevelDark: "#16191b"
        }
    }

    function previewData() {
        return { menus: [
            { title: "File", items: [{ text: "Preferences...", enabled: true }, { text: "Exit", enabled: true }] },
            { title: "View", items: [{ text: "Grouped", enabled: true, checked: true }, { text: "Details", enabled: true, checked: false },
                { text: "End Task", enabled: false }] }
        ] }
    }

    //? `font` is an input, so the widths follow the theme's font
    function widthsOf(texts, font, extra) {
        return texts.map(text => Math.ceil(metrics.advanceWidth(text)) + extra)
    }

    function largest(widths) {
        return widths.reduce((most, width) => Math.max(most, width), 0)
    }

    //? The next entry that can be chosen in that direction, around the ends;
    //? -1 when there is none
    function nextEntry(entries, from, step) {
        for (let i = 1; i <= entries.length; ++i) {
            const start = from < 0 && step < 0 ? 0 : from
            const index = ((start + step * i) % entries.length + entries.length) % entries.length
            if (entries[index].enabled !== false)
                return index
        }
        return -1
    }

    function openMenu(index, byKeyboard) {
        root.place = titleItems.itemAt(index)
        if (!root.place)
            return
        root.current = index
        root.highlighted = byKeyboard ? root.nextEntry(root.entries, -1, 1) : -1
        popup.open()
    }

    function toggleMenu(index) {
        if (root.opened && root.current === index)
            popup.close()
        else
            root.openMenu(index, false)
    }

    function neighbor(step) {
        return (root.current + step + root.menus.length) % root.menus.length
    }

    //? Closed first, so what the action opens gets the keyboard
    function choose(index) {
        if (!root.entries[index] || root.entries[index].enabled === false)
            return
        const chosen = { menu: root.current, item: index }
        popup.close()
        if (root.dispatch)
            root.dispatch("choose", chosen)
    }

    function handleBarKey(event) {
        if (root.menus.length === 0)
            return
        switch (event.key) {
        case Qt.Key_Left:
            root.current = root.neighbor(-1)
            break
        case Qt.Key_Right:
            root.current = root.neighbor(1)
            break
        case Qt.Key_Down:
        case Qt.Key_Space:
        case Qt.Key_Return:
        case Qt.Key_Enter:
            if (!event.isAutoRepeat)
                root.openMenu(root.current, true)
            break
        default:
            return
        }
        event.accepted = true
    }

    function handleMenuKey(event) {
        switch (event.key) {
        case Qt.Key_Left:
            root.openMenu(root.neighbor(-1), true)
            break
        case Qt.Key_Right:
            root.openMenu(root.neighbor(1), true)
            break
        case Qt.Key_Up:
            root.highlighted = root.nextEntry(root.entries, root.highlighted, -1)
            break
        case Qt.Key_Down:
            root.highlighted = root.nextEntry(root.entries, root.highlighted, 1)
            break
        case Qt.Key_Space:
        case Qt.Key_Return:
        case Qt.Key_Enter:
            if (!event.isAutoRepeat)
                root.choose(root.highlighted)
            break
        default:
            return
        }
        event.accepted = true
    }

    Keys.onPressed: event => root.handleBarKey(event)

    onMenusChanged: {
        if (root.current >= root.menus.length) {
            popup.close()
            root.current = 0
        }
    }

    FontMetrics {
        id: metrics
        font.family: root.style.fontFamily
        font.pixelSize: root.style.fontBody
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

    Flow {
        id: titles
        width: root.width

        Repeater {
            id: titleItems
            //? A count, so new data or colors keep the titles
            model: root.menus.length

            delegate: Item {
                id: title

                required property int index
                readonly property bool isOpen: root.opened && title.index === root.current

                objectName: "menu" + title.index
                width: Math.min(root.titleWidths[title.index] ?? 0, Math.max(0, root.width))
                height: root.titleHeight

                Accessible.role: Accessible.MenuItem
                Accessible.name: label.text
                Accessible.onPressAction: root.toggleMenu(title.index)

                Rectangle {
                    anchors.fill: parent
                    radius: root.style.radiusControl
                    color: title.isOpen ? root.style.sel : titleHover.hovered && root.style.hover ? root.style.hoverBg : "transparent"
                }
                Label {
                    id: label
                    tokens: root.style
                    objectName: "text"
                    anchors.fill: parent
                    horizontalAlignment: Text.AlignHCenter
                    text: root.menus[title.index]?.title ?? ""
                    color: title.isOpen ? root.style.selText : root.style.text
                }
                Rectangle {
                    objectName: "focusFrame"
                    anchors.fill: parent
                    visible: root.activeFocus && title.index === root.current
                    color: "transparent"
                    border.color: root.style.focus
                    border.width: root.style.focusWidth
                    radius: root.style.radiusControl
                }

                //? With one menu open, pointing at another title opens that
                HoverHandler {
                    id: titleHover
                    onHoveredChanged: {
                        if (titleHover.hovered && root.opened && title.index !== root.current)
                            root.openMenu(title.index, false)
                    }
                }
                TapHandler { onTapped: root.toggleMenu(title.index) }
            }
        }
    }

    T.Popup {
        id: popup
        objectName: "menuPopup"

        x: root.place ? root.place.x : 0
        y: root.place ? root.place.y + root.place.height : root.height
        width: popup.implicitWidth
        height: popup.implicitHeight
        implicitWidth: root.entryWidth + popup.leftPadding + popup.rightPadding
        implicitHeight: root.entries.length * root.entryHeight + popup.topPadding + popup.bottomPadding
        margins: 4
        padding: 2
        focus: true
        //? A press on the bar is for the titles
        closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutsideParent

        background: Rectangle {
            color: root.style.surface
            border.color: root.style.strokeStrong
            border.width: root.classic ? 0 : 1
            radius: root.style.radiusControl

            //? A press anywhere on the menu belongs to the menu. The entries
            //? only watch theirs, which alone lets it through to what is below
            TapHandler {
                acceptedButtons: Qt.AllButtons
                gesturePolicy: TapHandler.ReleaseWithinBounds
            }

            Item {
                anchors.fill: parent
                visible: root.classic

                Rectangle { width: parent.width; height: 1; color: root.style.bevelHighlight }
                Rectangle { width: 1; height: parent.height; color: root.style.bevelHighlight }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.style.bevelDark }
                Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: root.style.bevelDark }
            }
        }

        contentItem: Item {
            focus: true
            Accessible.role: Accessible.PopupMenu
            Accessible.name: root.menus[root.current]?.title ?? ""
            Keys.onPressed: event => root.handleMenuKey(event)

            Column {
                anchors.fill: parent

                Repeater {
                    //? A count, so a switched entry keeps its item
                    model: root.entries.length

                    delegate: Item {
                        id: entry

                        required property int index
                        readonly property var info: root.entries[entry.index] ?? ({ text: "" })
                        readonly property bool usable: entry.info.enabled !== false
                        readonly property bool isHighlighted: entry.usable && entry.index === root.highlighted

                        objectName: "entry" + entry.index
                        width: parent ? parent.width : 0
                        height: root.entryHeight

                        Rectangle {
                            anchors.fill: parent
                            color: entry.isHighlighted ? root.style.sel : "transparent"
                        }
                        //? Check mark of two strokes
                        Item {
                            objectName: "mark"
                            x: root.style.controlPadding
                            anchors.verticalCenter: parent.verticalCenter
                            width: 12
                            height: 10
                            visible: entry.info.checked === true

                            Rectangle { x: 0; y: 6; width: 6; height: 1.5; rotation: 45; antialiasing: true; color: entryText.color }
                            Rectangle { x: 3; y: 4; width: 10; height: 1.5; rotation: -50; antialiasing: true; color: entryText.color }
                        }
                        //? The entry for screen readers, which read `enabled` of the
                        //? item. The pointer still reaches an entry that is off
                        Item {
                            objectName: "control"
                            anchors.fill: parent
                            enabled: entry.usable

                            Accessible.role: Accessible.MenuItem
                            Accessible.name: entry.info.text
                            Accessible.checkable: entry.info.checked !== undefined
                            Accessible.checked: entry.info.checked === true
                            Accessible.onPressAction: root.choose(entry.index)

                            Label {
                                id: entryText
                                tokens: root.style
                                objectName: "text"
                                anchors.fill: parent
                                anchors.leftMargin: root.style.controlPadding + root.markSpace
                                anchors.rightMargin: root.style.controlPadding
                                text: entry.info.text
                                color: !entry.usable ? root.style.textDisabled
                                    : entry.isHighlighted ? root.style.selText : root.style.text
                            }
                        }

                        HoverHandler {
                            id: entryHover
                            onHoveredChanged: {
                                if (entryHover.hovered)
                                    root.highlighted = entry.index
                            }
                        }
                        TapHandler { onTapped: root.choose(entry.index) }
                    }
                }
            }
        }
    }
}

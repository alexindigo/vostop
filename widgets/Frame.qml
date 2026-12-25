import QtQuick

//? Background and header of a panel: a card, or a classic group box with the
//? title on its border. The content is placed above it by vostop, inside
//? `pad` on every side and below the header when there is one.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  title          text, may be empty
//?              titled         whether the title strip is there
//?              iconSpace      width kept free before the title for its icon
//?              detail         quiet text of the header, shortens first
//?              value          strong text at the end of the header
//?              rowY, rowHeight  line for detail and value: the title strip of
//?                             a card, a line below the title of a group box
//?              controlsSpace  width kept free at its end for controls
//?   dispatch   (intent, payload) => void, not used by this widget
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property bool isGroupBox: root.style.frame === "groupbox"

    readonly property string title: root.modelData.title ?? ""
    readonly property bool titled: root.modelData.titled ?? false
    readonly property real iconSpace: root.modelData.iconSpace ?? 0
    readonly property real controlsSpace: root.modelData.controlsSpace ?? 0
    readonly property string detail: root.modelData.detail ?? ""
    readonly property string value: root.modelData.value ?? ""

    implicitWidth: root.style.pad * 2 + root.iconSpace + Math.ceil(titleText.implicitWidth)
    implicitHeight: 160

    function previewStyle() {
        return {
            frame: "card", surface: "#292c30", stroke: "#3b3f44", text: "#fcfcfc", text2: "#bdc3c7",
            bevelHighlight: "#4d5157", bevelShadow: "#1b1e20", radiusCard: 6, borderWidth: 1,
            titleHeight: 36, pad: 12, fontFamily: "Noto Sans", fontTitle: 14, fontBody: 13
        }
    }

    function previewData() {
        return {
            title: "Memory", titled: true, iconSpace: 0, detail: "62.6 GiB physical", value: "34%",
            rowY: 0, rowHeight: 36, controlsSpace: 0
        }
    }

    //? Room for the title: on a card it shares the strip with the value
    function titleLimit(width, valueWidth) {
        const inner = width - root.style.pad * 2 - root.iconSpace
        return Math.max(0, root.isGroupBox ? inner : inner - root.controlsSpace - valueWidth)
    }

    Rectangle {
        anchors.fill: parent
        visible: !root.isGroupBox
        color: root.style.surface
        border.color: root.style.stroke
        border.width: root.style.borderWidth
        radius: root.style.radiusCard

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: strip.bottom
            height: root.style.borderWidth
            visible: root.titled
            color: root.style.stroke
        }

        Item {
            id: strip
            width: parent.width
            height: root.style.titleHeight
        }
    }

    //? Etched line: a dark outline with a light one a pixel further in
    Item {
        id: groupBox
        anchors.fill: parent
        visible: root.isGroupBox

        Item {
            id: borderArea
            anchors.fill: parent
            anchors.topMargin: root.titled ? titleStrip.height / 2 : 0

            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: 1
                anchors.topMargin: 1
                color: "transparent"
                border.color: root.style.bevelHighlight
            }
            Rectangle {
                anchors.fill: parent
                anchors.rightMargin: 1
                anchors.bottomMargin: 1
                color: "transparent"
                border.color: root.style.bevelShadow
            }
        }
    }

    Item {
        id: titleStrip
        width: parent.width
        height: root.style.titleHeight
        visible: root.titled

        //? Interrupts the group box line behind the icon and title
        Rectangle {
            anchors.left: titleText.left
            anchors.leftMargin: -root.iconSpace - 3
            anchors.right: titleText.right
            anchors.rightMargin: -3
            height: parent.height
            visible: root.isGroupBox && (titleText.text !== "" || root.iconSpace > 0)
            color: root.style.surface
        }

        Text {
            id: titleText
            objectName: "title"
            anchors.left: parent.left
            anchors.leftMargin: root.style.pad + root.iconSpace
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(Math.ceil(implicitWidth), root.titleLimit(root.width, valueText.width))
            text: root.title
            textFormat: Text.PlainText
            color: root.style.text
            font.family: root.style.fontFamily
            font.pixelSize: root.style.fontTitle
            font.weight: root.isGroupBox ? Font.Normal : Font.DemiBold
            elide: Text.ElideRight
        }
    }

    Item {
        id: detailRow
        readonly property real start: root.isGroupBox ? root.style.pad
            : root.style.pad + root.iconSpace + titleText.width + (titleText.width > 0 ? 8 : 0)

        y: root.modelData.rowY ?? 0
        width: parent.width
        height: root.modelData.rowHeight ?? 0
        visible: root.titled

        Text {
            objectName: "detail"
            anchors.left: parent.left
            anchors.leftMargin: detailRow.start
            anchors.right: valueText.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            //? Nothing is better than a lone ellipsis
            visible: root.detail !== "" && width > 24
            text: root.detail
            textFormat: Text.PlainText
            color: root.style.text2
            font.family: root.style.fontFamily
            font.pixelSize: root.style.fontBody
            elide: Text.ElideRight
        }
        Text {
            id: valueText
            objectName: "headerValue"
            anchors.right: parent.right
            anchors.rightMargin: root.style.pad + root.controlsSpace
            anchors.verticalCenter: parent.verticalCenter
            //? Never more than half, so the title stays readable
            width: root.value === "" ? 0 : Math.min(Math.ceil(implicitWidth), root.width / 2)
            horizontalAlignment: Text.AlignRight
            text: root.value
            textFormat: Text.PlainText
            color: root.style.text
            font.family: root.style.fontFamily
            font.pixelSize: root.style.fontBody
            font.weight: root.isGroupBox ? Font.Normal : Font.DemiBold
            font.features: ({ "tnum": 1 })
            elide: Text.ElideRight
        }
    }
}

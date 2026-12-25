pragma ComponentBehavior: Bound

import QtQuick

//? What a whole is made of, as adjoining parts. What is left shows the track.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  segments  [{fraction, color}] from left to right
//?   dispatch   (intent, payload) => void, not used by this widget
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property bool classic: root.style.bevel === "classic"
    readonly property var spans: root.spansOf(root.modelData.segments ?? [])

    implicitWidth: 120
    implicitHeight: root.classic ? 14 : 10

    function previewStyle() {
        return { track: "#3b3f44", bevel: "none", bevelHighlight: "#4d5157", bevelShadow: "#1b1e20" }
    }

    function previewData() {
        return { segments: [{ fraction: 0.34, color: "#81c784" }, { fraction: 0.29, color: "#4fc3f7" }] }
    }

    //? [{start, end, color}], never past the end of the bar
    function spansOf(segments) {
        const spans = []
        let at = 0
        for (const segment of segments) {
            const end = Math.min(1, at + Math.max(0, segment.fraction ?? 0))
            spans.push({ start: at, end: end, color: segment.color })
            at = end
        }
        return spans
    }

    Rectangle {
        id: track
        anchors.fill: parent
        color: root.style.track
        radius: root.classic ? 0 : 3
    }

    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.classic ? 1 : 0

        Repeater {
            //? A count, so new data keeps the items
            model: root.spans.length

            delegate: Rectangle {
                id: part

                required property int index
                readonly property var span: root.spans[part.index] ?? { start: 0, end: 0 }
                readonly property real startRadius: part.span.start === 0 ? track.radius : 0
                readonly property real endRadius: part.span.end > 0.999 ? track.radius : 0

                objectName: "segment" + part.index
                x: area.width * part.span.start
                width: area.width * (part.span.end - part.span.start)
                height: area.height
                color: part.span.color ?? "transparent"
                topLeftRadius: part.startRadius
                bottomLeftRadius: part.startRadius
                topRightRadius: part.endRadius
                bottomRightRadius: part.endRadius
            }
        }
    }

    Item {
        anchors.fill: parent
        visible: root.classic

        Rectangle { width: parent.width; height: 1; color: root.style.bevelShadow }
        Rectangle { width: 1; height: parent.height; color: root.style.bevelShadow }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.style.bevelHighlight }
        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: root.style.bevelHighlight }
    }
}

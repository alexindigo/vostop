import QtQuick

//? How full one thing is, as a flat bar or as classic blocks.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  fraction  0 to 1
//?              color     of the filled part
//?   dispatch   (intent, payload) => void, not used by this widget
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    readonly property bool classic: root.style.bevel === "classic"
    readonly property real fraction: root.clamped(root.modelData.fraction)
    readonly property color ink: root.modelData.color ?? root.style.accent

    implicitWidth: 80
    implicitHeight: root.classic ? 14 : 6

    Accessible.role: Accessible.ProgressBar
    Accessible.name: Math.round(root.fraction * 100) + "%"

    function previewStyle() {
        return { track: "#3b3f44", accent: "#3daee9", bevel: "none", bevelHighlight: "#4d5157", bevelShadow: "#1b1e20" }
    }

    function previewData() {
        return { fraction: 0.49, color: "#81c784" }
    }

    function clamped(fraction) {
        return Math.min(Math.max(fraction ?? 0, 0), 1)
    }

    //? Left edges of the 7 px blocks, 2 px apart, that show a filled length
    function blocks(length) {
        const edges = []
        for (let at = 0; at < length; at += 9)
            edges.push(at)
        return edges
    }

    Rectangle {
        anchors.fill: parent
        visible: !root.classic
        color: root.style.track
        radius: height / 2

        Rectangle {
            objectName: "fill"
            width: parent.width * root.fraction
            height: parent.height
            radius: Math.min(width, height) / 2
            color: root.ink
        }
    }

    Item {
        anchors.fill: parent
        visible: root.classic

        Rectangle { width: parent.width; height: 1; color: root.style.bevelShadow }
        Rectangle { width: 1; height: parent.height; color: root.style.bevelShadow }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.style.bevelHighlight }
        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: root.style.bevelHighlight }

        Canvas {
            id: blockArea
            anchors.fill: parent
            anchors.margins: 2

            readonly property var look: [root.fraction, root.ink, root.classic]
            onLookChanged: blockArea.requestPaint()
            onWidthChanged: blockArea.requestPaint()
            onHeightChanged: blockArea.requestPaint()

            onPaint: {
                const ctx = blockArea.getContext("2d")
                const length = blockArea.width * root.fraction
                ctx.clearRect(0, 0, blockArea.width, blockArea.height)
                ctx.fillStyle = root.ink
                for (const x of root.blocks(length))
                    ctx.fillRect(x, 0, Math.min(7, length - x), blockArea.height)
            }
        }
    }
}

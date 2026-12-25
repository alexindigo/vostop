.pragma library

//? A panel whose size and optional declarations come from layout props
const probeSource = "import QtQuick\n"
    + "Item {\n"
    + "    property string label: \"none\"\n"
    + "    property int count: 7\n"
    + "    property bool flag: true\n"
    + "    property real contentWidth: 0\n"
    + "    property real contentHeight: 0\n"
    + "    property real minimumWidth: 0\n"
    + "    property bool takesSpace: true\n"
    + "    objectName: \"probe-\" + label\n"
    + "    implicitWidth: contentWidth\n"
    + "    implicitHeight: contentHeight\n"
    + "}\n"

function node(extra) {
    return Object.assign({ direction: "rows", gap: 0, grow: 1, minWidth: 0, minHeight: 0 }, extra)
}

//? Sanitized node of a probe, found in the scene as "probe-<label>"
function probe(label, props, extra) {
    return node(Object.assign({ source: "Probe", props: Object.assign({ label: label }, props) }, extra))
}

function box(direction, children, extra) {
    return node(Object.assign({ direction: direction, children: children }, extra))
}

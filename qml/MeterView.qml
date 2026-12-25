import QtQuick
import Vostop
import "logic/StatCatalog.js" as StatCatalog

//? Processor or memory level on a segment display
Item {
    id: root

    //? "cpu" or "mem"
    property string metric: "cpu"
    //? One bar per core, or memory and swap
    property bool detailed: false
    property bool reading: true

    implicitWidth: meter.implicitWidth
    implicitHeight: meter.implicitHeight

    WidgetHost {
        id: meter
        objectName: "meterHost"
        anchors.fill: parent
        widget: "SegmentMeter"
        modelData: ({
            bars: StatCatalog.meterBars(root.metric, root.detailed, Resources),
            text: root.reading ? Resources.statText(root.metric === "mem" ? "mem.used" : "cpu.usage") : ""
        })
    }
}

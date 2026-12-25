import QtQuick
import QtQuick.Layouts
import Vostop
import Top

//? Graphics devices, or a note when none is supported
PanelFrame {
    id: root

    property string panelTitle: qsTr("GPU")
    readonly property real minimumWidth: 200
    //? One device is named in the header
    readonly property var single: GpuMonitor.gpus.length === 1 ? GpuMonitor.gpus[0] : null

    title: qsTr("GPU")
    icon: "gpu"
    detail: root.single ? Resources.gpuDetail(root.single) : ""
    value: root.single ? Resources.statText("gpu.usage") : ""

    GpuView {
        Layout.fillWidth: true
        Layout.fillHeight: GpuMonitor.gpus.length === 0
        Layout.alignment: Qt.AlignTop
        showNames: root.single === null
    }
}

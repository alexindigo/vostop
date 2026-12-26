import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Vostop

//? Stands in for something that cannot be shown. Its implicit size is fixed,
//? so it stays visible wherever sizes come from the content.
Rectangle {
    id: root

    property string title: ""
    property string message: ""

    implicitWidth: 240
    implicitHeight: 80
    readonly property real minimumWidth: root.implicitWidth
    clip: true
    color: Theme.surface
    border.color: Theme.stroke
    radius: Theme.radiusCard

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.pad
        spacing: 4

        Label {
            text: root.title
            color: Theme.dangerText
            font.bold: true
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        Label {
            text: root.message
            color: Theme.text2
            font.pixelSize: Theme.fontSmall
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Vostop
import Top
import "logic/StatCatalog.js" as StatCatalog

//? Every mount with its usage and transfer rates
Item {
    id: root

    //? Mounts to show before the list scrolls by itself; 0 shows them all
    property int visibleMounts: 0

    readonly property int count: DiskMonitor.mounts.length
    readonly property bool isEmpty: root.count === 0
    readonly property bool limited: root.visibleMounts > 0 && root.count > root.visibleMounts
    readonly property var tokens: Theme.tokens

    implicitWidth: root.isEmpty ? empty.implicitWidth : list.implicitWidth
    //? Mounts are equally high, so a part of the list is a part of its height
    implicitHeight: root.isEmpty ? empty.implicitHeight
        : Math.ceil(list.implicitHeight * (root.limited ? root.visibleMounts / root.count : 1))

    Flickable {
        id: scroller
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: list.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        //? A list that fits leaves the wheel to the layout
        interactive: scroller.contentHeight > scroller.height + 1

        ScrollBar.vertical: ScrollBar {
            id: bar
            policy: scroller.interactive ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
        }

        ColumnLayout {
            id: list
            width: scroller.width - (scroller.interactive ? bar.width + 4 : 0)
            spacing: Theme.gap

            Repeater {
                //? A count, so a tick keeps the rows
                model: root.count

                delegate: ColumnLayout {
                    id: mount

                    required property int index
                    readonly property var info: StatCatalog.mountInfo(DiskMonitor.mounts[mount.index])

                    objectName: "mount" + mount.index
                    spacing: 3

                    WidgetHost {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        widget: "InfoRow"
                        modelData: ({ title: mount.info.title, detail: mount.info.detail, values: [{ text: mount.info.percent }] })
                    }
                    WidgetHost {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        widget: "UsageBar"
                        modelData: ({ fraction: mount.info.fraction, color: root.tokens[mount.info.token] })
                    }
                    WidgetHost {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        widget: "InfoRow"
                        modelData: ({ detail: mount.info.usage, values: [
                            { label: qsTr("R"), text: mount.info.read, sample: "99.9 MiB/s" },
                            { label: qsTr("W"), text: mount.info.write, sample: "99.9 MiB/s" }] })
                    }
                }
            }
        }
    }

    WidgetHost {
        id: empty
        anchors.fill: parent
        visible: root.isEmpty
        widget: "EmptyState"
        modelData: ({ text: qsTr("no mounts") })
    }
}

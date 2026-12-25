import QtQuick
import Vostop

//? Tabs of one page group, drawn by the editable PageTabs widget. With
//? `framed` the widget also draws the page area below the tabs.
Item {
    id: root

    required property string group
    property bool framed: false
    readonly property var pages: PageState.pages(root.group)
    readonly property bool failed: host.failed

    implicitWidth: host.implicitWidth
    implicitHeight: host.implicitHeight

    function forward(intent, payload) {
        if (intent === "page.select")
            AppActions.dispatch(intent, { group: root.group, index: payload })
    }

    WidgetHost {
        id: host
        anchors.fill: parent
        widget: "PageTabs"
        modelData: ({
            pages: root.pages,
            current: PageState.currentIndex(root.group),
            framed: root.framed
        })
        dispatch: root.forward
    }
}

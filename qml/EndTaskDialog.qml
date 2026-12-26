import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Vostop

//? Asks before a process is ended. Open while `target` is set, {pid, name, identity};
//? Cancel has the focus, and Enter presses the focused button.
Dialog {
    id: root

    property var target: null
    //? Kept while the dialog closes
    property var shown: ({ pid: 0, name: "" })

    signal confirmed()
    signal cancelled()

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: parent ? Math.min(440, parent.width - 32) : 440
    modal: true
    focus: true
    padding: Theme.pad
    closePolicy: Popup.CloseOnEscape
    title: qsTr("End process?")

    background: Rectangle {
        color: Theme.surface
        border.color: Theme.strokeStrong
        border.width: Theme.borderWidth
        radius: Theme.radiusCard
    }

    onTargetChanged: {
        if (root.target) {
            root.shown = root.target
            root.open()
        } else {
            root.close()
        }
    }
    onOpened: cancelButton.focusContent()
    //? However it was closed, an open question is answered with no
    onClosed: {
        if (root.target)
            root.cancelled()
    }

    contentItem: Label {
        objectName: "question"
        text: qsTr("Send SIGTERM to %2 (pid %1)?").arg(root.shown.pid).arg(root.shown.name)
        textFormat: Text.PlainText
        color: Theme.text
        wrapMode: Text.Wrap
    }

    footer: Item {
        implicitHeight: buttons.implicitHeight + Theme.pad
        implicitWidth: buttons.implicitWidth + Theme.pad * 2

        RowLayout {
            id: buttons
            anchors.right: parent.right
            anchors.rightMargin: Theme.pad
            spacing: Theme.gap

            WidgetHost {
                id: cancelButton
                objectName: "cancelButton"
                widget: "Button"
                modelData: ({ text: qsTr("Cancel") })
                dispatch: () => root.close()
            }
            WidgetHost {
                objectName: "endButton"
                widget: "Button"
                modelData: ({ text: qsTr("End process"), danger: true })
                dispatch: () => root.confirmed()
            }
        }
    }
}

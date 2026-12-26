import QtQuick

//? What is known about one process, in as many lines as it needs.
//?
//? Inputs (vostop sets all three; the defaults only serve a standalone preview):
//?   style      theme tokens by name
//?   modelData  title    name and id
//?              facts    details on one line, may be empty
//?              files    open files, may be empty
//?              notice   why there is nothing more to expect, may be empty
//?              message  outcome of the last action, may be empty
//?              failed   whether that outcome is a failure
//?   dispatch   (intent, payload) => void, not used by this widget
Item {
    id: root

    property var style: root.previewStyle()
    property var modelData: root.previewData()
    property var dispatch: null

    implicitWidth: 200
    implicitHeight: Math.ceil(lines.implicitHeight)

    function previewStyle() {
        return {
            text: "#fcfcfc", text2: "#bdc3c7", warn: "#c9a227", dangerText: "#f08a95",
            fontFamily: "Noto Sans", fontBody: 13, fontSmall: 12
        }
    }

    function previewData() {
        return {
            title: "cc1plus, PID 7802", facts: "Running, threads: 1, PPID 7740 (make), elapsed 00:03:41, 640 MiB",
            files: "Open files (2): /tmp/a.s, /home/user/src/main.cpp", notice: "", message: "cc1plus: Priority changed to 5 (PID 7802)",
            failed: false
        }
    }

    component Line: Text {
        id: line
        required property var tokens
        visible: text !== ""
        Accessible.role: Accessible.StaticText
        Accessible.name: line.text
        Accessible.ignored: !line.visible
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: line.tokens.text2
        font.family: line.tokens.fontFamily
        font.pixelSize: line.tokens.fontBody
    }

    Column {
        id: lines
        width: root.width
        spacing: 2

        Line {
            tokens: root.style
            width: lines.width
            objectName: "title"
            text: root.modelData.title ?? ""
            color: root.style.text
            font.weight: Font.DemiBold
        }
        Line {
            tokens: root.style
            width: lines.width
            objectName: "notice"
            text: root.modelData.notice ?? ""
            color: root.style.warn
        }
        Line {
            tokens: root.style
            width: lines.width
            objectName: "facts"
            text: root.modelData.facts ?? ""
        }
        //? Paths can be long, and there may be many
        Line {
            tokens: root.style
            width: lines.width
            objectName: "files"
            text: root.modelData.files ?? ""
            font.pixelSize: root.style.fontSmall
            wrapMode: Text.WrapAnywhere
            maximumLineCount: 3
            elide: Text.ElideRight
        }
        Line {
            tokens: root.style
            width: lines.width
            objectName: "message"
            text: root.modelData.message ?? ""
            color: root.modelData.failed ? root.style.dangerText : root.style.text
        }
    }
}

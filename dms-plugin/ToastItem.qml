pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Common
import qs.DCommon.Widgets

Item {
    id: toast

    required property int uid
    required property string filePath
    required property string fileName
    required property string title

    property string scriptPath: ""
    property int dismissMs: 5000

    property bool editing: false
    property string renameError: ""
    property string pendingTarget: ""
    property string pendingName: ""

    property real pad: Theme.notificationCardPadding

    signal dismissed(int uid)
    signal renamed(int uid, string newPath)

    implicitWidth: surface.width
    implicitHeight: surface.height

    Behavior on y {
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    Component.onCompleted: {
        toast.opacity = 0;
        enterAnim.start();
    }

    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: toast; property: "opacity"; from: 0; to: 1; duration: 150 }
    }

    Loader {
        id: shadowLoader
        anchors.fill: surface
        z: -1
        active: Theme.elevationEnabled
        sourceComponent: ElevationShadow {
            level: Theme.elevationLevel2
            targetColor: surface.color
            targetRadius: surface.radius
        }
    }

    Rectangle {
        id: surface
        width: row.width + 2 * toast.pad
        height: row.height + 2 * toast.pad
        color: Theme.cardSurface
        radius: Theme.cornerRadiusL

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 12

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                StyledText {
                    text: toast.title
                    font.pixelSize: 12
                    color: Theme.onSurfaceVariant
                }

                Text {
                    id: nameText
                    visible: !toast.editing
                    text: toast.fileName
                    color: Theme.onSurface
                    font.pixelSize: 14

                    TapHandler {
                        cursorShape: Qt.PointingHandCursor
                        onTapped: toast.beginEdit()
                    }
                }

                TextField {
                    id: renameField
                    visible: toast.editing
                    width: 220
                    text: toast.fileName
                    font.pixelSize: 14
                    background: Rectangle {
                        color: "transparent"
                        radius: 4
                        border.color: Theme.outline
                    }
                    Keys.onEscapePressed: toast.cancelEdit()
                    onActiveFocusChanged: {
                        if (!activeFocus)
                            toast.cancelEdit();
                    }
                }

                StyledText {
                    visible: toast.renameError !== ""
                    text: toast.renameError
                    font.pixelSize: 11
                    color: Theme.error
                }
            }

            ToastButton {
                anchors.verticalCenter: parent.verticalCenter
                text: "Open"
                action: () => Quickshell.execDetached(["xdg-open", toast.filePath])
            }

            ToastButton {
                anchors.verticalCenter: parent.verticalCenter
                text: "Show in folder"
                action: () => Quickshell.execDetached(["xdg-open", toast.dirname(toast.filePath)])
            }
        }
    }

    HoverHandler {
        onHoveredChanged: {
            if (hovered)
                dismissTimer.stop();
            else
                dismissTimer.restart();
        }
    }

    Timer {
        id: dismissTimer
        interval: toast.dismissMs
        running: true
        repeat: false
        onTriggered: toast.dismissed(toast.uid)
    }

    Process {
        id: renameProcess
        command: ["python3", toast.scriptPath, "rename", toast.pendingTarget, toast.pendingName]
        stdout: SplitParser {
            onRead: line => toast.handleRenameLine(line)
        }
    }

    function dirname(p) {
        const i = p.lastIndexOf("/");
        return i < 0 ? "." : p.slice(0, i);
    }

    function beginEdit() {
        toast.editing = true;
        renameField.forceActiveFocus();
        renameField.selectAll();
    }

    function commitRename(newName) {
        newName = newName.trim();
        if (!newName) {
            toast.renameError = "name is empty";
            return;
        }
        toast.renameError = "";
        toast.pendingTarget = toast.filePath;
        toast.pendingName = newName;
        renameProcess.running = true;
    }

    function cancelEdit() {
        toast.editing = false;
        toast.renameError = "";
    }

    function handleRenameLine(line) {
        const s = line.trim();
        if (!s)
            return;
        if (s.startsWith("ERROR:")) {
            toast.renameError = s.slice(6).trim();
            return;
        }
        toast.editing = false;
        toast.renameError = "";
        toast.renamed(toast.uid, s);
    }

    component ToastButton: Rectangle {
        property string text: ""
        property var action: null

        height: 28
        width: label.implicitWidth + 20
        radius: Theme.cornerRadiusS
        color: hoverArea.containsMouse ? Theme.buttonBg : "transparent"

        StyledText {
            id: label
            anchors.centerIn: parent
            text: parent.text
            font.pixelSize: 13
            color: Theme.primary
        }

        MouseArea {
            id: hoverArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (parent.action)
                    parent.action();
            }
        }
    }
}

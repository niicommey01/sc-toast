pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Modules.Plugins

PluginComponent {
    id: root

    property string scriptPath: "/home/nii01/kitchen/screenshot-toast/toastctl.py"
    property int dismissMs: 5000
    property int maxToasts: 5
    property int _uidSeq: 0

    function extKind(path) {
        const p = path.toLowerCase();
        if (p.endsWith(".png") || p.endsWith(".jpg") || p.endsWith(".jpeg") || p.endsWith(".webp"))
            return "screenshot";
        if (p.endsWith(".mp4") || p.endsWith(".webm") || p.endsWith(".mkv") || p.endsWith(".mov"))
            return "recording";
        return null;
    }

    function onWatchLine(line) {
        const path = line.trim();
        if (!path || root.extKind(path) === null)
            return;
        root.enqueue(path);
    }

    function enqueue(path) {
        const kind = root.extKind(path);
        const name = path.slice(path.lastIndexOf("/") + 1);
        const title = kind === "recording" ? "Recording saved" : "Screenshot saved";
        if (toastModel.count >= root.maxToasts)
            toastModel.remove(0);
        toastModel.append({ uid: root._uidSeq++, filePath: path, fileName: name, title: title });
    }

    function removeByUid(uid) {
        for (let i = 0; i < toastModel.count; i++) {
            if (toastModel.get(i).uid === uid) {
                toastModel.remove(i);
                return;
            }
        }
    }

    function applyRename(uid, newPath) {
        for (let i = 0; i < toastModel.count; i++) {
            if (toastModel.get(i).uid === uid) {
                toastModel.set(i, {
                    filePath: newPath,
                    fileName: newPath.slice(newPath.lastIndexOf("/") + 1)
                });
                return;
            }
        }
    }

    Process {
        id: watcherProcess
        command: ["python3", root.scriptPath, "watch"]
        running: true
        stdout: SplitParser {
            onRead: line => root.onWatchLine(line)
        }
    }

    PanelWindow {
        id: toastWindow
        visible: toastModel.count > 0
        color: "transparent"
        height: stack.height + 24

        WlrLayershell.layer: WlrLayershell.Overlay
        WlrLayershell.exclusiveZone: -1
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        anchors {
            bottom: true
            left: true
            right: true
        }

        Column {
            id: stack
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: 24
            }
            spacing: 8

            Repeater {
                model: toastModel
                delegate: ToastItem {
                    scriptPath: root.scriptPath
                    dismissMs: root.dismissMs

                    onDismissed: uid => root.removeByUid(uid)
                    onRenamed: (uid, newPath) => root.applyRename(uid, newPath)
                }
            }
        }
    }

    ListModel {
        id: toastModel
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.Modules.Plugins

PluginComponent {
    id: root

    property string scriptPath: "/home/nii01/kitchen/screenshot-toast/toastctl.py"
    property int dismissMs: 7000
    property int maxToasts: 5
    property int _uidSeq: 0

    // Card geometry, shared with the delegates so the stack can be laid out
    // (and the blur/input regions computed) without measuring.
    readonly property int cardWidth: 480
    readonly property int cardHeight: 76
    readonly property int cardRadius: 20
    readonly property int gap: 10
    readonly property int bottomMargin: 36
    // Room around each card for its drop shadow and the hover close button.
    readonly property int shadowPad: 44

    // Glass only when the compositor will actually blur behind us; otherwise
    // the card falls back to a near-opaque surface so text stays legible.
    readonly property bool glass: BlurService.enabled

    // Live toast items, by slot. The blur and input regions bind to these.
    property var slots: []
    property int editingCount: 0

    // Collapsed, older toasts tuck in behind the newest one like a deck of
    // cards; hovering the stack fans them out into a list.
    property bool expanded: false
    readonly property int peek: 10          // px each buried card shows above the one in front
    readonly property real depthScale: 0.05 // scale lost per level of depth
    readonly property int maxVisibleDepth: 2

    function setHovered(h) {
        if (h) {
            collapseTimer.stop();
            root.expanded = true;
        } else {
            collapseTimer.restart();
        }
    }

    Timer {
        id: collapseTimer
        interval: 320
        onTriggered: {
            if (root.editingCount === 0)
                root.expanded = false;
        }
    }

    onEditingCountChanged: {
        if (root.editingCount === 0 && !stackHover.hovered)
            collapseTimer.restart();
    }

    // Vertical span of every card on screen, for the input mask: one box, so
    // moving between fanned-out cards never drops the hover.
    readonly property real inputTop: {
        let top = Infinity;
        for (const t of root.slots)
            if (t && t.inputH > 0)
                top = Math.min(top, t.inputY);
        return top === Infinity ? 0 : top;
    }
    readonly property real inputBottom: {
        let bottom = 0;
        for (const t of root.slots)
            if (t && t.inputH > 0)
                bottom = Math.max(bottom, t.inputY + t.inputH);
        return bottom;
    }

    function claimSlot(item) {
        const s = root.slots.slice();
        while (s.length < root.maxToasts)
            s.push(null);
        const i = s.indexOf(null);
        if (i < 0)
            return;
        s[i] = item;
        root.slots = s;
    }

    function releaseSlot(item) {
        const s = root.slots.slice();
        const i = s.indexOf(item);
        if (i < 0)
            return;
        s[i] = null;
        root.slots = s;
    }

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
        const title = kind === "recording" ? "Screen Recording" : "Screenshot";
        if (toastModel.count >= root.maxToasts)
            toastModel.remove(0);
        toastModel.append({ uid: root._uidSeq++, filePath: path, fileName: name, title: title, kind: kind });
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

    // One blur region per slot; each shrinks with its card's animations.
    component SlotRegion: Region {
        required property int slot
        readonly property Item t: root.slots[slot] ?? null
        x: t ? t.blurX : 0
        y: t ? t.blurY : 0
        width: t ? t.blurW : 0
        height: t ? t.blurH : 0
        radius: t ? t.blurRadius : 0
    }

    PanelWindow {
        id: toastWindow
        visible: toastModel.count > 0
        color: "transparent"
        implicitWidth: root.cardWidth + 2 * root.shadowPad
        implicitHeight: root.maxToasts * (root.cardHeight + root.gap) + root.bottomMargin + root.shadowPad

        WlrLayershell.namespace: "screenshot-toast"
        WlrLayershell.layer: WlrLayershell.Overlay
        WlrLayershell.exclusiveZone: -1
        // Keys are only needed while a filename is being edited.
        WlrLayershell.keyboardFocus: root.editingCount > 0 ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        anchors.bottom: true

        // The close button overhangs the card corner, hence the 10px slack.
        mask: Region {
            x: root.shadowPad - 10
            y: root.inputBottom > root.inputTop ? root.inputTop - 10 : 0
            width: root.inputBottom > root.inputTop ? root.cardWidth + 20 : 0
            height: root.inputBottom > root.inputTop ? root.inputBottom - root.inputTop + 20 : 0
        }

        Region {
            id: blurRegion
            SlotRegion { slot: 0 }
            SlotRegion { slot: 1 }
            SlotRegion { slot: 2 }
            SlotRegion { slot: 3 }
            SlotRegion { slot: 4 }
        }

        BackgroundEffect.blurRegion: root.glass ? blurRegion : null

        // niri can drop a region published before the surface is mapped, so
        // republish once things settle (the same dance DMS's WindowBlur does).
        function kickBlur() {
            if (!root.glass || !toastWindow.visible)
                return;
            toastWindow.BackgroundEffect.blurRegion = null;
            toastWindow.BackgroundEffect.blurRegion = blurRegion;
        }

        onVisibleChanged: if (visible) kickTimer.restart()

        Timer {
            id: kickTimer
            interval: 32
            onTriggered: toastWindow.kickBlur()
        }

        Connections {
            target: root
            function onSlotsChanged() {
                kickTimer.restart();
            }
        }

        Item {
            id: stackArea
            anchors.fill: parent

            HoverHandler {
                id: stackHover
                onHoveredChanged: root.setHovered(hovered)
            }

            Repeater {
                model: toastModel
                delegate: ToastItem {
                    host: root
                    stackHeight: stackArea.height
                    count: toastModel.count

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

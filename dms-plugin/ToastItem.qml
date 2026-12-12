pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.Common
import qs.DCommon.Widgets

// One glass card. The root item is the card plus a small inset on every side
// so the hover close button (which overhangs the top-left corner) still
// counts as "inside" for hover and input.
Item {
    id: toast

    required property int index
    required property int uid
    required property string filePath
    required property string fileName
    required property string title
    required property string kind

    property var host
    property real stackHeight: 0
    property int count: 1

    property bool editing: false
    property bool leaving: false
    property bool entered: false
    property string renameError: ""
    property string pendingTarget: ""
    property string pendingName: ""

    signal dismissed(int uid)
    signal renamed(int uid, string newPath)

    // ---- layout -----------------------------------------------------------
    readonly property int inset: 10
    readonly property int cardW: host.cardWidth
    readonly property int cardH: host.cardHeight
    readonly property int fromBottom: count - 1 - index

    x: host.shadowPad - inset
    y: stackHeight - host.bottomMargin - cardH - fromBottom * (cardH + host.gap) - inset
    width: cardW + 2 * inset
    height: cardH + 2 * inset

    property bool _placed: false
    Behavior on y {
        enabled: toast._placed
        SpringAnimation { spring: 3.2; damping: 0.32; mass: 1.0; epsilon: 0.2 }
    }

    // ---- animated presentation state ---------------------------------------
    property real liftY: 0      // vertical offset for enter/exit
    property real dragX: 0      // horizontal swipe offset
    property real sc: 1         // card scale
    property real op: 1         // card opacity

    // Window-space geometry the parent turns into blur and input regions. The
    // blur shrinks with scale * opacity so the glass condenses away with the
    // card instead of lingering as a blurred rectangle.
    readonly property real _eff: Math.max(0, Math.min(1, sc * op))
    readonly property real blurX: x + inset + dragX + cardW * (1 - _eff) / 2
    readonly property real blurY: y + inset + liftY + cardH * (1 - _eff) / 2
    readonly property real blurW: cardW * _eff
    readonly property real blurH: cardH * _eff
    readonly property real blurRadius: host.cardRadius * _eff
    readonly property real inputX: x + inset + dragX
    readonly property real inputY: y + inset
    readonly property real inputW: leaving ? 0 : cardW
    readonly property real inputH: leaving ? 0 : cardH

    // ---- palette (macOS-ish vibrancy) ---------------------------------------
    readonly property bool light: Theme.isLightMode
    readonly property bool glass: host.glass
    readonly property color fillColor: light
        ? Qt.rgba(0.98, 0.98, 0.99, glass ? 0.52 : 0.95)
        : Qt.rgba(0.11, 0.11, 0.13, glass ? 0.42 : 0.93)
    readonly property color textPrimary: light ? Qt.rgba(0, 0, 0, 0.86) : Qt.rgba(1, 1, 1, 0.95)
    readonly property color textSecondary: light ? Qt.rgba(0, 0, 0, 0.52) : Qt.rgba(1, 1, 1, 0.58)
    readonly property color innerStroke: light ? Qt.rgba(1, 1, 1, 0.75) : Qt.rgba(1, 1, 1, 0.16)
    readonly property color outerStroke: light ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(0, 0, 0, 0.45)
    readonly property color sheenTop: light ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(1, 1, 1, 0.10)
    readonly property color controlFill: light ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(1, 1, 1, 0.10)
    readonly property color controlHover: light ? Qt.rgba(0, 0, 0, 0.11) : Qt.rgba(1, 1, 1, 0.18)
    readonly property color controlPress: light ? Qt.rgba(0, 0, 0, 0.16) : Qt.rgba(1, 1, 1, 0.26)

    // ---- lifecycle ----------------------------------------------------------
    Component.onCompleted: {
        host.claimSlot(toast);
        liftY = 56;
        sc = 0.86;
        op = 0;
        enterAnim.start();
        Qt.callLater(() => toast._placed = true);
    }

    Component.onDestruction: {
        if (toast.editing)
            host.editingCount--;
        host.releaseSlot(toast);
    }

    onEditingChanged: host.editingCount += editing ? 1 : -1

    ParallelAnimation {
        id: enterAnim
        // A spring-like rise: overshoots a few pixels, then settles.
        NumberAnimation { target: toast; property: "liftY"; to: 0; duration: 620; easing.type: Easing.OutBack; easing.overshoot: 1.25 }
        NumberAnimation { target: toast; property: "sc"; to: 1; duration: 560; easing.type: Easing.OutBack; easing.overshoot: 1.8 }
        NumberAnimation { target: toast; property: "op"; to: 1; duration: 280; easing.type: Easing.OutCubic }
        onFinished: toast.entered = true
    }

    ParallelAnimation {
        id: exitAnim
        NumberAnimation { target: toast; property: "op"; to: 0; duration: 240; easing.type: Easing.InCubic }
        NumberAnimation { target: toast; property: "sc"; to: 0.9; duration: 260; easing.type: Easing.InCubic }
        NumberAnimation { target: toast; property: "liftY"; to: 18; duration: 260; easing.type: Easing.InCubic }
        onFinished: toast.dismissed(toast.uid)
    }

    ParallelAnimation {
        id: swipeOutAnim
        property real toX: 0
        NumberAnimation { target: toast; property: "dragX"; to: swipeOutAnim.toX; duration: 260; easing.type: Easing.OutCubic }
        NumberAnimation { target: toast; property: "op"; to: 0; duration: 220; easing.type: Easing.OutCubic }
        onFinished: toast.dismissed(toast.uid)
    }

    ParallelAnimation {
        id: snapBackAnim
        NumberAnimation { target: toast; property: "dragX"; to: 0; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
        NumberAnimation { target: toast; property: "op"; to: 1; duration: 200; easing.type: Easing.OutCubic }
    }

    function dismiss() {
        if (toast.leaving)
            return;
        toast.leaving = true;
        enterAnim.stop();
        snapBackAnim.stop();
        exitAnim.start();
    }

    function swipeAway(direction) {
        if (toast.leaving)
            return;
        toast.leaving = true;
        enterAnim.stop();
        snapBackAnim.stop();
        swipeOutAnim.toX = direction * (toast.cardW + 80);
        swipeOutAnim.start();
    }

    HoverHandler {
        id: hover
    }

    Timer {
        id: dismissTimer
        interval: toast.host.dismissMs
        running: toast.entered && !toast.leaving && !hover.hovered && !toast.editing && !swipe.active
        repeat: false
        onTriggered: toast.dismiss()
    }

    // ---- the card -----------------------------------------------------------
    Item {
        id: card
        x: toast.inset
        y: toast.inset
        width: toast.cardW
        height: toast.cardH
        opacity: toast.op

        transform: [
            Scale {
                origin.x: card.width / 2
                origin.y: card.height / 2
                xScale: toast.sc
                yScale: toast.sc
            },
            Translate {
                x: toast.dragX
                y: toast.liftY
            }
        ]

        DragHandler {
            id: swipe
            target: null
            yAxis.enabled: false
            enabled: !toast.leaving && !toast.editing
            onActiveTranslationChanged: {
                if (!active)
                    return;
                toast.dragX = activeTranslation.x;
                toast.op = Math.max(0.2, 1 - Math.abs(activeTranslation.x) / (toast.cardW * 0.9));
            }
            onActiveChanged: {
                if (active) {
                    snapBackAnim.stop();
                    return;
                }
                const v = centroid.velocity.x;
                if (Math.abs(toast.dragX) > 110 || Math.abs(v) > 900)
                    toast.swipeAway((toast.dragX !== 0 ? toast.dragX : v) > 0 ? 1 : -1);
                else
                    snapBackAnim.start();
            }
        }

        // Soft drop shadow, masked out under the card so it never muddies
        // the glass.
        Item {
            id: shadowHost
            readonly property int sp: toast.host.shadowPad - toast.inset
            x: -sp
            y: -sp
            width: card.width + 2 * sp
            height: card.height + 2 * sp

            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskInverted: true
                maskSource: shadowMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }

            RectangularShadow {
                x: shadowHost.sp
                y: shadowHost.sp
                width: card.width
                height: card.height
                radius: toast.host.cardRadius
                offset.y: 10
                blur: 30
                spread: -2
                color: Qt.rgba(0, 0, 0, toast.light ? 0.18 : 0.38)
            }
        }

        Item {
            id: shadowMask
            visible: false
            layer.enabled: true
            width: shadowHost.width
            height: shadowHost.height
            Rectangle {
                x: shadowHost.sp
                y: shadowHost.sp
                width: card.width
                height: card.height
                radius: toast.host.cardRadius
                color: "black"
            }
        }

        // Hairline that separates the glass from busy backgrounds.
        Rectangle {
            anchors.fill: parent
            anchors.margins: -1
            radius: toast.host.cardRadius + 1
            color: "transparent"
            border.width: 1
            border.color: toast.outerStroke
        }

        // Tinted glass body.
        Rectangle {
            anchors.fill: parent
            radius: toast.host.cardRadius
            color: toast.fillColor
        }

        // Specular sheen: bright along the top edge, gone by mid-height.
        Rectangle {
            anchors.fill: parent
            radius: toast.host.cardRadius
            gradient: Gradient {
                GradientStop { position: 0.0; color: toast.sheenTop }
                GradientStop { position: 0.45; color: "transparent" }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }

        // Inner light rim.
        Rectangle {
            anchors.fill: parent
            radius: toast.host.cardRadius
            color: "transparent"
            border.width: 1
            border.color: toast.innerStroke
        }

        // Thumbnail (screenshots) or a glyph (recordings). Click to open.
        ClippingRectangle {
            id: thumb
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 76
            height: 52
            radius: 11
            color: toast.controlFill
            scale: thumbArea.pressed ? 0.96 : (thumbArea.containsMouse ? 1.04 : 1)
            Behavior on scale {
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }

            Image {
                anchors.fill: parent
                visible: toast.kind === "screenshot"
                source: visible ? toast.fileUrl(toast.filePath) : ""
                sourceSize.width: 160
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                smooth: true
                mipmap: true
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity {
                    NumberAnimation { duration: 180 }
                }
            }

            DIcon {
                anchors.centerIn: parent
                visible: toast.kind !== "screenshot"
                name: "videocam"
                size: 26
                color: toast.textPrimary
            }

            Rectangle {
                anchors.fill: parent
                radius: thumb.radius
                color: "transparent"
                border.width: 1
                border.color: toast.innerStroke
            }

            MouseArea {
                id: thumbArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: toast.openFile()
            }
        }

        Row {
            id: actions
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            GlassButton {
                text: "Open"
                onActivated: toast.openFile()
            }

            GlassButton {
                text: "Show in Folder"
                onActivated: Quickshell.execDetached(["xdg-open", toast.dirname(toast.filePath)])
            }
        }

        Column {
            anchors.left: thumb.right
            anchors.leftMargin: 12
            anchors.right: actions.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            StyledText {
                width: parent.width
                text: toast.title
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: toast.textPrimary
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
                maximumLineCount: 1
            }

            StyledText {
                id: nameText
                visible: !toast.editing
                width: parent.width
                text: toast.fileName
                font.pixelSize: 12
                color: nameHover.hovered ? toast.textPrimary : toast.textSecondary
                elide: Text.ElideMiddle
                wrapMode: Text.NoWrap
                maximumLineCount: 1

                HoverHandler {
                    id: nameHover
                    cursorShape: Qt.IBeamCursor
                }

                TapHandler {
                    onTapped: toast.beginEdit()
                }
            }

            TextField {
                id: renameField
                visible: toast.editing
                width: parent.width
                height: 22
                topPadding: 2
                bottomPadding: 2
                leftPadding: 6
                rightPadding: 6
                text: toast.fileName
                font.pixelSize: 12
                color: toast.textPrimary
                selectionColor: Theme.primary
                selectedTextColor: Theme.primaryText
                background: Rectangle {
                    radius: 6
                    color: toast.controlFill
                    border.width: 1
                    border.color: Theme.primary
                }
                onAccepted: toast.commitRename(text)
                Keys.onEscapePressed: toast.cancelEdit()
                onActiveFocusChanged: {
                    if (!activeFocus && toast.editing && !renameProcess.running)
                        toast.cancelEdit();
                }
            }

            StyledText {
                visible: toast.renameError !== ""
                width: parent.width
                text: toast.renameError
                font.pixelSize: 11
                color: Theme.error
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
                maximumLineCount: 1
            }
        }
    }

    // macOS-style close button on the top-left corner, shown on hover.
    Rectangle {
        id: closeButton
        x: toast.inset - 7 + toast.dragX
        y: toast.inset - 7 + toast.liftY
        width: 22
        height: 22
        radius: 11
        color: toast.light ? Qt.rgba(0.96, 0.96, 0.97, 0.96) : Qt.rgba(0.22, 0.22, 0.24, 0.96)
        border.width: 1
        border.color: toast.light ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(1, 1, 1, 0.18)
        opacity: (hover.hovered && !toast.leaving) ? toast.op : 0
        scale: closeArea.pressed ? 0.9 : 1
        visible: opacity > 0
        Behavior on opacity {
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: 120 }
        }

        DIcon {
            anchors.centerIn: parent
            name: "close"
            size: 13
            color: toast.textSecondary
        }

        MouseArea {
            id: closeArea
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: toast.dismiss()
        }
    }

    Process {
        id: renameProcess
        command: ["python3", toast.host.scriptPath, "rename", toast.pendingTarget, toast.pendingName]
        stdout: SplitParser {
            onRead: line => toast.handleRenameLine(line)
        }
    }

    function fileUrl(p) {
        return "file://" + p.split("/").map(encodeURIComponent).join("/");
    }

    function dirname(p) {
        const i = p.lastIndexOf("/");
        return i < 0 ? "." : p.slice(0, i);
    }

    function openFile() {
        Quickshell.execDetached(["xdg-open", toast.filePath]);
    }

    function beginEdit() {
        toast.editing = true;
        renameField.text = toast.fileName;
        renameField.forceActiveFocus();
        // Select the stem only, like Finder, so typing keeps the extension.
        const dot = toast.fileName.lastIndexOf(".");
        renameField.select(0, dot > 0 ? dot : toast.fileName.length);
    }

    function commitRename(newName) {
        newName = newName.trim();
        if (!newName) {
            toast.renameError = "Name is empty";
            return;
        }
        if (newName === toast.fileName) {
            toast.cancelEdit();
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

    component GlassButton: Rectangle {
        id: btn
        property string text: ""
        signal activated

        height: 28
        width: label.implicitWidth + 24
        radius: height / 2
        color: btnArea.pressed ? toast.controlPress : (btnArea.containsMouse ? toast.controlHover : toast.controlFill)
        border.width: 1
        border.color: toast.innerStroke
        scale: btnArea.pressed ? 0.96 : 1

        Behavior on color {
            ColorAnimation { duration: 120 }
        }
        Behavior on scale {
            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
        }

        StyledText {
            id: label
            anchors.centerIn: parent
            text: btn.text
            font.pixelSize: 12
            font.weight: Font.Medium
            color: toast.textPrimary
        }

        MouseArea {
            id: btnArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.activated()
        }
    }
}

// sleekcopy window: a searchable clipboard history with image previews.
// Started once by `sleekcopy daemon`; `sleekcopy` shows and hides it by writing
// to $SLEEKCOPY_RUN/toggle, which this file watches.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets

ShellRoot {
    id: root

    readonly property string bin: Quickshell.env("SLEEKCOPY_BIN") || "sleekcopy"
    readonly property string runDir: Quickshell.env("SLEEKCOPY_RUN") || ""
    readonly property string colorsPath: Quickshell.env("SLEEKCOPY_COLORS") || ""
    readonly property string fontFamily: Quickshell.env("SLEEKCOPY_FONT") || "JetBrainsMono Nerd Font"
    // How solid the window is; lower lets more of Hyprland's blur show through.
    readonly property real cardOpacity: {
        var v = parseFloat(Quickshell.env("SLEEKCOPY_OPACITY") || "")
        return (v >= 0 && v <= 1) ? v : 0.55
    }
    readonly property int cornerRadius: {
        var v = parseInt(Quickshell.env("SLEEKCOPY_RADIUS") || "")
        return v >= 0 ? v : 12
    }

    property bool shown: false
    property bool loaded: false
    property var entries: []
    property string query: ""
    // Last pointer position over the list, so hover only selects when the mouse really moves.
    property point lastPointer: Qt.point(-1, -1)

    // ---------------- colours (matugen) ----------------
    FileView {
        id: colorFile
        path: root.colorsPath
        watchChanges: true
        printErrors: false
        onFileChanged: this.reload()
    }

    readonly property var colors: {
        var c = {
            background: "#1e1e2e", surface: "#1e1e2e", surface_container: "#262637",
            surface_container_high: "#313244", primary: "#89b4fa", on_primary: "#1e1e2e",
            on_surface: "#cdd6f4", on_surface_variant: "#a6adc8", outline: "#6c7086", error: "#f38ba8"
        }
        try {
            var file = JSON.parse(colorFile.text())
            for (var k in file) if (typeof file[k] === "string") c[k] = file[k]
            // Some colour files only have on_background for text.
            if (file.on_surface === undefined && file.on_background !== undefined) c.on_surface = file.on_background
        } catch (e) {}
        return c
    }

    function withAlpha(colorString, a) {
        var c = Qt.darker(colorString, 1.0)
        return Qt.rgba(c.r, c.g, c.b, a)
    }

    // ---------------- show / hide ----------------
    FileView {
        id: trigger
        path: root.runDir !== "" ? root.runDir + "/toggle" : ""
        watchChanges: true
        blockLoading: true
        printErrors: false
        // One write can arrive as two change events, so wait for them to settle.
        onFileChanged: debounce.restart()
    }

    Timer {
        id: debounce
        interval: 40
        onTriggered: {
            trigger.reload()
            var cmd = (trigger.text() || "").trim().split(" ")[0]
            if (cmd === "show") root.show()
            else if (cmd === "hide") root.hide()
            else if (root.shown) root.hide()
            else root.show()
        }
    }

    function show() {
        query = ""
        search.text = ""
        list.currentIndex = 0
        shown = true
        refresh()
        search.forceActiveFocus()
    }

    function hide() {
        shown = false
    }

    // ---------------- history ----------------
    Process {
        id: listProc
        command: [root.bin, "entries"]
        stdout: StdioCollector {
            onStreamFinished: root.parse(this.text)
        }
    }

    function refresh() {
        if (!listProc.running) listProc.running = true
    }

    function parse(text) {
        var out = []
        var lines = text.split("\n")
        for (var i = 0; i < lines.length; i++) {
            var p = lines[i].split("\t")
            if (p.length < 3) continue
            if (p[0] === "image" && p.length >= 4) {
                out.push({ kind: "image", id: p[1], path: p[2], info: p.slice(3).join("\t") })
            } else if (p[0] === "text") {
                out.push({ kind: "text", id: p[1], preview: p.slice(2).join("\t") })
            }
        }
        entries = out
        loaded = true
        if (list.currentIndex >= filtered.length) list.currentIndex = Math.max(0, filtered.length - 1)
    }

    readonly property var filtered: {
        var q = query.trim().toLowerCase()
        if (q === "") return entries
        return entries.filter(function (e) {
            var hay = e.kind === "image" ? ("image picture screenshot " + e.info) : e.preview
            return hay.toLowerCase().indexOf(q) !== -1
        })
    }

    function copyEntry(entry) {
        if (!entry) return
        Quickshell.execDetached([root.bin, "copy", entry.id])
        hide()
    }

    function deleteEntry(entry) {
        if (!entry) return
        Quickshell.execDetached([root.bin, "delete", entry.id])
        var idx = list.currentIndex
        entries = entries.filter(function (e) { return e.id !== entry.id })
        list.currentIndex = Math.min(idx, filtered.length - 1)
    }

    // ---------------- window ----------------
    PanelWindow {
        id: win
        visible: root.shown
        screen: {
            var name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
            var screens = Quickshell.screens
            for (var i = 0; i < screens.length; i++) if (screens[i].name === name) return screens[i]
            return screens.length > 0 ? screens[0] : null
        }
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "sleekcopy"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        onVisibleChanged: if (visible) search.forceActiveFocus()

        // Click anywhere outside the card to close.
        MouseArea {
            anchors.fill: parent
            onClicked: root.hide()
        }

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: Math.min(680, parent.width - 80)
            height: Math.min(640, parent.height - 120)
            radius: root.cornerRadius
            color: root.withAlpha(root.colors.background, root.cardOpacity)
            border.width: 2
            border.color: root.colors.primary

            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.96
            Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutQuad } }
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutQuad } }

            // Swallow clicks so they don't reach the close area behind.
            MouseArea { anchors.fill: parent }

            // Search box
            Rectangle {
                id: searchBox
                anchors { top: parent.top; left: parent.left; right: parent.right; margins: 14 }
                height: 44
                radius: Math.max(0, root.cornerRadius - 4)
                color: root.withAlpha(root.colors.surface_container_high, 0.45)
                border.width: 1
                border.color: root.withAlpha(root.colors.primary, search.activeFocus ? 0.45 : 0.2)

                Text {
                    id: searchIcon
                    anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                    text: ""
                    font.family: root.fontFamily
                    font.pixelSize: 15
                    color: root.colors.on_surface_variant
                }

                TextInput {
                    id: search
                    anchors {
                        left: searchIcon.right; leftMargin: 12
                        right: count.left; rightMargin: 10
                        verticalCenter: parent.verticalCenter
                    }
                    font.family: root.fontFamily
                    font.pixelSize: 15
                    color: root.colors.on_surface
                    selectionColor: root.colors.primary
                    selectedTextColor: root.colors.on_primary
                    clip: true
                    focus: true
                    onTextChanged: {
                        root.query = text
                        list.currentIndex = 0
                    }

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: "Search clipboard"
                        font: search.font
                        color: root.colors.on_surface_variant
                        visible: search.text === ""
                    }

                    Keys.onPressed: (event) => {
                        var shift = event.modifiers & Qt.ShiftModifier
                        if (event.key === Qt.Key_Escape) {
                            root.hide()
                        } else if (event.key === Qt.Key_Down || (event.key === Qt.Key_Tab && !shift)) {
                            list.incrementCurrentIndex()
                        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
                            list.decrementCurrentIndex()
                        } else if (event.key === Qt.Key_PageDown) {
                            list.currentIndex = Math.min(list.count - 1, list.currentIndex + 6)
                        } else if (event.key === Qt.Key_PageUp) {
                            list.currentIndex = Math.max(0, list.currentIndex - 6)
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            root.copyEntry(root.filtered[list.currentIndex])
                        } else if (event.key === Qt.Key_Delete && (shift || search.text === "")) {
                            root.deleteEntry(root.filtered[list.currentIndex])
                        } else {
                            return
                        }
                        event.accepted = true
                    }
                }

                Text {
                    id: count
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    text: root.filtered.length + (root.query !== "" ? " / " + root.entries.length : "")
                    font.family: root.fontFamily
                    font.pixelSize: 12
                    color: root.colors.on_surface_variant
                }
            }

            ListView {
                id: list
                anchors {
                    top: searchBox.bottom; topMargin: 10
                    left: parent.left; right: parent.right
                    bottom: footer.top; bottomMargin: 6
                    leftMargin: 10; rightMargin: 10
                }
                clip: true
                spacing: 4
                model: root.filtered
                currentIndex: 0
                highlightMoveDuration: 120
                highlightMoveVelocity: -1
                highlightFollowsCurrentItem: true
                // Scroll early, keeping a row of context above and below the selection.
                highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: 60
                preferredHighlightEnd: height - 60
                // Build rows ahead of time so the list knows their sizes before it scrolls to them.
                cacheBuffer: 1500
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: false

                highlight: Rectangle {
                    radius: Math.max(0, root.cornerRadius - 4)
                    color: root.withAlpha(root.colors.primary, 0.16)
                    border.width: 1
                    border.color: root.withAlpha(root.colors.primary, 0.5)
                }

                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool isImage: modelData.kind === "image"

                    width: ListView.view.width
                    // Fixed heights keep scrolling steady.
                    height: isImage ? 116 : 62

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        // Keyboard scrolling moves rows under a resting pointer; only follow
                        // the pointer when it actually moves.
                        onPositionChanged: (mouse) => {
                            var g = mapToGlobal(mouse.x, mouse.y)
                            if (g.x !== root.lastPointer.x || g.y !== root.lastPointer.y) {
                                root.lastPointer = g
                                list.currentIndex = row.index
                            }
                        }
                        onClicked: (mouse) => {
                            if (mouse.button === Qt.MiddleButton) root.deleteEntry(row.modelData)
                            else root.copyEntry(row.modelData)
                        }
                    }

                    // Image entry: thumbnail + details
                    ClippingRectangle {
                        id: thumb
                        visible: row.isImage
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        width: 172
                        height: 98
                        radius: Math.max(0, root.cornerRadius - 6)
                        color: root.withAlpha(root.colors.surface_container_high, 0.4)

                        Image {
                            anchors.fill: parent
                            source: row.isImage ? "file://" + row.modelData.path : ""
                            sourceSize.width: 344
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            smooth: true
                        }
                    }

                    Column {
                        visible: row.isImage
                        anchors {
                            left: thumb.right; leftMargin: 14
                            right: parent.right; rightMargin: 12
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 4

                        Text {
                            text: "  Image"
                            font.family: root.fontFamily
                            font.pixelSize: 14
                            font.bold: true
                            color: root.colors.on_surface
                        }
                        Text {
                            width: parent.width
                            text: row.isImage ? row.modelData.info : ""
                            font.family: root.fontFamily
                            font.pixelSize: 12
                            elide: Text.ElideRight
                            color: root.colors.on_surface_variant
                        }
                    }

                    // Text entry
                    Text {
                        id: textIcon
                        visible: !row.isImage
                        anchors { left: parent.left; leftMargin: 14; top: parent.top; topMargin: 15 }
                        text: /^https?:\/\//.test(row.modelData.preview || "") ? "" : ""
                        font.family: root.fontFamily
                        font.pixelSize: 13
                        color: root.colors.primary
                    }

                    Text {
                        id: textBody
                        visible: !row.isImage
                        anchors {
                            left: textIcon.right; leftMargin: 12
                            right: parent.right; rightMargin: 14
                            verticalCenter: parent.verticalCenter
                        }
                        text: row.isImage ? "" : row.modelData.preview
                        textFormat: Text.PlainText
                        font.family: root.fontFamily
                        font.pixelSize: 13
                        wrapMode: Text.WrapAnywhere
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        color: root.colors.on_surface
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: list.count === 0 && root.loaded
                    text: root.query !== "" ? "No matches" : "Your clipboard history is empty"
                    font.family: root.fontFamily
                    font.pixelSize: 14
                    color: root.colors.on_surface_variant
                }
            }

            Text {
                id: footer
                anchors { bottom: parent.bottom; bottomMargin: 12; horizontalCenter: parent.horizontalCenter }
                text: "↵ copy    ↑↓ move    Shift+Del remove    Esc close"
                font.family: root.fontFamily
                font.pixelSize: 11
                color: root.colors.on_surface_variant
            }
        }
    }
}

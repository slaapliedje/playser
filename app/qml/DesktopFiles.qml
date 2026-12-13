// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kirigami.delegates as KD
import Playser

// Videos, disc folders and disc images in the desktop interface (Game
// Mode's FilesScreen): the same places, folders as a list.
Kirigami.ScrollablePage {
    id: root

    // a video, or a disc folder or image once read, as a drive
    signal playRequested(var drive)

    property string path: ""
    property var trail: []
    property var rows: []
    property string opening: ""
    property string message: ""

    title: path === "" ? "Files" : path.split("/").pop()

    function show(p) {
        path = p
        opening = ""
        message = ""
        rows = p === "" ? files.places().map(e => Object.assign({ type: "place" }, e)) : files.list(p)
    }
    function enter(r) {
        trail = trail.concat([path])
        show(r.path)
    }
    function back() {
        if (!trail.length)
            return
        const p = trail[trail.length - 1]
        trail = trail.slice(0, -1)
        show(p)
    }
    // back from playing: refreshed (resume points)
    function refresh() {
        show(path)
    }
    Component.onCompleted: show("")

    function activate(r) {
        if (opening !== "")
            return
        if (r.type === "place" || r.type === "folder") {
            enter(r)
        } else if (r.type === "video") {
            root.playRequested(files.video(r.path))
        } else {
            message = ""
            opening = r.path
            files.openDisc(r.path)
        }
    }

    MediaFiles {
        id: files
        onOpened: (p, drive) => {
            if (p !== root.opening)
                return
            root.opening = ""
            root.playRequested(drive)
        }
        onOpenFailed: p => {
            if (p !== root.opening)
                return
            root.opening = ""
            root.message = "That isn't a DVD or Blu-ray Playser can read"
        }
    }

    actions: [
        Kirigami.Action {
            icon.name: "go-up"
            text: "Back"
            enabled: root.trail.length > 0
            shortcut: "Backspace"
            onTriggered: root.back()
        }
    ]

    function sizeText(bytes) {
        if (!(bytes > 0))
            return ""
        const gb = bytes / 1e9
        return gb >= 1 ? gb.toFixed(1) + " GB" : Math.max(1, Math.round(bytes / 1e6)) + " MB"
    }
    function detailOf(r) {
        if (r.path === opening)
            return "Reading…"
        if (r.type === "video") {
            const resume = Resume.get("file:" + r.path)
            return resume ? "Resume at " + Theme.formatTime(resume.position) : sizeText(r.size)
        }
        return ({ "dvd": "DVD", "bluray": "Blu-ray", "image": "Disc image" })[r.type] || ""
    }
    function iconOf(r) {
        return ({ "place": "folder-videos", "folder": "folder", "video": "video-x-generic",
                  "dvd": "media-optical-dvd", "bluray": "media-optical-blu-ray",
                  "image": "application-x-cd-image" })[r.type] || "unknown"
    }

    header: Kirigami.InlineMessage {
        visible: root.message !== ""
        type: Kirigami.MessageType.Error
        text: root.message
        position: Kirigami.InlineMessage.Position.Header
    }

    ListView {
        model: root.rows
        delegate: KD.SubtitleDelegate {
            required property var modelData
            width: ListView.view.width
            text: modelData.name
            subtitle: root.detailOf(modelData)
            icon.name: root.iconOf(modelData)
            onClicked: root.activate(modelData)
        }
        Kirigami.PlaceholderMessage {
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.gridUnit * 4
            visible: parent.count === 0
            icon.name: "folder-videos"
            text: root.path === "" ? "No places to look in" : "No videos or discs here"
        }
    }
}

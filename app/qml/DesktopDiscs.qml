// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import Playser

// The desktop interface's first page: the drives and their discs.
Kirigami.ScrollablePage {
    id: root

    required property Session session
    readonly property var drives: session.discs.drives

    title: "Discs"

    actions: [
        Kirigami.Action {
            icon.name: "view-refresh"
            text: "Refresh"
            onTriggered: root.session.discs.refresh()
        }
    ]

    function kindLabel(drive) {
        const disc = drive.disc || {}
        if (disc.format === "UHD")
            return "4K UHD"
        if (disc.stereo)
            return root.session.mpv.stereoDisplay ? "Blu-ray 3D" : "Blu-ray 3D, plays in 2D"
        return ({ "bluray": "Blu-ray", "dvd": "DVD", "cd": "CD", "none": "No disc", "unknown": "Disc" })[drive.kind]
               || drive.kind
    }

    Connections {
        target: root.session.discs
        function onEjectFailed(device, message) {
            root.ejectMessage = "The drive at " + device + " wouldn't open: " + message
        }
    }
    property string ejectMessage: ""
    header: Kirigami.InlineMessage {
        visible: root.ejectMessage !== ""
        type: Kirigami.MessageType.Error
        text: root.ejectMessage
        showCloseButton: true
        position: Kirigami.InlineMessage.Position.Header
        onVisibleChanged: if (!visible) root.ejectMessage = ""
    }

    Kirigami.CardsLayout {
        id: cards
        maximumColumns: 3

        Repeater {
            model: root.drives
            delegate: Kirigami.Card {
                id: card
                required property var modelData
                readonly property var drive: modelData
                readonly property var disc: drive.disc || ({})
                readonly property bool uhdUnsupported: disc.format === "UHD"
                    && (root.session.system.uhdDrives[drive.device] || {}).state === "no"

                banner.source: drive.hasMedia && disc.art ? "file://" + encodeURI(disc.art) : ""
                banner.title: !drive.hasMedia ? "Insert a disc"
                    : disc.title || Theme.titleFromLabel(drive.label) || "Untitled disc"
                banner.titleLevel: 2
                banner.titleWrapMode: Text.Wrap

                contentItem: ColumnLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.Label {
                        Layout.fillWidth: true
                        visible: !!card.drive.hasMedia
                        text: card.drive.identifying ? "Identifying…"
                            : [root.kindLabel(card.drive),
                               card.disc.year && !String(card.disc.release).includes(card.disc.year) ? card.disc.year : "",
                               card.disc.release || ""].filter(x => x).join("  ·  ")
                        wrapMode: Text.Wrap
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        text: card.drive.model + "  ·  " + card.drive.device
                        color: Kirigami.Theme.disabledTextColor
                        elide: Text.ElideRight
                    }
                    Kirigami.InlineMessage {
                        Layout.fillWidth: true
                        visible: card.uhdUnsupported
                        type: Kirigami.MessageType.Warning
                        text: "This drive can't read 4K UHD discs. Setup explains which drives can."
                    }
                }

                actions: [
                    Kirigami.Action {
                        icon.name: "media-playback-start"
                        text: "Play"
                        enabled: !!card.drive.url
                        onTriggered: root.session.start(card.drive)
                    },
                    Kirigami.Action {
                        icon.name: "media-eject"
                        text: "Eject"
                        onTriggered: {
                            root.session.system.stopUhdChecks() // MakeMKV may be reading it
                            root.session.discs.eject(card.drive)
                        }
                    }
                ]
            }
        }
    }

    Kirigami.PlaceholderMessage {
        parent: root
        anchors.centerIn: parent
        width: parent.width - Kirigami.Units.gridUnit * 4
        visible: root.drives.length === 0
        icon.name: "media-optical"
        text: root.session.discs.available ? "No disc drive found" : "Can't reach udisks2"
        explanation: "Videos, disc folders and disc images play from Files."
    }
}

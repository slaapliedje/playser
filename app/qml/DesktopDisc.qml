// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kirigami.delegates as KD
import Playser
import "DiscRows.js" as DiscRows

// A disc's page in the desktop interface (Game Mode's DiscScreen): resume,
// play, its menu, episodes, extras.
Kirigami.ScrollablePage {
    id: root

    required property var drive
    property bool showingExtras: false
    readonly property var disc: drive && drive.disc ? drive.disc : ({})
    property var resume: Resume.get(drive.contentHash || drive.label)
    readonly property var rows: DiscRows.rows(drive, resume, showingExtras, Theme.formatTime)

    signal playRequested(int index, real start)
    signal urlRequested(string url, real start)
    signal extraRequested(var extra)
    signal menuRequested()

    title: showingExtras ? "Extras" : (disc.title || Theme.titleFromLabel(drive.label) || "Disc")

    // back from playing: the resume point may have moved
    function refresh() {
        resume = Resume.get(drive.contentHash || drive.label)
    }

    actions: [
        Kirigami.Action {
            visible: root.showingExtras
            icon.name: "go-previous"
            text: "Back to the disc"
            onTriggered: root.showingExtras = false
        }
    ]

    function activate(r) {
        if (r.extras)
            showingExtras = true
        else if (r.menu)
            menuRequested()
        else if (r.url)
            urlRequested(r.url, r.start)
        else if (r.extra)
            extraRequested(r.extra)
        else
            playRequested(r.index, r.start)
    }

    ListView {
        id: list
        model: root.rows
        header: RowLayout {
            width: ListView.view.width
            spacing: Kirigami.Units.largeSpacing
            visible: !root.showingExtras
            height: visible ? implicitHeight + Kirigami.Units.largeSpacing : 0
            Image {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 8
                Layout.preferredHeight: Kirigami.Units.gridUnit * 12
                Layout.margins: Kirigami.Units.largeSpacing
                visible: !!root.disc.art
                source: root.disc.art ? "file://" + encodeURI(root.disc.art) : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: Kirigami.Units.largeSpacing
                Kirigami.Heading {
                    Layout.fillWidth: true
                    text: root.disc.title || Theme.titleFromLabel(root.drive.label) || "Disc"
                    wrapMode: Text.Wrap
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    text: [root.disc.year, root.disc.release].filter(x => x).join("  ·  ")
                    color: Kirigami.Theme.disabledTextColor
                    wrapMode: Text.Wrap
                }
            }
        }
        delegate: KD.SubtitleDelegate {
            required property var modelData
            required property int index
            width: ListView.view.width
            text: modelData.label
            subtitle: modelData.detail || ""
            icon.name: modelData.menu ? "view-list-details" : modelData.extras ? "folder-videos"
                : modelData.label === "Resume" ? "media-playback-start" : ""
            highlighted: !!modelData.watching
            onClicked: root.activate(modelData)
        }
    }
}

// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import Playser

// Root of the desktop interface (outside Game Mode): a normal KDE window
// with a sidebar. Playing fills the window with the video (MpvVideoItem)
// and Game Mode's player controls over it; F or a double click goes
// fullscreen.
Kirigami.ApplicationWindow {
    id: root

    required property Mpv mpv
    required property Gamepad gamepad

    title: player.active && player.displayTitle ? player.displayTitle + " — Playser" : "Playser"
    width: 1280
    height: 800
    minimumWidth: 640
    minimumHeight: 420

    // the app is quitting: stop playback, which saves the resume point
    function shutdown() {
        if (player.active)
            player.close()
    }
    // --play, --play-menu, --play-playlists (testing)
    function playUrl(url) { session.playUrl(url) }
    function playMenu(path) { session.playMenu(path) }
    function playPlaylists(arg) { session.playPlaylists(arg) }

    // the player's controls, scaled from their 1080p design size
    Binding { target: Theme; property: "scale"; value: Math.min(root.width / 1920, root.height / 1080) }
    Binding { target: Theme; property: "buttonStyle"; value: root.gamepad.style }

    Session {
        id: session
        mpv: root.mpv
        player: player
        onSetupNeeded: root.showSection("setup")
        onDiscPageNeeded: drive => {
            root.pageStack.pop(root.pageStack.items[0])
            root.pageStack.push(discPage, { drive: drive })
        }
    }

    // for the pages, whose own `session` would hide the id
    readonly property Session appSession: session

    Component.onCompleted: {
        showSection(session.setupWanted() ? "setup" : "discs")
    }

    property string section: ""
    function showSection(name) {
        if (player.active)
            player.close()
        section = name
        pageStack.clear()
        pageStack.push(name === "files" ? filesPage : name === "setup" ? setupPage : discsPage)
    }

    globalDrawer: Kirigami.GlobalDrawer {
        title: "Playser"
        titleIcon: "io.github.slaapliedje.Playser"
        modal: false
        collapsible: true
        actions: [
            Kirigami.Action {
                icon.name: "media-optical"
                text: "Discs"
                checkable: true
                checked: root.section === "discs"
                onTriggered: root.showSection("discs")
            },
            Kirigami.Action {
                icon.name: "folder-videos"
                text: "Files"
                checkable: true
                checked: root.section === "files"
                onTriggered: root.showSection("files")
            },
            Kirigami.Action {
                icon.name: "configure"
                text: "Setup"
                checkable: true
                checked: root.section === "setup"
                onTriggered: root.showSection("setup")
            }
        ]
    }

    Component {
        id: discsPage
        DesktopDiscs { session: root.appSession }
    }
    Component {
        id: filesPage
        DesktopFiles {
            onPlayRequested: drive => session.start(drive)
        }
    }
    Component {
        id: setupPage
        DesktopSetup { session: root.appSession }
    }
    Component {
        id: discPage
        DesktopDisc {
            id: page
            onPlayRequested: (index, start) => {
                const episodes = page.disc.episodes || []
                player.play(page.drive, episodes.length > 1
                    ? episodes.map(e => ({ url: e.url, title: e.title })) : null, index, start)
            }
            // watching an extra leaves the film's resume point alone
            onUrlRequested: (url, start) => player.play(page.drive, [{ url: url, title: "" }], 0, start)
            onMenuRequested: session.openMenus(page.drive)
            onExtraRequested: extra =>
                player.play(page.drive, [{ url: extra.url, title: extra.title, extra: true }], 0, 0)
        }
    }

    function toggleFullScreen() {
        root.visibility = root.visibility === Window.FullScreen ? Window.Windowed : Window.FullScreen
    }

    // the video and its controls, over everything while playing
    Rectangle {
        id: playerLayer
        // above the sidebar (a drawer, in the overlay layer)
        parent: QQC2.Overlay.overlay
        anchors.fill: parent
        z: 1000
        visible: player.active
        color: "black"

        MpvVideoItem {
            anchors.fill: parent
            mpv: root.mpv
        }

        PlayerScreen {
            id: player
            anchors.fill: parent
            mpv: root.mpv
            nav: session.nav
            onActiveChanged: if (active) forceActiveFocus()
            onClosed: {
                if (root.visibility === Window.FullScreen)
                    root.visibility = Window.Windowed
                const page = root.pageStack.currentItem
                if (page && page.refresh)
                    page.refresh()
            }
            Keys.priority: Keys.BeforeItem
            Keys.onPressed: event => {
                if (event.key === Qt.Key_F || event.key === Qt.Key_F11) {
                    root.toggleFullScreen()
                    event.accepted = true
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: hideCursor.running || !containsMouse ? Qt.ArrowCursor : Qt.BlankCursor
            onPositionChanged: {
                player.showOsd()
                hideCursor.restart()
            }
            onClicked: player.showOsd()
            onDoubleClicked: root.toggleFullScreen()
            Timer { id: hideCursor; interval: 3000 }
        }
    }
}

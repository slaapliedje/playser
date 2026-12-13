// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Playser

// Root of the UI. It is rendered off-screen and composited by mpv over the
// video (UiRenderer), so transparent areas show the video underneath.
FocusScope {
    id: root

    required property Mpv mpv
    required property Gamepad gamepad

    // the app is quitting: stop playback, which saves the resume point
    function shutdown() {
        if (player.active)
            player.close()
    }

    // --play, --play-menu, --play-playlists (testing)
    function playUrl(url) {
        setup.visible = false
        session.playUrl(url)
    }
    function playMenu(path) {
        setup.visible = false
        session.playMenu(path)
    }
    function playPlaylists(arg) {
        setup.visible = false
        session.playPlaylists(arg)
    }

    // scale the 10-foot UI from a 1080p design size
    Binding { target: Theme; property: "scale"; value: Math.min(root.width / 1920, root.height / 1080) }
    Binding { target: Theme; property: "buttonStyle"; value: root.gamepad.style }

    Session {
        id: session
        mpv: root.mpv
        player: player
        onSetupNeeded: root.showSetup()
        onDiscPageNeeded: drive => discScreen.open(drive)
    }
    readonly property DiscMonitor discs: session.discs
    readonly property MediaServer plex: session.plex
    readonly property MediaServer jellyfin: session.jellyfin
    readonly property SystemCheck system: session.system

    // 3D glasses in 3D (side-by-side) mode and a 3D disc in: a 3D logo,
    // standing out of the screen
    readonly property bool stereoDiscIn: root.discs.drives.some(d => d.hasMedia && d.disc && d.disc.stereo)
    StereoBadge { mpv: root.mpv; shown: home.visible && root.mpv.sideBySide && root.stereoDiscIn }
    Connections {
        target: root.discs
        function onDrivesChanged() {
            if (discScreen.visible && session.discGone(discScreen.drive))
                discScreen.close()
        }
    }

    function showSetup() {
        setup.open()
    }

    Component.onCompleted: {
        if (session.setupWanted())
            showSetup()
    }

    Rectangle {
        anchors.fill: parent
        visible: !player.active
        color: Theme.background
    }

    HomeScreen {
        id: home
        anchors.fill: parent
        visible: !player.active
        monitor: root.discs
        check: root.system
        plex: root.plex
        jellyfin: root.jellyfin
        stereoDisplay: root.mpv.stereoDisplay
        focus: !player.active
        onSetupRequested: root.showSetup()
        onFilesRequested: filesScreen.open()
        onLibraryRequested: server => (server === root.plex ? plexScreen : jellyfinScreen).open()
        onPlayRequested: drive => {
            root.returnTo = null
            session.start(drive)
        }
    }

    // played from the file browser or a library: back there afterwards
    property Item returnTo: null
    function backFromPlaying() {
        if (returnTo)
            returnTo.reopen()
        else
            home.forceActiveFocus()
    }

    FilesScreen {
        id: filesScreen
        anchors.fill: parent
        onPlayRequested: drive => {
            visible = false
            root.returnTo = filesScreen
            session.start(drive)
        }
        onClosed: home.forceActiveFocus()
    }

    LibraryScreen {
        id: plexScreen
        anchors.fill: parent
        server: root.plex
        onPlayRequested: (drive, queue, start) => {
            visible = false
            root.returnTo = plexScreen
            player.play(drive, queue, 0, start)
        }
        onClosed: home.forceActiveFocus()
    }

    LibraryScreen {
        id: jellyfinScreen
        anchors.fill: parent
        server: root.jellyfin
        signIn: Component {
            JellyfinSignIn {
                server: root.jellyfin
                onCancelled: jellyfinScreen.close()
            }
        }
        onPlayRequested: (drive, queue, start) => {
            visible = false
            root.returnTo = jellyfinScreen
            player.play(drive, queue, 0, start)
        }
        onClosed: home.forceActiveFocus()
    }

    DiscScreen {
        id: discScreen
        anchors.fill: parent
        stereoDisplay: root.mpv.stereoDisplay
        onPlayRequested: (index, start) => {
            const d = drive
            const episodes = d.disc && d.disc.episodes ? d.disc.episodes : []
            visible = false
            player.play(d, episodes.length > 1
                ? episodes.map(e => ({ url: e.url, title: e.title }))
                : null, index, start)
        }
        // watching an extra leaves the film's resume point alone, and
        // returns here
        onUrlRequested: (url, start) => {
            visible = false
            player.play(drive, [{ url: url, title: "" }], 0, start)
        }
        onMenuRequested: {
            visible = false
            session.openMenus(drive)
        }
        onExtraRequested: extra => {
            visible = false
            player.play(drive, [{ url: extra.url, title: extra.title, extra: true }], 0, 0)
        }
        onClosed: root.backFromPlaying()
    }

    SetupScreen {
        id: setup
        anchors.fill: parent
        check: root.system
        passthrough: session.settings.passthrough
        discMenus: session.settings.discMenus
        onDiscMenusToggled: session.settings.discMenus = !session.settings.discMenus
        onPassthroughToggled: session.togglePassthrough()
        onDone: {
            session.settings.setupSeen = true
            home.forceActiveFocus()
        }
    }

    PlayerScreen {
        id: player
        anchors.fill: parent
        mpv: root.mpv
        nav: session.nav
        onClosed: wasExtra => {
            if (wasExtra)
                discScreen.reopen()
            else
                root.backFromPlaying()
        }
    }
}

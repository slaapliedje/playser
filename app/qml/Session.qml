// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtCore
import Playser

// What both interfaces (Game Mode's Main, the desktop's DesktopMain) share
// below their screens: drives, media servers, settings, starting a disc or
// its menus, media-server reporting, sleep. The interface gives it its
// PlayerScreen and answers setupNeeded() and discPageNeeded().
Item {
    id: root

    required property Mpv mpv
    required property PlayerScreen player

    readonly property alias discs: discs
    readonly property alias plex: plex
    readonly property alias jellyfin: jellyfin
    readonly property alias nav: nav
    readonly property alias system: system
    readonly property alias settings: settings

    // Blu-ray playback is missing something (Setup explains what)
    signal setupNeeded()
    // a disc, file or folder with a choice to make (episodes, extras, a
    // resume point, or menus while disc menus are off)
    signal discPageNeeded(var drive)

    // --play: a file or URL without going through a drive
    function playUrl(url) {
        player.play({ url: url, label: url.split("/").pop() })
    }

    // --play-menu: a disc, image or folder through its menus
    function playMenu(path) {
        system.stopUhdChecks() // MakeMKV needs the drive to itself, as for Play
        player.playMenu({ device: path, label: path.split("/").pop() })
    }

    // --play-playlists: a Blu-ray's playlists as episodes ("/dev/sr0:12,10")
    function playPlaylists(arg) {
        system.stopUhdChecks()
        const i = arg.lastIndexOf(":")
        const path = arg.slice(0, i)
        player.play({ device: path, kind: "bluray", label: path.split("/").pop() },
                    arg.slice(i + 1).split(",").map(n => ({ url: "bd://mpls/" + n, title: "Playlist " + n })))
    }

    DiscMonitor { id: discs }
    // signed in before: find the servers now, so the libraries open at once
    PlexClient {
        id: plex
        Component.onCompleted: if (signedIn) start()
    }
    JellyfinClient {
        id: jellyfin
        Component.onCompleted: if (signedIn) start()
    }
    function libraryServer(name) {
        return name === "plex" ? plex : name === "jellyfin" ? jellyfin : null
    }

    // A disc through its menus. A Blu-ray's are opened from its mount
    // (DiscMonitor.ensureMounted); if it won't mount, the film plays.
    property var menuDrive: null
    function openMenus(drive) {
        // a folder or image needs no mounting
        if (drive.kind !== "bluray" || drive.file) {
            player.playMenu(drive)
            return
        }
        menuDrive = drive
        discs.ensureMounted(drive)
    }
    Connections {
        target: discs
        function onMounted(device, mountPoint) {
            const d = root.menuDrive
            if (!d || d.device !== device)
                return
            root.menuDrive = null
            root.player.playMenu(d, mountPoint)
        }
        function onMountFailed(device) {
            const d = root.menuDrive
            if (!d || d.device !== device)
                return
            root.menuDrive = null
            root.player.play(d)
        }
    }
    DiscNav { id: nav; mpv: root.mpv }
    SystemCheck { id: system }
    // the disc d was taken out of its drive (swapping discs takes it out
    // first)
    function discGone(d) {
        if (!d || !d.device)
            return false
        const now = discs.drives.find(x => x.device === d.device)
        return !!now && !now.hasMedia // not found: an image or folder
    }
    Connections {
        target: discs
        function onDrivesChanged() {
            // ejected while open: back home, letting go of the drive for
            // the next disc
            if (root.player.active && !root.player.waking && root.discGone(root.player.drive))
                root.player.close(true)
            if (root.discGone(root.menuDrive))
                root.menuDrive = null
            // a newly inserted disc lets MakeMKV say whether the drive reads 4K UHD
            if (!root.player.active)
                system.checkUhdDrives()
        }
    }
    Settings {
        id: settings
        property bool setupSeen: false
        // send Dolby/DTS to the receiver undecoded (setup screen)
        property bool passthrough: false
        // DVDs start with their own menus (setup screen)
        property bool discMenus: true
        // Steam's Do Not Disturb while something plays (setup screen)
        property bool steamQuiet: true
    }

    // codecs sent undecoded when on; one the receiver can't take fails to
    // open and Mpv's audio watchdog falls back to decoding
    Binding { target: root.mpv; property: "passthrough"; value: settings.passthrough ? "ac3,eac3,dts-hd,truehd" : "" }

    function togglePassthrough() {
        settings.passthrough = !settings.passthrough
        system.setPassthroughRule(settings.passthrough)
    }

    // first run, or something Blu-ray playback needs went missing
    function setupWanted() {
        return !settings.setupSeen || (system.opticalDrives > 0 && !system.ready)
    }

    // a disc, or a video, disc folder or image from the file browser
    // (drive.file): its page if there's a choice to make, else play it
    function start(drive) {
        if (!drive.file)
            system.stopUhdChecks() // MakeMKV needs the drive to itself
        // a Blu-ray can't play without MakeMKV, nor a 4K disc without a
        // drive it can read them with: say why instead of failing (a
        // folder or image may be decrypted already: let it try)
        if (drive.kind === "bluray" && !drive.file) {
            system.refresh()
            const uhd = system.uhdDrives[drive.device] || {}
            if (!system.ready || (drive.disc && drive.disc.format === "UHD" && uhd.state === "no")) {
                root.setupNeeded()
                return
            }
        }
        const episodes = drive.disc && drive.disc.episodes ? drive.disc.episodes : []
        const extras = drive.disc && drive.disc.extras ? drive.disc.extras : []
        const resume = Resume.get(drive.contentHash || drive.label)
        // with disc menus off, the disc's page still offers its menu
        const menus = drive.kind === "dvd" || drive.kind === "bluray"
        if (episodes.length > 1 || extras.length || resume || (menus && !settings.discMenus))
            root.discPageNeeded(drive)
        else if (menus && settings.discMenus)
            root.openMenus(drive) // a disc starts with its own menus
        else
            player.play(drive)
    }

    // going to sleep mid-film: paused, its place kept (and told to the
    // media server), and opened there again on waking
    SleepWatcher {
        onSleeping: {
            root.player.sleep()
            const p = root.player
            const server = p.active && p.drive ? root.libraryServer(p.drive.library) : null
            if (server && !p.opening && p.entry.itemId)
                server.report(p.entry.itemId, "paused", root.mpv.position, root.mpv.duration)
        }
        onWoke: root.player.wake()
    }

    // Steam's Game Mode screensaver (or the desktop's) would otherwise cover
    // the film
    ScreenSaverInhibitor { inhibited: root.player.active && !root.mpv.paused }
    SteamQuiet { quiet: settings.steamQuiet && root.player.active }

    // the server's "continue watching" and watched marks follow what plays
    // here
    Timer {
        readonly property MediaServer server: root.player.active && root.player.drive
                                              ? root.libraryServer(root.player.drive.library) : null
        interval: 10000
        repeat: true
        running: !!server && !root.player.opening
        onTriggered: server.report(root.player.entry.itemId, root.mpv.paused ? "paused" : "playing",
                                   root.mpv.position, root.mpv.duration)
    }
    Connections {
        target: root.player
        function onEntryStopped(entry, position, duration, ended) {
            const server = root.libraryServer(root.player.drive.library)
            if (!server || !entry.itemId)
                return
            server.report(entry.itemId, "stopped", position, duration)
            if (ended || position > duration * 0.9)
                server.scrobble(entry.itemId)
        }
    }
}

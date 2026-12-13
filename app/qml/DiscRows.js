// SPDX-License-Identifier: GPL-3.0-or-later
.pragma library

// The choices on a disc's page (Game Mode's DiscScreen, the desktop's
// DesktopDisc): resume, play, disc menu, extras, episodes; or the extras.
// formatTime: Theme.formatTime.

// the catalogue's kinds of extra; the generic "Extra" and "Other" go unsaid
const typeLabels = {
    "DeletedScene": "Deleted scene", "Featurette": "Featurette", "Trailer": "Trailer",
    "Interview": "Interview", "Short": "Short", "Music": "Music", "Scene": "Scene"
}

function rows(drive, resume, showingExtras, formatTime) {
    const disc = drive && drive.disc ? drive.disc : {}
    const episodes = disc.episodes || []
    const series = episodes.length > 1
    const extras = disc.extras || []
    const r = []
    if (showingExtras) {
        extras.forEach(e => r.push({
            label: e.title || "Untitled", extra: e,
            detail: [typeLabels[e.type], formatTime(e.seconds)].filter(x => x).join("  ·  ") }))
        return r
    }
    const menus = !!drive && (drive.kind === "dvd" || drive.kind === "bluray")
    if (resume)
        r.push({ label: "Resume", index: resume.index, start: resume.position,
                 url: series ? "" : (resume.url || ""),
                 detail: (series && episodes[resume.index] ? episodes[resume.index].title + "  ·  " : "")
                         + formatTime(resume.position) })
    if (series) {
        r.push({ label: "Play all", detail: episodes.length + " episodes", index: 0, start: 0 })
        if (menus)
            r.push({ label: "Disc menu", detail: "", menu: true })
        if (extras.length)
            r.push({ label: "Extras", detail: extras.length + "", extras: true })
        episodes.forEach((e, i) => r.push({
            label: (i + 1) + ".  " + e.title, detail: formatTime(e.seconds), index: i, start: 0,
            watching: !!resume && resume.index === i }))
    } else {
        r.push({ label: resume ? "Play from the beginning" : "Play", detail: "", index: 0, start: 0 })
        if (menus)
            r.push({ label: "Disc menu", detail: "", menu: true })
        if (extras.length)
            r.push({ label: "Extras", detail: extras.length + "", extras: true })
    }
    return r
}

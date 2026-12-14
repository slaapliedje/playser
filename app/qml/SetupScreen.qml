// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Playser

// What Blu-ray playback needs, with fixes for anything missing. Shown on
// first run and whenever something isn't ready; Menu opens it from home.
// DVDs need none of this.
FocusScope {
    id: root

    required property SystemCheck check
    property bool passthrough: false
    property bool discMenus: true
    property bool steamQuiet: true
    signal done()
    signal passthroughToggled()
    signal discMenusToggled()
    signal steamQuietToggled()

    visible: false

    function open() {
        check.refresh()
        check.checkUhdDrives()
        visible = true
        buttons.forceActiveFocus()
    }

    function close() {
        focus = false
        visible = false
        done()
    }

    Keys.onEscapePressed: close()
    Keys.onBackPressed: close()

    SetupChecks {
        id: checks
        check: root.check
        passthrough: root.passthrough
        discMenus: root.discMenus
        steamQuiet: root.steamQuiet
    }
    readonly property var items: checks.items

    Rectangle {
        anchors.fill: parent
        color: Theme.background
    }

    Column {
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.margin }
        spacing: Theme.spacing * 1.2

        Text {
            text: "Setup"
            color: Theme.text
            font.pixelSize: Theme.fontHuge
            font.weight: Font.DemiBold
        }
        Text {
            width: parent.width
            text: "Blu-ray and 4K UHD discs need MakeMKV. DVDs play without it."
            color: Theme.textDim
            font.pixelSize: Theme.fontMedium
            wrapMode: Text.Wrap
        }

        Repeater {
            model: root.items
            delegate: Row {
                required property var modelData
                width: parent.width
                spacing: Theme.spacing

                Text {
                    text: modelData.ok === null ? "–" : modelData.ok ? "✓" : "✗"
                    color: modelData.ok === null ? Theme.textDim : modelData.ok ? Theme.accent : Theme.warning
                    font.pixelSize: Theme.fontLarge
                    font.weight: Font.Bold
                    width: Theme.fontLarge
                }
                Column {
                    width: parent.width - Theme.fontLarge - Theme.spacing
                    spacing: Theme.spacing * 0.2
                    Text {
                        text: modelData.title
                        color: Theme.text
                        font.pixelSize: Theme.fontMedium
                        font.weight: Font.DemiBold
                    }
                    // a setting's description while its button is chosen, or when
                    // something is wrong
                    Text {
                        width: parent.width
                        visible: !modelData.setting || modelData.ok === false
                                 || modelData.setting === buttons.model[buttons.currentIndex]
                        text: modelData.text
                        color: Theme.textDim
                        font.pixelSize: Theme.fontSmall
                        wrapMode: Text.Wrap
                        lineHeight: 1.15
                    }
                }
            }
        }
    }

    // Check again | Passthrough | Disc menus | Notifications | Done, left/right to choose
    ListView {
        id: buttons
        anchors { left: parent.left; bottom: parent.bottom; margins: Theme.margin }
        width: parent.width - 2 * Theme.margin
        height: 72 * Theme.scale
        orientation: ListView.Horizontal
        spacing: Theme.spacing
        model: ["Check again", "passthrough", "menus", "quiet", "Done"]
        currentIndex: 4
        delegate: Rectangle {
            required property string modelData
            required property int index
            readonly property bool current: ListView.isCurrentItem && buttons.activeFocus
            width: label.implicitWidth + Theme.spacing * 2
            height: buttons.height
            radius: Theme.radius / 2
            color: current ? Theme.surfaceRaised : Theme.surface
            border.color: current ? Theme.focusRing : "transparent"
            border.width: 3 * Theme.scale
            Text {
                id: label
                anchors.centerIn: parent
                text: modelData === "passthrough" ? (root.passthrough ? "Passthrough: On" : "Passthrough: Off")
                    : modelData === "menus" ? (root.discMenus ? "Disc menus: On" : "Disc menus: Off")
                    : modelData === "quiet" ? (root.steamQuiet ? "Steam notifications: Muted" : "Steam notifications: Shown")
                    : modelData
                color: Theme.text
                font.pixelSize: Theme.fontMedium
            }
        }
        Keys.onReturnPressed: {
            if (currentIndex === 0) {
                root.check.refresh()
                root.check.checkUhdDrives()
            }
            else if (currentIndex === 1)
                root.passthroughToggled()
            else if (currentIndex === 2)
                root.discMenusToggled()
            else if (currentIndex === 3)
                root.steamQuietToggled()
            else
                root.close()
        }
    }
}

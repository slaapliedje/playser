// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtCore
import org.kde.kirigami as Kirigami
import Playser

// Setup in the desktop interface (Game Mode's SetupScreen): what Blu-ray
// playback needs, and the settings.
Kirigami.ScrollablePage {
    id: root

    required property Session session

    title: "Setup"

    Component.onCompleted: {
        session.system.refresh()
        session.system.checkUhdDrives()
        session.settings.setupSeen = true
    }

    actions: [
        Kirigami.Action {
            icon.name: "view-refresh"
            text: "Check again"
            onTriggered: {
                root.session.system.refresh()
                root.session.system.checkUhdDrives()
            }
        }
    ]

    SetupChecks {
        id: checks
        check: root.session.system
        passthrough: root.session.settings.passthrough
        discMenus: root.session.settings.discMenus
        steamQuiet: root.session.settings.steamQuiet
    }

    // which interface opens: read at startup (main.cpp)
    Settings {
        id: ui
        category: "ui"
        property string mode: ""
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        QQC2.Label {
            Layout.fillWidth: true
            text: "Blu-ray and 4K UHD discs need MakeMKV. DVDs play without it."
            wrapMode: Text.Wrap
        }

        Repeater {
            model: checks.items
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: Kirigami.Units.iconSizes.medium
                    implicitHeight: implicitWidth
                    source: modelData.ok === null ? "dialog-information"
                        : modelData.ok ? "data-success" : "data-warning"
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    Kirigami.Heading {
                        level: 4
                        text: modelData.title
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        text: modelData.text
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        Kirigami.Separator { Layout.fillWidth: true }

        Kirigami.FormLayout {
            Layout.fillWidth: true
            QQC2.Switch {
                Kirigami.FormData.label: "Audio passthrough:"
                checked: root.session.settings.passthrough
                onToggled: root.session.togglePassthrough()
            }
            QQC2.Switch {
                Kirigami.FormData.label: "Disc menus:"
                checked: root.session.settings.discMenus
                onToggled: root.session.settings.discMenus = checked
            }
            QQC2.Switch {
                Kirigami.FormData.label: "Mute Steam notifications:"
                checked: root.session.settings.steamQuiet
                onToggled: root.session.settings.steamQuiet = checked
                QQC2.ToolTip.text: "Turns on Steam's Do Not Disturb while something plays. Needs Steam's debug port, which Decky Loader opens."
                QQC2.ToolTip.visible: hovered
            }
            QQC2.ComboBox {
                Kirigami.FormData.label: "Interface:"
                textRole: "text"
                valueRole: "value"
                model: [
                    { text: "Automatic: Game Mode's under Steam's Game Mode or Big Picture", value: "" },
                    { text: "Game Mode's, always", value: "gamemode" },
                    { text: "Desktop, always", value: "desktop" },
                ]
                Component.onCompleted: currentIndex = indexOfValue(ui.mode)
                onActivated: ui.mode = currentValue
            }
            QQC2.Label {
                text: "The interface changes the next time Playser starts."
                color: Kirigami.Theme.disabledTextColor
            }
        }
    }
}

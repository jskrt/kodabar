// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// kodabar's settings window, in the card style of current KDE apps (like searchdock's). Every
// switch applies at once (~/.config/kodabarrc).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard

Kirigami.ApplicationWindow {
    id: settingsWin

    title: "kodabar Settings"
    width: Kirigami.Units.gridUnit * 30
    height: Kirigami.Units.gridUnit * 42
    minimumWidth: Kirigami.Units.gridUnit * 24
    minimumHeight: Kirigami.Units.gridUnit * 24
    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None

    // the bar's own items: [key, name, icon]
    readonly property var items: [
        ["devices", "Disks & Devices", "drive-removable-media-symbolic"],
        ["clipboard", "Clipboard", "klipper-symbolic"],
        ["weather", "Weather", "weather-few-clouds-symbolic"],
        ["bluetooth", "Bluetooth", "network-bluetooth-symbolic"],
        ["wifi", "Wi-Fi", "network-wireless-symbolic"],
        ["brightness", "Brightness & Night Light", "display-brightness-symbolic"],
        ["volume", "Sound & Media", "audio-volume-high-symbolic"],
        ["battery", "Battery", "battery-080-symbolic"],
        ["notifications", "Notifications", "notifications-symbolic"],
    ]
    pageStack.initialPage: FormCard.FormCardPage {
        title: "kodabar"

        // ---- header ----
        Item { Layout.preferredHeight: Kirigami.Units.gridUnit }
        ColumnLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon {
                Layout.alignment: Qt.AlignHCenter
                source: "preferences-desktop-panel"
                implicitWidth: Kirigami.Units.iconSizes.huge
                implicitHeight: implicitWidth
            }
            Kirigami.Heading {
                Layout.alignment: Qt.AlignHCenter
                text: "kodabar"
                level: 1
            }
            QQC2.Label {
                Layout.alignment: Qt.AlignHCenter
                text: "The top bar · version " + Bar.version
                opacity: 0.7
            }
        }

        // ---- the bar's items ----
        FormCard.FormHeader { title: "On the bar" }
        FormCard.FormCard {
            Repeater {
                model: settingsWin.items
                FormCard.FormSwitchDelegate {
                    required property var modelData
                    text: modelData[1]
                    icon.name: modelData[2]
                    checked: settingsWin.setting("Items/" + modelData[0], true)
                    onToggled: Bar.setSetting("Items/" + modelData[0], checked)
                }
            }
        }

        // ---- clock ----
        FormCard.FormHeader { title: "Clock" }
        FormCard.FormCard {
            FormCard.FormSwitchDelegate {
                text: "Show the date"
                checked: settingsWin.setting("Clock/showDate", true)
                onToggled: Bar.setSetting("Clock/showDate", checked)
            }
            FormCard.FormDelegateSeparator {}
            FormCard.FormSwitchDelegate {
                text: "24-hour time"
                checked: settingsWin.setting("Clock/use24h", false)
                onToggled: Bar.setSetting("Clock/use24h", checked)
            }
        }

        // ---- calendar ----
        FormCard.FormHeader { title: "Calendar" }
        FormCard.FormCard {
            FormCard.FormTextDelegate {
                text: "Your calendars"
                description: "Events come from KDE's calendar store. Add Google Calendar and others in KOrganizer (Settings → Configure → Calendars) or System Settings → Online Accounts."
            }
            FormCard.FormDelegateSeparator {}
            FormCard.FormSwitchDelegate {
                text: "Show holidays"
                checked: settingsWin.setting("Calendar/holidays", true)
                onToggled: { if (checked) Bar.ensureHolidayRegion(); Bar.setSetting("Calendar/holidays", checked) }
            }
            FormCard.FormDelegateSeparator {}
            FormCard.FormSwitchDelegate {
                text: "Show moon phases and seasons"
                checked: settingsWin.setting("Calendar/astronomical", false)
                onToggled: Bar.setSetting("Calendar/astronomical", checked)
            }
        }

        // ---- weather ----
        FormCard.FormHeader { title: "Weather" }
        FormCard.FormCard {
            // the place: search Open-Meteo's place names, pick one
            FormCard.FormTextFieldDelegate {
                id: placeField
                label: "Location"
                placeholderText: "Search for a city"
                text: settingsWin.setting("Weather/placeDisplayName", "")
                onTextEdited: placeSearch.restart()
            }
            Timer {
                id: placeSearch
                interval: 400
                onTriggered: settingsWin.searchPlaces(placeField.text)
            }
            Repeater {
                model: settingsWin.places
                FormCard.FormButtonDelegate {
                    required property var modelData
                    text: modelData.name
                    description: [modelData.admin1, modelData.country].filter(x => x).join(", ")
                    icon.name: "mark-location-symbolic"
                    onClicked: settingsWin.choosePlace(modelData)
                }
            }
            FormCard.FormDelegateSeparator {}
            FormCard.FormSwitchDelegate {
                text: "Show the temperature on the bar"
                checked: settingsWin.setting("Weather/showTemperature", true)
                onToggled: Bar.setSetting("Weather/showTemperature", checked)
            }
        }

        // ---- apps' tray icons ----
        FormCard.FormHeader { title: "App Icons"; visible: Tray.items.length > 0 }
        FormCard.FormCard {
            visible: Tray.items.length > 0
            Repeater {
                model: Tray.items
                FormCard.FormSwitchDelegate {
                    required property var modelData
                    text: modelData.title
                    description: modelData.status === "Passive" ? "Shown when it has something to show" : ""
                    icon.source: modelData.icon
                    checked: settingsWin.setting("Tray/show_" + modelData.id, true)
                    onToggled: Bar.setSetting("Tray/show_" + modelData.id, checked)
                }
            }
        }

        // ---- general ----
        FormCard.FormHeader { title: "General" }
        FormCard.FormCard {
            FormCard.FormComboBoxDelegate {
                text: "Screen"
                description: "The bar goes back to the primary screen when the chosen one isn't connected."
                readonly property string chosen: settingsWin.setting("General/screen", "")
                model: ["Primary screen"].concat(Bar.screenNames)
                currentIndex: chosen === "" ? 0 : Math.max(0, Bar.screenNames.indexOf(chosen) + 1)
                onActivated: index => {
                    Bar.setSetting("General/screen", index === 0 ? "" : Bar.screenNames[index - 1])
                    Bar.placeWindow()
                }
            }
            FormCard.FormDelegateSeparator {}
            FormCard.FormSwitchDelegate {
                text: "Start at login"
                checked: Bar.startAtLogin
                onToggled: Bar.startAtLogin = checked
            }
            FormCard.FormDelegateSeparator {}
            FormCard.FormTextDelegate {
                text: "Glass"
                description: "The bar and its menus use searchdock's glass setting, so they always match the dock."
            }
        }
        Item { Layout.preferredHeight: Kirigami.Units.gridUnit }
    }
}

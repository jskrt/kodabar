// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// kodabar's settings window, in the card style of current KDE apps (like searchdock's). Every
// switch applies at once (~/.config/kodabarrc, which the bar watches). It runs as its own small
// process, an ordinary app window with the desktop's style and colors.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard

Kirigami.ApplicationWindow {
    id: settingsWin

    title: "kodabar Settings"
    visible: true
    // (this window is its own process: opening the settings again just brings it forward)
    Connections { target: Bar; function onSettingsRequested() { settingsWin.show(); settingsWin.raise(); settingsWin.requestActivate() } }
    // apps' tray icons right now
    property var trayApps: Bar.trayApps()
    onActiveChanged: if (active) trayApps = Bar.trayApps()
    width: Kirigami.Units.gridUnit * 30
    height: Kirigami.Units.gridUnit * 42
    minimumWidth: Kirigami.Units.gridUnit * 24
    minimumHeight: Kirigami.Units.gridUnit * 24
    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None

    // the bar's own items: [key, name, icon]
    readonly property var items: [
        ["devices", "Disks & Devices", "drive-removable-media-symbolic"],
        ["kdeconnect", "KDE Connect (phones)", "smartphone-symbolic"],
        ["clipboard", "Clipboard", "klipper-symbolic"],
        ["weather", "Weather", "weather-few-clouds-symbolic"],
        ["bluetooth", "Bluetooth", "network-bluetooth-symbolic"],
        ["wifi", "Wi-Fi", "network-wireless-symbolic"],
        ["brightness", "Brightness & Night Light", "display-brightness-symbolic"],
        ["volume", "Sound & Media", "audio-volume-high-symbolic"],
        ["battery", "Battery", "battery-080-symbolic"],
        ["notifications", "Notifications", "notifications-symbolic"],
    ]
    function setting(key, fallback) { Bar.revision; return Bar.setting(key, fallback) }

    // weather places (Open-Meteo's geocoding: it gets only what you type)
    property var places: []
    function searchPlaces(text) {
        if (text.trim().length < 2) { places = []; return }
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200) return
            try { places = (JSON.parse(xhr.responseText).results || []).slice(0, 5) } catch (e) { places = [] }
        }
        xhr.open("GET", "https://geocoding-api.open-meteo.com/v1/search?count=5&format=json&name=" + encodeURIComponent(text.trim())
                 + "&language=" + Qt.locale().name.split("_")[0])
        xhr.send()
    }
    function choosePlace(p) {
        const name = [p.name, p.admin1, p.country].filter(x => x).join(", ")
        Bar.setSetting("Weather/placeDisplayName", name)
        Bar.setSetting("Weather/latitude", String(p.latitude))
        Bar.setSetting("Weather/longitude", String(p.longitude))
        placeField.text = name
        places = []
    }

    pageStack.initialPage: FormCard.FormCardPage {
        title: "kodabar"

        // ---- header ----
        Item { Layout.preferredHeight: Kirigami.Units.gridUnit }
        ColumnLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon {
                Layout.alignment: Qt.AlignHCenter
                source: "io.github.jskrt.kodabar"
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

        // ---- how it sits ----
        FormCard.FormHeader { title: "Appearance" }
        FormCard.FormCard {
            FormCard.FormSwitchDelegate {
                text: "Floating"
                description: "A rounded bar a little away from the edges of the screen, like the dock"
                checked: settingsWin.setting("General/floating", true)
                onToggled: Bar.setSetting("General/floating", checked)
            }
            FormCard.FormSwitchDelegate {
                text: "Hide until the pointer reaches the top"
                description: "Like the dock: the bar floats over your windows and comes back from the top edge of the screen"
                checked: settingsWin.setting("General/autoHide", true)
                onToggled: Bar.setSetting("General/autoHide", checked)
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
        FormCard.FormHeader { title: "App Icons"; visible: settingsWin.trayApps.length > 0 }
        FormCard.FormCard {
            visible: settingsWin.trayApps.length > 0
            Repeater {
                model: settingsWin.trayApps
                FormCard.FormSwitchDelegate {
                    required property var modelData
                    text: modelData.title
                    icon.name: modelData.icon || "application-x-executable"
                    checked: settingsWin.setting("Tray/show_" + modelData.id, true)
                    onToggled: Bar.setSetting("Tray/show_" + modelData.id, checked)
                }
            }
        }

        // ---- general ----
        FormCard.FormHeader { title: "General" }
        FormCard.FormCard {
            FormCard.FormComboBoxDelegate {
                text: "Screens"
                description: "A chosen screen that isn't connected falls back to the primary one."
                // "" = all screens, "primary", or an output name
                readonly property string chosen: settingsWin.setting("General/screen", "")
                model: ["All screens", "Primary screen"].concat(Bar.screenNames)
                currentIndex: chosen === "" ? 0 : chosen === "primary" ? 1 : Math.max(1, Bar.screenNames.indexOf(chosen) + 2)
                onActivated: index => Bar.setSetting("General/screen", index === 0 ? "" : index === 1 ? "primary" : Bar.screenNames[index - 2])   // (the bar follows when it sees this)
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

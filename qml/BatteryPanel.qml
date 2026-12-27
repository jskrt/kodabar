// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The battery dropdown: level and time left, the power mode, and keeping the computer awake.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import org.kde.plasma.private.batterymonitor as BM

ColumnLayout {
    id: bat

    signal settingsRequested()

    BM.PowerProfilesControl { id: profiles }
    BM.InhibitionControl { id: inhibition }
    readonly property var profileNames: ({ "power-saver": "Power Saver", "balanced": "Balanced", "performance": "Performance" })

    function timeText() {
        const s = Battery.seconds
        if (s <= 0) return ""
        const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60
        return h > 0 ? h + " h " + m + " min" : m + " min"
    }
    function status() {
        const t = timeText()
        switch (Battery.state) {
        case 1: return t ? "Charging — " + t + " until full" : "Charging"
        case 4: return "Fully charged"
        case 5: return "Plugged in, not charging"
        default: return t ? t + " left" : "On battery"
        }
    }

    spacing: 6
    width: 280
    implicitWidth: 280

    component Label: Text {
        color: Kirigami.Theme.textColor
        font.family: Kirigami.Theme.defaultFont.family
        font.pointSize: Kirigami.Theme.defaultFont.pointSize
        renderType: Text.NativeRendering
    }
    component Separator: Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: 2
        Layout.bottomMargin: 2
        height: 1
        color: Kirigami.Theme.textColor
        opacity: 0.10
    }

    // level and state
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        Label { Layout.fillWidth: true; text: "Battery"; font.weight: Font.DemiBold }
        Label { text: Battery.percent + "%"; opacity: 0.6 }
    }
    Label {
        Layout.leftMargin: 8
        text: bat.status()
        opacity: 0.75
    }

    // power mode
    Separator { visible: profiles.isPowerProfileDaemonInstalled && profiles.profiles.length > 0 }
    Label {
        visible: profiles.isPowerProfileDaemonInstalled && profiles.profiles.length > 0
        Layout.leftMargin: 8
        text: "Power Mode"
        opacity: 0.6
        font.pointSize: Kirigami.Theme.smallFont.pointSize
    }
    Repeater {
        model: profiles.isPowerProfileDaemonInstalled ? profiles.profiles.slice().reverse() : []
        DropdownRow {
            required property string modelData
            text: bat.profileNames[modelData] || modelData
            checkable: true
            checked: modelData === profiles.activeProfile
            onClicked: profiles.setProfile(modelData)
        }
    }

    // keep awake (no sleep, no screen lock), until turned off
    Separator {}
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 4
        Label { Layout.fillWidth: true; text: "Keep Awake" }
        PC3.Switch {
            checked: inhibition.isManuallyInhibited
            onToggled: checked ? inhibition.inhibit("Kept awake from the bar") : inhibition.uninhibit()
        }
    }

    Separator {}
    DropdownRow { text: "Power Settings…"; onClicked: bat.settingsRequested() }
}

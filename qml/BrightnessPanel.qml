// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The brightness dropdown: the screen, the keyboard backlight, and Night Light.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import org.kde.plasma.private.brightnesscontrolplugin as BC

ColumnLayout {
    id: panel

    signal nightLightSettingsRequested()
    signal displaySettingsRequested()

    BC.KeyboardBrightnessControl { id: keyboard }
    readonly property real keyboardLevel: keyboard.brightnessMax > 0 ? keyboard.brightness / keyboard.brightnessMax : 0

    spacing: 6
    width: 280
    implicitWidth: 280

    component Heading: RowLayout {
        property alias text: title.text
        property string value: ""
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        Text {
            id: title
            Layout.fillWidth: true
            color: Kirigami.Theme.textColor
            font.family: Kirigami.Theme.defaultFont.family
            font.pointSize: Kirigami.Theme.defaultFont.pointSize
            font.weight: Font.DemiBold
            renderType: Text.NativeRendering
        }
        Text {
            text: parent.value
            color: Kirigami.Theme.textColor
            opacity: 0.6
            font.family: Kirigami.Theme.defaultFont.family
            font.pointSize: Kirigami.Theme.defaultFont.pointSize
            renderType: Text.NativeRendering
        }
    }
    component Separator: Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: 2
        Layout.bottomMargin: 2
        height: 1
        color: Kirigami.Theme.textColor
        opacity: 0.10
    }

    // the screen
    Heading {
        visible: Brightness.available
        text: "Display"
        value: Math.round(Brightness.level * 100) + "%"
    }
    SliderRow {
        visible: Brightness.available
        Layout.leftMargin: 2
        Layout.rightMargin: 8
        icon: "display-brightness-symbolic"
        value: Brightness.level
        onMoved: v => Brightness.set(v)
    }

    // the keyboard backlight (off is fine here: it's a light, not the screen)
    Heading {
        visible: keyboard.isBrightnessAvailable
        Layout.topMargin: 4
        text: "Keyboard"
        value: keyboard.brightness === 0 ? "Off" : Math.round(panel.keyboardLevel * 100) + "%"
    }
    SliderRow {
        visible: keyboard.isBrightnessAvailable
        Layout.leftMargin: 2
        Layout.rightMargin: 8
        icon: "input-keyboard-brightness-symbolic"
        value: panel.keyboardLevel
        onMoved: v => keyboard.brightness = Math.round(v * keyboard.brightnessMax)
        onIconClicked: keyboard.brightness = keyboard.brightness > 0 ? 0 : keyboard.brightnessMax
    }

    // Night Light
    Separator { visible: NightLight.available }
    RowLayout {
        visible: NightLight.available
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 4
        ColumnLayout {
            spacing: 0
            Text {
                text: "Night Light"
                color: Kirigami.Theme.textColor
                font.family: Kirigami.Theme.defaultFont.family
                font.pointSize: Kirigami.Theme.defaultFont.pointSize
                renderType: Text.NativeRendering
            }
            Text {
                text: !NightLight.on ? "Paused" : NightLight.tinting ? "On" : "Scheduled"
                color: Kirigami.Theme.textColor
                opacity: 0.6
                font.family: Kirigami.Theme.defaultFont.family
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                renderType: Text.NativeRendering
            }
        }
        Item { Layout.fillWidth: true }
        PC3.Switch {
            checked: NightLight.on
            onToggled: NightLight.on = checked
        }
    }

    Separator {}
    DropdownRow { visible: NightLight.available; text: "Night Light Settings…"; onClicked: panel.nightLightSettingsRequested() }
    DropdownRow { text: "Display Settings…"; onClicked: panel.displaySettingsRequested() }
}

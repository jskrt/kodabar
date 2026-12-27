// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The Bluetooth dropdown: on/off, your paired devices (click to connect or disconnect), and
// adding a new one.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3

ColumnLayout {
    id: bt

    signal addRequested()
    signal settingsRequested()

    spacing: 6
    width: 300
    implicitWidth: 300

    component Separator: Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: 2
        Layout.bottomMargin: 2
        height: 1
        color: Kirigami.Theme.textColor
        opacity: 0.10
    }
    component Label: Text {
        color: Kirigami.Theme.textColor
        font.family: Kirigami.Theme.defaultFont.family
        font.pointSize: Kirigami.Theme.defaultFont.pointSize
        renderType: Text.NativeRendering
    }

    // on / off
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 4
        Label {
            Layout.fillWidth: true
            text: "Bluetooth"
            font.weight: Font.DemiBold
        }
        PC3.Switch {
            checked: Bluetooth.on
            onToggled: Bluetooth.on = checked
        }
    }

    // your devices
    Label {
        visible: Bluetooth.devices.length > 0
        Layout.leftMargin: 8
        Layout.topMargin: 2
        text: "Devices"
        opacity: 0.6
        font.pointSize: Kirigami.Theme.smallFont.pointSize
    }
    Repeater {
        model: Bluetooth.devices
        Item {
            id: device
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: 34
            readonly property bool hot: mouse.containsMouse
            readonly property color ink: hot ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor

            Rectangle {
                anchors.fill: parent
                radius: 5
                color: Kirigami.Theme.highlightColor
                opacity: device.hot ? 0.9 : 0
            }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 10
                Rectangle {   // the device's icon, in a circle that lights up while connected
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: 12
                    color: device.modelData.connected ? Kirigami.Theme.highlightColor : Qt.alpha(Kirigami.Theme.textColor, 0.12)
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 14; height: 14
                        source: device.modelData.icon + "-symbolic"
                        fallback: "network-bluetooth-symbolic"
                        isMask: true
                        color: device.modelData.connected ? Kirigami.Theme.highlightedTextColor : device.ink
                    }
                }
                Label {
                    Layout.fillWidth: true
                    text: device.modelData.name
                    elide: Text.ElideRight
                    color: device.ink
                }
                Label {
                    text: device.modelData.connecting ? "Connecting…"
                        : device.modelData.connected && device.modelData.battery >= 0 ? device.modelData.battery + "%"
                        : device.modelData.connected ? "Connected" : ""
                    color: device.ink
                    opacity: 0.6
                }
            }
            MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; onClicked: Bluetooth.toggleDevice(device.modelData.path) }
        }
    }
    Label {
        visible: Bluetooth.devices.length === 0
        Layout.leftMargin: 8
        text: "No paired devices"
        opacity: 0.6
    }

    Separator {}
    DropdownRow { text: "Add Device…"; onClicked: bt.addRequested() }
    DropdownRow { text: "Bluetooth Settings…"; onClicked: bt.settingsRequested() }
}

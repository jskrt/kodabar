// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The Wi-Fi dropdown: on/off, the network you're on, and the others nearby (click to join; a new
// secured network asks for its password right in its row; the signal icons show a lock for
// secured ones). Uses Plasma's network module.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import org.kde.plasma.networkmanagement as PlasmaNM

ColumnLayout {
    id: wifi

    property bool shown: false           // the dropdown is open (scan, and forget a half-typed password)
    property string askingFor: ""        // the network whose password row is open
    signal keyboardWanted(bool on)       // typing a password needs the keyboard
    signal settingsRequested()

    readonly property bool wifiOn: enabled.wirelessEnabled
    onShownChanged: { askingFor = ""; if (shown && wifiOn) nm.requestScan() }
    onAskingForChanged: keyboardWanted(askingFor !== "")

    PlasmaNM.EnabledConnections { id: enabled }
    PlasmaNM.Handler { id: nm }
    PlasmaNM.AppletProxyModel { id: networks; sourceModel: PlasmaNM.NetworkModel {} }

    spacing: 6
    width: 300
    implicitWidth: 300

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

    // on / off
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 4
        Label { Layout.fillWidth: true; text: "Wi-Fi"; font.weight: Font.DemiBold }
        PC3.Switch {
            checked: wifi.wifiOn
            onToggled: nm.enableWireless(checked)
        }
    }

    Label {
        visible: wifi.wifiOn
        Layout.leftMargin: 8
        Layout.topMargin: 2
        text: "Networks"
        opacity: 0.6
        font.pointSize: Kirigami.Theme.smallFont.pointSize
    }

    // the networks: the one you're on first (the model sorts it that way), then by signal
    ListView {
        id: list
        visible: wifi.wifiOn
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(contentHeight, 8 * 34)
        interactive: contentHeight > height
        clip: true
        model: wifi.shown && wifi.wifiOn ? networks : null
        delegate: Item {
            id: net
            required property var model
            // wireless networks (and a wired connection while it's in use)
            readonly property bool wanted: model.SpecificPath !== "" || model.ConnectionState === 2
            readonly property bool active: model.ConnectionState === 2
            readonly property bool busy: model.ConnectionState === 1
            readonly property bool secured: model.SecurityType > 0
            readonly property bool known: model.ConnectionPath !== ""
            readonly property bool asking: wifi.askingFor === model.ItemUniqueName
            readonly property bool hot: rowMouse.containsMouse && !asking
            readonly property color ink: hot ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
            width: ListView.view.width
            height: wanted ? (asking ? 34 + 40 : 34) : 0
            visible: wanted

            Rectangle {
                width: parent.width; height: 34
                radius: 5
                color: Kirigami.Theme.highlightColor
                opacity: net.hot ? 0.9 : 0
            }
            RowLayout {
                x: 8
                width: parent.width - 16; height: 34
                spacing: 10
                Rectangle {   // signal, in a circle that lights up for the network you're on
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: 12
                    color: net.active ? Kirigami.Theme.highlightColor : Qt.alpha(Kirigami.Theme.textColor, 0.12)
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 14; height: 14
                        source: net.model.ConnectionIcon || "network-wireless-symbolic"
                        isMask: true
                        color: net.active ? Kirigami.Theme.highlightedTextColor : net.ink
                    }
                }
                Label {
                    Layout.fillWidth: true
                    text: net.model.ItemUniqueName
                    elide: Text.ElideRight
                    color: net.ink
                }
                Label {
                    visible: text !== ""
                    text: net.busy ? "Connecting…" : net.active ? "Connected" : ""
                    color: net.ink
                    opacity: 0.6
                }
            }
            MouseArea {
                id: rowMouse
                width: parent.width; height: 34
                hoverEnabled: true
                onClicked: {
                    if (net.active || net.busy) return
                    if (net.known) nm.activateConnection(net.model.ConnectionPath, net.model.DevicePath, net.model.SpecificPath)
                    else if (!net.secured) nm.addAndActivateConnection(net.model.DevicePath, net.model.SpecificPath, "")
                    else wifi.askingFor = net.model.ItemUniqueName   // new and secured: ask for the password
                }
            }

            // the password, for a new secured network
            RowLayout {
                visible: net.asking
                y: 36
                x: 8
                width: parent.width - 16
                spacing: 6
                Kirigami.PasswordField {   // (with a button to show what you've typed)
                    id: password
                    Layout.fillWidth: true
                    placeholderText: "Password"
                    onVisibleChanged: if (visible) { text = ""; forceActiveFocus() }
                    onAccepted: join.clicked()
                    Keys.onEscapePressed: wifi.askingFor = ""
                }
                PC3.Button {
                    id: join
                    text: "Join"
                    enabled: password.text.length >= 8   // (WPA needs at least 8 characters)
                    onClicked: {
                        nm.addAndActivateConnection(net.model.DevicePath, net.model.SpecificPath, password.text)
                        wifi.askingFor = ""
                    }
                }
            }
        }
    }
    Label {
        visible: !wifi.wifiOn
        Layout.leftMargin: 8
        text: "Wi-Fi is off"
        opacity: 0.6
    }

    Separator {}
    DropdownRow { text: "Network Settings…"; onClicked: wifi.settingsRequested() }
}

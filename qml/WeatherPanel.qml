// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The weather dropdown: now (temperature, conditions, today's high and low, humidity and wind),
// then a timeline: the next 24 hours, or the next 7 or 10 days.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: panel

    property var weather                 // Main's `weather` (the data and unit conversions)
    property bool shown: false           // the dropdown is open (back to the hourly view each time)
    property string view: "hourly"       // "hourly" | "7" | "10"
    onShownChanged: if (shown) view = "hourly"
    signal openRequested()               // the provider's page, in the browser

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

    // where
    Label {
        Layout.leftMargin: 8
        text: panel.weather.place
        font.weight: Font.DemiBold
    }

    // now
    RowLayout {
        visible: panel.weather.ready
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        spacing: 12
        Kirigami.Icon {
            Layout.preferredWidth: 48
            Layout.preferredHeight: 48
            source: panel.weather.icon
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label {
                text: panel.weather.temperature
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 2
                font.weight: Font.Light
            }
            Label {
                Layout.fillWidth: true
                text: panel.weather.summary
                elide: Text.ElideRight
                opacity: 0.75
            }
        }
        ColumnLayout {
            spacing: 0
            Label { Layout.alignment: Qt.AlignRight; text: panel.weather.todayRange; opacity: 0.75 }
            Label { Layout.alignment: Qt.AlignRight; text: panel.weather.humidity; opacity: 0.6; font.pointSize: Kirigami.Theme.smallFont.pointSize }
            Label { Layout.alignment: Qt.AlignRight; text: panel.weather.wind; opacity: 0.6; font.pointSize: Kirigami.Theme.smallFont.pointSize }
        }
    }
    Label {
        visible: !panel.weather.ready
        Layout.leftMargin: 8
        text: panel.weather.place ? "Loading the weather…" : "No weather location set"
        opacity: 0.6
    }

    // the timeline: hours, or days
    Separator { visible: panel.weather.ready }
    Row {
        id: tabs
        visible: panel.weather.ready
        Layout.alignment: Qt.AlignHCenter
        spacing: 2
        Repeater {
            model: [["hourly", "Hourly"], ["7", "7 Days"], ["10", "10 Days"]]
            Item {
                required property var modelData
                readonly property bool current: panel.view === modelData[0]
                width: tabLabel.implicitWidth + 24
                height: 26
                Rectangle { anchors.fill: parent; radius: 13; color: Kirigami.Theme.textColor
                            opacity: parent.current ? 0.16 : (tabMouse.containsMouse ? 0.08 : 0) }
                Label { id: tabLabel; anchors.centerIn: parent; text: parent.modelData[1]; opacity: parent.current ? 1 : 0.7 }
                MouseArea { id: tabMouse; anchors.fill: parent; hoverEnabled: true; onClicked: panel.view = parent.modelData[0] }
            }
        }
    }

    // the next 24 hours, side by side (scroll sideways)
    Flickable {
        id: hourStrip
        readonly property bool anyRain: panel.weather.hours.some(h => h.precip >= 10)
        visible: panel.weather.ready && panel.view === "hourly"
        Layout.fillWidth: true
        Layout.topMargin: 2
        Layout.preferredHeight: hourRow.height
        contentWidth: hourRow.width
        clip: true
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        // a mouse wheel scrolls it sideways too
        WheelHandler {
            onWheel: e => {
                const f = hourStrip
                f.contentX = Math.max(0, Math.min(f.contentWidth - f.width, f.contentX - (e.angleDelta.y || e.angleDelta.x)))
            }
        }
        Row {
            id: hourRow
            Repeater {
                model: panel.weather.hours
                Column {
                    required property var modelData
                    width: 50
                    spacing: 4
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.time; opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize }
                    // the icon, with the chance of rain under it when there is one (a cell of fixed height,
                    // so every hour lines up)
                    Item {
                        id: cell
                        readonly property bool rain: modelData.precip >= 10
                        width: 50
                        height: hourStrip.anyRain ? 46 : 34
                        Kirigami.Icon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: cell.rain ? 0 : (parent.height - height) / 2
                            width: cell.rain ? 28 : 32; height: width
                            source: modelData.icon
                        }
                        Text {
                            visible: cell.rain
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            text: modelData.precip + "%"
                            color: Kirigami.Theme.linkColor
                            font.family: Kirigami.Theme.defaultFont.family
                            font.pointSize: Kirigami.Theme.smallFont.pointSize * 0.85
                            renderType: Text.NativeRendering
                        }
                    }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.temp }
                }
            }
        }
    }

    // days, with a bar showing each day's range against the whole period's
    Repeater {
        model: panel.weather.ready && panel.view !== "hourly" ? panel.weather.days.slice(0, Number(panel.view)) : []
        RowLayout {
            id: dayRow
            required property var modelData
            required property int index
            readonly property var shownDays: panel.weather.days.slice(0, Number(panel.view))
            readonly property real lowest: Math.min.apply(null, shownDays.map(d => d.lowValue))
            readonly property real highest: Math.max.apply(null, shownDays.map(d => d.highValue))
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            implicitHeight: 36
            spacing: 8
            Label { Layout.preferredWidth: 44; text: modelData.day }
            Kirigami.Icon { Layout.preferredWidth: 32; Layout.preferredHeight: 32; source: modelData.icon }
            Label {
                Layout.preferredWidth: 32
                text: modelData.precip >= 10 ? modelData.precip + "%" : ""
                color: Kirigami.Theme.linkColor
                font.pointSize: Kirigami.Theme.smallFont.pointSize
            }
            Label { text: modelData.low; opacity: 0.6; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: 30 }
            Item {
                Layout.fillWidth: true
                implicitHeight: 4
                Rectangle { anchors.fill: parent; radius: 2; color: Kirigami.Theme.textColor; opacity: 0.12 }
                Rectangle {
                    readonly property real span: Math.max(1, dayRow.highest - dayRow.lowest)
                    x: parent.width * (dayRow.modelData.lowValue - dayRow.lowest) / span
                    width: Math.max(4, parent.width * (dayRow.modelData.highValue - dayRow.modelData.lowValue) / span)
                    height: parent.height
                    radius: 2
                    color: Kirigami.Theme.textColor
                    opacity: 0.7
                }
            }
            Label { text: modelData.high; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: 30 }
        }
    }

    Separator {}
    DropdownRow {
        visible: panel.weather.creditUrl !== ""
        text: panel.weather.credit || "Open Forecast"
        trailing: "↗"
        onClicked: panel.openRequested()
    }
}

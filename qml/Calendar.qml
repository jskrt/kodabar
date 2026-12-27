// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The clock's dropdown: today's date, and a month you can page through, at the same scale as
// the bar's menus.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: cal

    property date today: new Date()
    property int monthOffset: 0          // months from the current one (the arrows)
    signal settingsRequested()
    signal appRequested()
    property bool hasApp: false        // a calendar app is installed

    readonly property date shown: new Date(today.getFullYear(), today.getMonth() + monthOffset, 1)
    readonly property int firstDay: Qt.locale().firstDayOfWeek   // 0 = Sunday … 6 = Saturday
    readonly property int cell: 38
    function reset() { monthOffset = 0 }

    spacing: 10

    component Label: Text {
        color: Kirigami.Theme.textColor
        font.family: Kirigami.Theme.defaultFont.family
        font.pointSize: Kirigami.Theme.defaultFont.pointSize
        renderType: Text.NativeRendering
    }
    component RoundIcon: Item {
        id: ri
        property string icon
        signal clicked()
        implicitWidth: 28; implicitHeight: 28
        Rectangle { anchors.fill: parent; radius: width / 2; color: Kirigami.Theme.textColor; opacity: riMouse.containsMouse ? 0.12 : 0 }
        Kirigami.Icon { anchors.centerIn: parent; width: 16; height: 16; source: ri.icon; isMask: true; color: Kirigami.Theme.textColor }
        MouseArea { id: riMouse; anchors.fill: parent; hoverEnabled: true; onClicked: ri.clicked() }
    }

    // today, in full
    Label {
        Layout.leftMargin: 4
        text: Qt.formatDate(cal.today, "dddd, MMMM d, yyyy")
        font.weight: Font.DemiBold
    }

    // the month shown, with arrows (and a way back to this month)
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        spacing: 2
        Label {
            Layout.fillWidth: true
            text: Qt.formatDate(cal.shown, "MMMM yyyy")
            opacity: 0.75
        }
        Label {
            visible: cal.monthOffset !== 0
            text: "Today"
            opacity: todayMouse.containsMouse ? 1 : 0.75
            Layout.rightMargin: 4
            MouseArea { id: todayMouse; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: cal.monthOffset = 0 }
        }
        RoundIcon { icon: "pan-start-symbolic"; onClicked: cal.monthOffset-- }
        Item { implicitWidth: 2 }
        RoundIcon { icon: "pan-end-symbolic"; onClicked: cal.monthOffset++ }
    }

    // the days
    Grid {
        id: grid
        columns: 7
        spacing: 0

        // weekday initials, starting with the locale's first day of the week
        Repeater {
            model: 7
            Label {
                required property int index
                width: cal.cell; height: 24
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: Qt.locale().dayName((cal.firstDay + index) % 7, Locale.NarrowFormat)
                opacity: 0.5
                font.pointSize: Kirigami.Theme.smallFont.pointSize
            }
        }
        // six weeks, from the start of the week that holds the 1st
        Repeater {
            model: 42
            Item {
                id: day
                required property int index
                readonly property int lead: (cal.shown.getDay() - cal.firstDay + 7) % 7
                readonly property date date: new Date(cal.shown.getFullYear(), cal.shown.getMonth(), 1 - lead + index)
                readonly property bool inMonth: date.getMonth() === cal.shown.getMonth()
                readonly property bool isToday: date.toDateString() === cal.today.toDateString()
                width: cal.cell; height: 34
                Rectangle {
                    anchors.centerIn: parent
                    width: 30; height: 30; radius: 15
                    color: day.isToday ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                    opacity: day.isToday ? 1 : (dayMouse.containsMouse ? 0.10 : 0)
                }
                Label {
                    anchors.centerIn: parent
                    text: day.date.getDate()
                    color: day.isToday ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                    opacity: day.inMonth ? 1 : 0.35
                    font.weight: day.isToday ? Font.DemiBold : Font.Normal
                }
                MouseArea { id: dayMouse; anchors.fill: parent; hoverEnabled: true }
            }
        }
    }

    Rectangle { Layout.fillWidth: true; Layout.topMargin: 2; height: 1; color: Kirigami.Theme.textColor; opacity: 0.10 }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0
        DropdownRow { visible: cal.hasApp; text: "Open Calendar"; onClicked: cal.appRequested() }
        DropdownRow { text: "Date & Time Settings…"; onClicked: cal.settingsRequested() }
    }
}

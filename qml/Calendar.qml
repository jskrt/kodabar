// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The clock's dropdown: today's date, then two views:
//   Month:    a month you can page through, with a dot on days that have events; click a day to
//             see its events below
//   Upcoming: the next two weeks of events
// Events come from Plasma's calendar plugins, like Plasma's own clock: your calendars in KDE's
// calendar store (Akonadi: Google Calendar and others, added in KOrganizer or System Settings),
// holidays, and moon phases and seasons.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.workspace.calendar as PlasmaCalendar

ColumnLayout {
    id: cal

    property date today: new Date()
    property int monthOffset: 0          // months from the current one (the arrows)
    property date selected: today        // the day whose events show under the month
    property string view: "month"        // "month" | "upcoming"
    property bool hasApp: false          // a calendar app is installed
    property var plugins: ["pimevents"]  // Plasma calendar plugins to take events from
    property bool use24h: false
    signal settingsRequested()
    signal appRequested()

    readonly property date shown: new Date(today.getFullYear(), today.getMonth() + monthOffset, 1)
    readonly property int firstDay: Qt.locale().firstDayOfWeek   // 0 = Sunday … 6 = Saturday
    readonly property int cell: 38
    function reset() { monthOffset = 0; selected = today; view = "month" }

    // ---- events ----
    PlasmaCalendar.EventPluginsManager {
        id: eventPlugins
        enabledPlugins: cal.plugins
    }
    // the month shown (its six weeks), and next month (for the upcoming two weeks)
    PlasmaCalendar.Calendar {
        id: monthData
        days: 7; weeks: 6
        firstDayOfWeek: cal.firstDay
        today: cal.today
        displayedDate: cal.shown
    }
    PlasmaCalendar.Calendar {
        id: nextData
        days: 7; weeks: 6
        firstDayOfWeek: cal.firstDay
        today: cal.today
        displayedDate: new Date(cal.today.getFullYear(), cal.today.getMonth() + 1, 1)
    }
    PlasmaCalendar.Calendar {    // this month, always (the upcoming list starts today)
        id: thisData
        days: 7; weeks: 6
        firstDayOfWeek: cal.firstDay
        today: cal.today
        displayedDate: new Date(cal.today.getFullYear(), cal.today.getMonth(), 1)
    }
    Component.onCompleted: {
        monthData.daysModel.setPluginsManager(eventPlugins)
        nextData.daysModel.setPluginsManager(eventPlugins)
        thisData.daysModel.setPluginsManager(eventPlugins)
    }
    // bumps when any of them gets new events (lookups below re-run)
    property int revision: 0
    Connections { target: monthData.daysModel; function onDataChanged() { cal.revision++ } function onModelReset() { cal.revision++ } function onAgendaUpdated() { cal.revision++ } ignoreUnknownSignals: true }
    Connections { target: nextData.daysModel; function onDataChanged() { cal.revision++ } function onModelReset() { cal.revision++ } function onAgendaUpdated() { cal.revision++ } ignoreUnknownSignals: true }
    Connections { target: thisData.daysModel; function onDataChanged() { cal.revision++ } function onModelReset() { cal.revision++ } function onAgendaUpdated() { cal.revision++ } ignoreUnknownSignals: true }

    // a day's events, from whichever loaded month has that day; sorted (all-day first, then by time)
    function eventsOn(date) {
        revision
        let list = []
        for (const source of [monthData, thisData, nextData]) {
            const found = source.daysModel.eventsForDate(date)
            if (found && found.length) { list = found; break }
        }
        // the same event can come through more than once (each loaded month asks the plugins): once each
        const seen = {}
        const unique = Array.from(list).filter(e => {
            const key = e.title + "|" + (e.startDateTime ? e.startDateTime.getTime() : "") + "|" + e.isAllDay
            if (seen[key]) return false
            seen[key] = true
            return true
        })
        return unique.sort((a, b) => (b.isAllDay - a.isAllDay) || (a.startDateTime - b.startDateTime))
    }
    function timeOf(ev) {
        if (ev.isAllDay) return "All day"
        return Qt.formatTime(ev.startDateTime, use24h ? "HH:mm" : "h:mm AP")
    }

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
    // one event: a color bar, its title and its time
    component EventRow: RowLayout {
        id: er
        property var event
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        spacing: 8
        Rectangle {
            Layout.preferredWidth: 3
            Layout.preferredHeight: 28
            radius: 1.5
            color: er.event.eventColor && er.event.eventColor !== "" ? er.event.eventColor : Kirigami.Theme.highlightColor
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label { Layout.fillWidth: true; text: er.event.title; elide: Text.ElideRight }
            Label {
                Layout.fillWidth: true
                text: cal.timeOf(er.event)
                opacity: 0.6
                font.pointSize: Kirigami.Theme.smallFont.pointSize
            }
        }
    }

    Item { Layout.preferredWidth: 7 * cell; implicitHeight: 0; Layout.bottomMargin: -10 }   // the month's width, in both views

    // today, in full
    Label {
        Layout.leftMargin: 4
        text: Qt.formatDate(cal.today, "dddd, MMMM d, yyyy")
        font.weight: Font.DemiBold
    }

    // the views
    Row {
        Layout.alignment: Qt.AlignHCenter
        spacing: 2
        Repeater {
            model: [["month", "Month"], ["upcoming", "Upcoming"]]
            Item {
                required property var modelData
                readonly property bool current: cal.view === modelData[0]
                width: tabLabel.implicitWidth + 28
                height: 26
                Rectangle { anchors.fill: parent; radius: 13; color: Kirigami.Theme.textColor
                            opacity: parent.current ? 0.16 : (tabMouse.containsMouse ? 0.08 : 0) }
                Label { id: tabLabel; anchors.centerIn: parent; text: parent.modelData[1]; opacity: parent.current ? 1 : 0.7 }
                MouseArea { id: tabMouse; anchors.fill: parent; hoverEnabled: true; onClicked: cal.view = parent.modelData[0] }
            }
        }
    }

    // ================= Month =================
    // the month shown, with arrows (and a way back to this month)
    RowLayout {
        visible: cal.view === "month"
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
            MouseArea { id: todayMouse; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: { cal.monthOffset = 0; cal.selected = cal.today } }
        }
        RoundIcon { icon: "pan-start-symbolic"; onClicked: cal.monthOffset-- }
        Item { implicitWidth: 2 }
        RoundIcon { icon: "pan-end-symbolic"; onClicked: cal.monthOffset++ }
    }

    // the days
    Grid {
        id: grid
        visible: cal.view === "month"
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
                readonly property bool isSelected: date.toDateString() === cal.selected.toDateString()
                readonly property bool hasEvents: cal.eventsOn(date).length > 0
                width: cal.cell; height: 36
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 1
                    width: 30; height: 30; radius: 15
                    color: day.isToday ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                    opacity: day.isToday ? 1 : day.isSelected ? 0.16 : (dayMouse.containsMouse ? 0.10 : 0)
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 1
                    height: 30
                    verticalAlignment: Text.AlignVCenter
                    text: day.date.getDate()
                    color: day.isToday ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                    opacity: day.inMonth ? 1 : 0.35
                    font.weight: day.isToday ? Font.DemiBold : Font.Normal
                }
                Rectangle {   // has events
                    visible: day.hasEvents
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 32
                    width: 4; height: 4; radius: 2
                    color: Kirigami.Theme.textColor
                    opacity: day.inMonth ? 0.7 : 0.3
                }
                MouseArea { id: dayMouse; anchors.fill: parent; hoverEnabled: true; onClicked: cal.selected = day.date }
            }
        }
    }

    // the selected day's events
    ColumnLayout {
        visible: cal.view === "month"
        Layout.fillWidth: true
        spacing: 6
        readonly property var events: cal.eventsOn(cal.selected)
        Label {
            Layout.leftMargin: 4
            text: cal.selected.toDateString() === cal.today.toDateString() ? "Today" : Qt.formatDate(cal.selected, "dddd, MMMM d")
            opacity: 0.6
            font.pointSize: Kirigami.Theme.smallFont.pointSize
        }
        Repeater {
            model: parent.events
            EventRow { required property var modelData; event: modelData }
        }
        Label {
            visible: parent.events.length === 0
            Layout.leftMargin: 4
            text: "No events"
            opacity: 0.6
        }
    }

    // ================= Upcoming =================
    ColumnLayout {
        id: upcoming
        visible: cal.view === "upcoming"
        Layout.fillWidth: true
        spacing: 6
        // the next 14 days that have events: [{ date, events }]
        readonly property var days: {
            const out = []
            for (let i = 0; i < 14; ++i) {
                const d = new Date(cal.today.getFullYear(), cal.today.getMonth(), cal.today.getDate() + i)
                const evs = cal.eventsOn(d)
                if (evs.length) out.push({ date: d, events: evs })
            }
            return out
        }
        Repeater {
            model: upcoming.days
            ColumnLayout {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 4
                Label {
                    Layout.leftMargin: 4
                    Layout.topMargin: index > 0 ? 4 : 0
                    text: modelData.date.toDateString() === cal.today.toDateString() ? "Today"
                        : Qt.formatDate(modelData.date, "dddd, MMMM d")
                    opacity: 0.6
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                }
                Repeater {
                    model: modelData.events
                    EventRow { required property var modelData; event: modelData }
                }
            }
        }
        Label {
            visible: upcoming.days.length === 0
            Layout.leftMargin: 4
            text: "Nothing in the next two weeks"
            opacity: 0.6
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

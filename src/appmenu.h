// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The active app's menu bar (File, Edit, …), read over D-Bus with the DBusMenu protocol
// (com.canonical.dbusmenu), the same way Plasma's Global Menu widget gets it. KWin tells us
// which D-Bus service and object path belong to the active window (TaskManager's
// ApplicationMenuServiceName / ApplicationMenuObjectPath roles); QML passes them in here.
//
// Menu items reach QML as plain maps:
//   { id, label, enabled, visible, separator, icon, shortcut, toggle ("" | "checkmark" | "radio"),
//     checked, submenu }
#pragma once

#include <QHash>
#include <QObject>
#include <QString>
#include <QVariantList>

class QDBusMessage;
class QTimer;

// one entry of an app's menu, with what's under it (com.canonical.dbusmenu's layout)
struct AppMenuNode {
    int id = 0;
    QVariantMap props;
    QList<AppMenuNode> children;
};

class AppMenu : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList topLevel READ topLevel NOTIFY topLevelChanged)

public:
    explicit AppMenu(QObject *parent = nullptr);

    QVariantList topLevel() const { return m_topLevel; }

    // The menu to show: the active window's (empty strings = none)
    Q_INVOKABLE void setTarget(const QString &service, const QString &path);
    // The entries of a menu (its children), after letting the app fill it in (AboutToShow)
    Q_INVOKABLE QVariantList children(int id);
    // A click on an entry
    Q_INVOKABLE void activate(int id);
    // A menu was opened / closed (some apps build menus lazily, or track this)
    Q_INVOKABLE void opened(int id);
    Q_INVOKABLE void closed(int id);

Q_SIGNALS:
    void topLevelChanged();
    // the app changed the entries of menu `id` (if it's open, ask for its children again)
    void menuChanged(int id);

private Q_SLOTS:
    void onLayoutUpdated(uint revision, int parent);
    void onItemsPropertiesUpdated(const QDBusMessage &message);

private:
    void refreshTopLevel();
    // fetches menu `id` and everything under it (in the background), into m_cache
    void fetch(int id, bool announce);
    void store(const AppMenuNode &node, bool announce);
    void sendEvent(int id, const QString &event);
    void connectSignals(bool on);

    QString m_service;
    QString m_path;
    QVariantList m_topLevel;
    // every menu's entries, as last fetched: menus open from here at once, never waiting on the app
    QHash<int, QVariantList> m_cache;
    QTimer *m_refresh = nullptr;
};

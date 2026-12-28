// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
#include "appmenu.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QDateTime>
#include <QKeySequence>
#include <QTimer>

namespace
{
const auto kIface = QStringLiteral("com.canonical.dbusmenu");


// One layout entry: (i a{sv} av), the children each wrapped in a variant
AppMenuNode readNode(const QDBusArgument &arg)
{
    AppMenuNode n;
    arg.beginStructure();
    arg >> n.id >> n.props;
    arg.beginArray();
    while (!arg.atEnd()) {
        QDBusVariant v;
        arg >> v;
        const QVariant inner = v.variant();
        if (inner.canConvert<QDBusArgument>()) {
            n.children << readNode(inner.value<QDBusArgument>());
        }
    }
    arg.endArray();
    arg.endStructure();
    return n;
}

// "_Open" -> "Open" (a single underscore marks the keyboard mnemonic; "__" is a real underscore)
QString plainLabel(const QString &label)
{
    QString out;
    out.reserve(label.size());
    for (int i = 0; i < label.size(); ++i) {
        if (label[i] == QLatin1Char('_')) {
            if (i + 1 < label.size() && label[i + 1] == QLatin1Char('_')) {
                out += QLatin1Char('_');
                ++i;
            }
            continue;
        }
        out += label[i];
    }
    return out;
}

// [["Control", "Shift", "s"]] -> "Ctrl+Shift+S" (only the first chord is shown)
QString shortcutText(const QVariant &value)
{
    if (!value.canConvert<QDBusArgument>()) {
        return {};
    }
    const QDBusArgument arg = value.value<QDBusArgument>();
    QList<QStringList> chords;
    arg.beginArray();
    while (!arg.atEnd()) {
        QStringList keys;
        arg >> keys;
        chords << keys;
    }
    arg.endArray();
    if (chords.isEmpty() || chords.first().isEmpty()) {
        return {};
    }
    QStringList keys = chords.first();
    for (QString &k : keys) {
        if (k == QLatin1String("Control")) k = QStringLiteral("Ctrl");
        else if (k == QLatin1String("Super")) k = QStringLiteral("Meta");
    }
    return QKeySequence::fromString(keys.join(QLatin1Char('+'))).toString(QKeySequence::NativeText);
}

QVariantMap toItem(const AppMenuNode &n)
{
    const QVariantMap &p = n.props;
    QString icon = p.value(QStringLiteral("icon-name")).toString();
    const QByteArray iconData = p.value(QStringLiteral("icon-data")).toByteArray();
    if (icon.isEmpty() && !iconData.isEmpty()) {
        icon = QStringLiteral("data:image/png;base64,") + QString::fromLatin1(iconData.toBase64());
    }
    return {
        {QStringLiteral("id"), n.id},
        {QStringLiteral("label"), plainLabel(p.value(QStringLiteral("label")).toString())},
        {QStringLiteral("enabled"), p.value(QStringLiteral("enabled"), true).toBool()},
        {QStringLiteral("visible"), p.value(QStringLiteral("visible"), true).toBool()},
        {QStringLiteral("separator"), p.value(QStringLiteral("type")).toString() == QLatin1String("separator")},
        {QStringLiteral("icon"), icon},
        {QStringLiteral("shortcut"), shortcutText(p.value(QStringLiteral("shortcut")))},
        {QStringLiteral("toggle"), p.value(QStringLiteral("toggle-type")).toString()},
        {QStringLiteral("checked"), p.value(QStringLiteral("toggle-state")).toInt() == 1},
        {QStringLiteral("submenu"), p.value(QStringLiteral("children-display")).toString() == QLatin1String("submenu") || !n.children.isEmpty()},
    };
}

QVariantList toItems(const QList<AppMenuNode> &nodes)
{
    QVariantList list;
    bool lastWasSeparator = true;   // no separator at the top, and never two in a row
    for (const AppMenuNode &n : nodes) {
        QVariantMap item = toItem(n);
        if (!item.value(QStringLiteral("visible")).toBool()) {
            continue;
        }
        const bool sep = item.value(QStringLiteral("separator")).toBool();
        if (sep && lastWasSeparator) {
            continue;
        }
        lastWasSeparator = sep;
        list << item;
    }
    while (!list.isEmpty() && list.last().toMap().value(QStringLiteral("separator")).toBool()) {
        list.removeLast();
    }
    return list;
}

QDBusMessage layoutCall(const QString &service, const QString &path, int parent, int depth)
{
    auto msg = QDBusMessage::createMethodCall(service, path, kIface, QStringLiteral("GetLayout"));
    msg << parent << depth << QStringList();
    return msg;
}

bool readLayout(const QDBusMessage &reply, AppMenuNode &root)
{
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().size() < 2) {
        return false;
    }
    root = readNode(reply.arguments().at(1).value<QDBusArgument>());
    return true;
}
}

AppMenu::AppMenu(QObject *parent)
    : QObject(parent)
    , m_refresh(new QTimer(this))
{
    m_refresh->setSingleShot(true);
    m_refresh->setInterval(30);
    connect(m_refresh, &QTimer::timeout, this, &AppMenu::refreshTopLevel);
}

void AppMenu::connectSignals(bool on)
{
    if (m_service.isEmpty()) {
        return;
    }
    auto bus = QDBusConnection::sessionBus();
    if (on) {
        bus.connect(m_service, m_path, kIface, QStringLiteral("LayoutUpdated"), this, SLOT(onLayoutUpdated(uint, int)));
        bus.connect(m_service, m_path, kIface, QStringLiteral("ItemsPropertiesUpdated"), this, SLOT(onItemsPropertiesUpdated(QDBusMessage)));
    } else {
        bus.disconnect(m_service, m_path, kIface, QStringLiteral("LayoutUpdated"), this, SLOT(onLayoutUpdated(uint, int)));
        bus.disconnect(m_service, m_path, kIface, QStringLiteral("ItemsPropertiesUpdated"), this, SLOT(onItemsPropertiesUpdated(QDBusMessage)));
    }
}

void AppMenu::setTarget(const QString &service, const QString &path)
{
    if (service == m_service && path == m_path) {
        return;
    }
    connectSignals(false);
    m_service = service;
    m_path = path;
    m_cache.clear();
    connectSignals(true);
    if (m_service.isEmpty() || m_path.isEmpty()) {
        m_topLevel.clear();
        Q_EMIT topLevelChanged();
        return;
    }
    // Some apps only fill in their menu bar once asked (Qt apps do on AboutToShow of the root)
    auto about = QDBusMessage::createMethodCall(m_service, m_path, kIface, QStringLiteral("AboutToShow"));
    about << 0;
    QDBusConnection::sessionBus().asyncCall(about);
    refreshTopLevel();
}

void AppMenu::refreshTopLevel()
{
    fetch(0, true);
}

// a menu and everything under it, fetched in the background (the whole menu bar for 0)
void AppMenu::fetch(int id, bool announce)
{
    if (m_service.isEmpty()) {
        return;
    }
    const QString service = m_service;
    const QString path = m_path;
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(layoutCall(service, path, id, -1), 1500), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, service, path, announce] {
        watcher->deleteLater();
        if (service != m_service || path != m_path) {
            return;   // the active window changed meanwhile
        }
        AppMenuNode root;
        if (readLayout(watcher->reply(), root)) {
            store(root, announce);
        }
    });
}

// keeps each menu's entries; tells an open menu when its entries changed
void AppMenu::store(const AppMenuNode &node, bool announce)
{
    const QVariantList items = toItems(node.children);
    if (node.id == 0) {
        if (items != m_topLevel) {
            m_topLevel = items;
            Q_EMIT topLevelChanged();
        }
    }
    if (!node.children.isEmpty() || m_cache.contains(node.id)) {
        const bool changed = m_cache.value(node.id) != items;
        m_cache.insert(node.id, items);
        if (changed && announce && node.id != 0) {
            Q_EMIT menuChanged(node.id);
        }
    }
    for (const AppMenuNode &child : node.children) {
        if (!child.children.isEmpty()) {
            store(child, announce);
        }
    }
}

QVariantList AppMenu::children(int id)
{
    if (m_service.isEmpty()) {
        return {};
    }
    // let the app fill it in (Qt apps do on AboutToShow), then fetch it again in the background:
    // the menu opens at once from what we have and updates if it changed
    auto about = QDBusMessage::createMethodCall(m_service, m_path, kIface, QStringLiteral("AboutToShow"));
    about << id;
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(about, 500), this);
    const QString service = m_service;
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, id, service] {
        watcher->deleteLater();
        if (service == m_service) {
            fetch(id, true);
        }
    });
    return m_cache.value(id);
}

void AppMenu::sendEvent(int id, const QString &event)
{
    if (m_service.isEmpty()) {
        return;
    }
    auto msg = QDBusMessage::createMethodCall(m_service, m_path, kIface, QStringLiteral("Event"));
    msg << id << event << QVariant::fromValue(QDBusVariant(QString())) << uint(QDateTime::currentSecsSinceEpoch());
    QDBusConnection::sessionBus().asyncCall(msg);
}

void AppMenu::activate(int id)
{
    sendEvent(id, QStringLiteral("clicked"));
}

void AppMenu::opened(int id)
{
    sendEvent(id, QStringLiteral("opened"));
}

void AppMenu::closed(int id)
{
    sendEvent(id, QStringLiteral("closed"));
}

void AppMenu::onLayoutUpdated(uint, int parent)
{
    if (parent == 0) {
        m_refresh->start();
    } else {
        fetch(parent, true);   // (an open menu updates when it's in)
    }
}

void AppMenu::onItemsPropertiesUpdated(const QDBusMessage &)
{
    // labels / enabled states changed: the menu bar may show some of them
    m_refresh->start();
}

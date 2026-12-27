// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
#include "bluetooth.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QDBusVariant>
#include <QTimer>
#include <algorithm>

using InterfaceMap = QMap<QString, QVariantMap>;
using ManagedObjects = QMap<QDBusObjectPath, InterfaceMap>;
Q_DECLARE_METATYPE(InterfaceMap)
Q_DECLARE_METATYPE(ManagedObjects)

namespace
{
const auto kBluez = QStringLiteral("org.bluez");
const auto kProps = QStringLiteral("org.freedesktop.DBus.Properties");
const auto kObjectManager = QStringLiteral("org.freedesktop.DBus.ObjectManager");
}

Bluetooth::Bluetooth(QObject *parent)
    : QObject(parent)
    , m_refresh(new QTimer(this))
{
    qDBusRegisterMetaType<InterfaceMap>();
    qDBusRegisterMetaType<ManagedObjects>();

    m_refresh->setSingleShot(true);
    m_refresh->setInterval(100);
    connect(m_refresh, &QTimer::timeout, this, &Bluetooth::refresh);

    // any change from BlueZ: read it all again (devices are few; this keeps it simple)
    auto bus = QDBusConnection::systemBus();
    bus.connect(kBluez, QString(), kProps, QStringLiteral("PropertiesChanged"), this, SLOT(scheduleRefresh()));
    bus.connect(kBluez, QStringLiteral("/"), kObjectManager, QStringLiteral("InterfacesAdded"), this, SLOT(scheduleRefresh()));
    bus.connect(kBluez, QStringLiteral("/"), kObjectManager, QStringLiteral("InterfacesRemoved"), this, SLOT(scheduleRefresh()));
    refresh();
}

void Bluetooth::scheduleRefresh()
{
    m_refresh->start();
}

int Bluetooth::connectedCount() const
{
    return int(std::count_if(m_devices.cbegin(), m_devices.cend(), [](const QVariant &d) {
        return d.toMap().value(QStringLiteral("connected")).toBool();
    }));
}

void Bluetooth::refresh()
{
    auto msg = QDBusMessage::createMethodCall(kBluez, QStringLiteral("/"), kObjectManager, QStringLiteral("GetManagedObjects"));
    const QDBusReply<ManagedObjects> reply = QDBusConnection::systemBus().call(msg, QDBus::Block, 800);
    m_adapter.clear();
    m_on = false;
    m_devices.clear();
    if (reply.isValid()) {
        const ManagedObjects objects = reply.value();
        for (auto it = objects.cbegin(); it != objects.cend(); ++it) {
            const QVariantMap adapter = it.value().value(QStringLiteral("org.bluez.Adapter1"));
            if (!adapter.isEmpty() && m_adapter.isEmpty()) {
                m_adapter = it.key().path();
                m_on = adapter.value(QStringLiteral("Powered")).toBool();
            }
        }
        for (auto it = objects.cbegin(); it != objects.cend(); ++it) {
            const QVariantMap d = it.value().value(QStringLiteral("org.bluez.Device1"));
            if (d.isEmpty() || !d.value(QStringLiteral("Paired")).toBool()) {
                continue;   // only devices you've paired, like Plasma and GNOME show
            }
            const QString path = it.key().path();
            const bool connected = d.value(QStringLiteral("Connected")).toBool();
            if (connected) {
                m_connecting.remove(path);
            }
            const QVariantMap battery = it.value().value(QStringLiteral("org.bluez.Battery1"));
            m_devices << QVariantMap{
                {QStringLiteral("path"), path},
                {QStringLiteral("name"), d.value(QStringLiteral("Alias"), d.value(QStringLiteral("Name"))).toString()},
                {QStringLiteral("icon"), d.value(QStringLiteral("Icon"), QStringLiteral("network-bluetooth")).toString()},
                {QStringLiteral("connected"), connected},
                {QStringLiteral("connecting"), m_connecting.contains(path)},
                {QStringLiteral("battery"), battery.isEmpty() ? -1 : battery.value(QStringLiteral("Percentage")).toInt()},
            };
        }
    }
    std::sort(m_devices.begin(), m_devices.end(), [](const QVariant &a, const QVariant &b) {
        const QVariantMap x = a.toMap(), y = b.toMap();
        const bool cx = x.value(QStringLiteral("connected")).toBool(), cy = y.value(QStringLiteral("connected")).toBool();
        if (cx != cy) {
            return cx;
        }
        return x.value(QStringLiteral("name")).toString().localeAwareCompare(y.value(QStringLiteral("name")).toString()) < 0;
    });
    Q_EMIT changed();
}

void Bluetooth::setOn(bool on)
{
    if (m_adapter.isEmpty() || on == m_on) {
        return;
    }
    auto msg = QDBusMessage::createMethodCall(kBluez, m_adapter, kProps, QStringLiteral("Set"));
    msg << QStringLiteral("org.bluez.Adapter1") << QStringLiteral("Powered") << QVariant::fromValue(QDBusVariant(on));
    QDBusConnection::systemBus().asyncCall(msg);
    m_on = on;   // (confirmed when BlueZ reports the change)
    Q_EMIT changed();
}

void Bluetooth::toggleDevice(const QString &path)
{
    bool connected = false;
    for (const QVariant &v : std::as_const(m_devices)) {
        if (v.toMap().value(QStringLiteral("path")).toString() == path) {
            connected = v.toMap().value(QStringLiteral("connected")).toBool();
        }
    }
    if (!connected && !m_on) {
        setOn(true);   // connecting needs Bluetooth on
    }
    auto msg = QDBusMessage::createMethodCall(kBluez, path, QStringLiteral("org.bluez.Device1"),
                                              connected ? QStringLiteral("Disconnect") : QStringLiteral("Connect"));
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 30000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, path] {
        watcher->deleteLater();
        m_connecting.remove(path);   // done, or failed
        scheduleRefresh();
    });
    if (!connected) {
        m_connecting.insert(path);
    }
    refresh();
}

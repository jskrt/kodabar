// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
#include "battery.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QTimer>

namespace
{
const auto kUPower = QStringLiteral("org.freedesktop.UPower");
const auto kDisplayDevice = QStringLiteral("/org/freedesktop/UPower/devices/DisplayDevice");
const auto kProps = QStringLiteral("org.freedesktop.DBus.Properties");
}

Battery::Battery(QObject *parent)
    : QObject(parent)
    , m_refresh(new QTimer(this))
{
    m_refresh->setSingleShot(true);
    m_refresh->setInterval(100);
    connect(m_refresh, &QTimer::timeout, this, &Battery::refresh);
    QDBusConnection::systemBus().connect(kUPower, kDisplayDevice, kProps, QStringLiteral("PropertiesChanged"), this, SLOT(scheduleRefresh()));
    refresh();
}

void Battery::scheduleRefresh()
{
    m_refresh->start();
}

void Battery::refresh()
{
    auto msg = QDBusMessage::createMethodCall(kUPower, kDisplayDevice, kProps, QStringLiteral("GetAll"));
    msg << QStringLiteral("org.freedesktop.UPower.Device");
    const QDBusReply<QVariantMap> reply = QDBusConnection::systemBus().call(msg, QDBus::Block, 500);
    const QVariantMap p = reply.isValid() ? reply.value() : QVariantMap();
    // Type 2 = battery (the display device is "unknown" on a desktop without one)
    m_present = p.value(QStringLiteral("IsPresent")).toBool() && p.value(QStringLiteral("Type")).toUInt() == 2;
    m_percent = qRound(p.value(QStringLiteral("Percentage")).toDouble());
    m_state = int(p.value(QStringLiteral("State")).toUInt());
    m_seconds = m_state == 1 ? p.value(QStringLiteral("TimeToFull")).toLongLong() : p.value(QStringLiteral("TimeToEmpty")).toLongLong();
    Q_EMIT changed();
}

QString Battery::icon() const
{
    // battery-040-symbolic, battery-080-charging-symbolic, … (in steps of 10)
    const int level = qBound(0, (m_percent + 5) / 10 * 10, 100);
    return QStringLiteral("battery-%1%2-symbolic").arg(level, 3, 10, QLatin1Char('0')).arg(pluggedIn() ? QStringLiteral("-charging") : QString());
}

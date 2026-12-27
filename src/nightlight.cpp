// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
#include "nightlight.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusReply>
#include <QTimer>

namespace
{
const auto kKWin = QStringLiteral("org.kde.KWin");
const auto kPath = QStringLiteral("/org/kde/KWin/NightLight");
const auto kIface = QStringLiteral("org.kde.KWin.NightLight");
const auto kProps = QStringLiteral("org.freedesktop.DBus.Properties");
}

NightLight::NightLight(QObject *parent)
    : QObject(parent)
    , m_refresh(new QTimer(this))
{
    m_refresh->setSingleShot(true);
    m_refresh->setInterval(100);
    connect(m_refresh, &QTimer::timeout, this, &NightLight::refresh);
    QDBusConnection::sessionBus().connect(kKWin, kPath, kProps, QStringLiteral("PropertiesChanged"), this, SLOT(scheduleRefresh()));
    refresh();
}

NightLight::~NightLight()
{
    setOn(true);   // don't leave it paused
}

void NightLight::scheduleRefresh()
{
    m_refresh->start();
}

void NightLight::refresh()
{
    auto msg = QDBusMessage::createMethodCall(kKWin, kPath, kProps, QStringLiteral("GetAll"));
    msg << kIface;
    const QDBusReply<QVariantMap> reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 500);
    const QVariantMap p = reply.isValid() ? reply.value() : QVariantMap();
    m_available = p.value(QStringLiteral("available")).toBool();
    m_enabled = p.value(QStringLiteral("enabled")).toBool();
    m_inhibited = p.value(QStringLiteral("inhibited")).toBool();
    m_current = p.value(QStringLiteral("currentTemperature"), 6500).toUInt();
    m_day = 6500;   // KWin's daylight temperature (no tint)
    Q_EMIT changed();
}

void NightLight::setOn(bool on)
{
    auto bus = QDBusConnection::sessionBus();
    if (!on && m_cookie == 0) {
        const QDBusReply<uint> reply = bus.call(QDBusMessage::createMethodCall(kKWin, kPath, kIface, QStringLiteral("inhibit")), QDBus::Block, 500);
        if (reply.isValid()) {
            m_cookie = reply.value();
        }
    } else if (on && m_cookie != 0) {
        auto msg = QDBusMessage::createMethodCall(kKWin, kPath, kIface, QStringLiteral("uninhibit"));
        msg << m_cookie;
        bus.asyncCall(msg);
        m_cookie = 0;
    }
    scheduleRefresh();
}

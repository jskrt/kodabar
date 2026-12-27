// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
#include "brightness.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusReply>
#include <QDBusVariant>

namespace
{
const auto kService = QStringLiteral("org.kde.ScreenBrightness");
const auto kPath = QStringLiteral("/org/kde/ScreenBrightness");
const auto kDisplayIface = QStringLiteral("org.kde.ScreenBrightness.Display");
const auto kProps = QStringLiteral("org.freedesktop.DBus.Properties");
constexpr uint kSuppressIndicator = 0x1;   // PowerDevil: don't show the on-screen popup

QVariantMap getAll(const QString &path, const QString &iface)
{
    auto msg = QDBusMessage::createMethodCall(kService, path, kProps, QStringLiteral("GetAll"));
    msg << iface;
    const QDBusReply<QVariantMap> reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 500);
    return reply.isValid() ? reply.value() : QVariantMap();
}
}

Brightness::Brightness(QObject *parent)
    : QObject(parent)
{
    auto bus = QDBusConnection::sessionBus();
    bus.connect(kService, kPath, kService, QStringLiteral("BrightnessChanged"), this, SLOT(onBrightnessChanged(QString, int, QString, QString)));
    bus.connect(kService, kPath, kService, QStringLiteral("BrightnessRangeChanged"), this, SLOT(onBrightnessRangeChanged(QString, int, int)));
    bus.connect(kService, kPath, kService, QStringLiteral("DisplayAdded"), this, SLOT(pickDisplay()));
    bus.connect(kService, kPath, kService, QStringLiteral("DisplayRemoved"), this, SLOT(pickDisplay()));
    pickDisplay();
}

void Brightness::pickDisplay()
{
    const QStringList names = getAll(kPath, kService).value(QStringLiteral("DisplaysDBusNames")).toStringList();
    m_display.clear();
    for (const QString &name : names) {
        const QVariantMap p = getAll(kPath + QLatin1Char('/') + name, kDisplayIface);
        const bool internal = p.value(QStringLiteral("IsInternal")).toBool();
        if (m_display.isEmpty() || internal) {
            m_display = name;
            m_value = p.value(QStringLiteral("Brightness")).toInt();
            m_max = p.value(QStringLiteral("MaxBrightness")).toInt();
            if (internal) {
                break;
            }
        }
    }
    Q_EMIT changed();
}

void Brightness::onBrightnessChanged(const QString &display, int value, const QString &sourceClient, const QString &)
{
    if (display != m_display) {
        return;
    }
    m_value = value;
    Q_EMIT changed();
    if (sourceClient != QDBusConnection::sessionBus().baseService()) {
        Q_EMIT changedElsewhere();
    }
}

void Brightness::onBrightnessRangeChanged(const QString &display, int max, int value)
{
    if (display == m_display) {
        m_max = max;
        m_value = value;
        Q_EMIT changed();
    }
}

void Brightness::set(qreal level)
{
    if (!available()) {
        return;
    }
    const int value = qBound(1, qRound(level * m_max), m_max);
    if (value == m_value) {
        return;
    }
    m_value = value;
    Q_EMIT changed();
    auto msg = QDBusMessage::createMethodCall(kService, kPath + QLatin1Char('/') + m_display, kDisplayIface, QStringLiteral("SetBrightness"));
    msg << value << kSuppressIndicator;
    QDBusConnection::sessionBus().asyncCall(msg);
}

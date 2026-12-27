// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
#include "devices.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QDesktopServices>
#include <QLocale>
#include <QTimer>
#include <QUrl>

using InterfaceMap = QMap<QString, QVariantMap>;
using ManagedObjects = QMap<QDBusObjectPath, InterfaceMap>;
Q_DECLARE_METATYPE(InterfaceMap)
Q_DECLARE_METATYPE(ManagedObjects)

namespace
{
const auto kUDisks = QStringLiteral("org.freedesktop.UDisks2");
const auto kRoot = QStringLiteral("/org/freedesktop/UDisks2");
const auto kFs = QStringLiteral("org.freedesktop.UDisks2.Filesystem");
const auto kBlock = QStringLiteral("org.freedesktop.UDisks2.Block");
const auto kDrive = QStringLiteral("org.freedesktop.UDisks2.Drive");

// MountPoints: aay (NUL-terminated byte strings)
QStringList mountPoints(const QVariant &value)
{
    QStringList out;
    if (!value.canConvert<QDBusArgument>()) {
        return out;
    }
    const QDBusArgument arg = value.value<QDBusArgument>();
    arg.beginArray();
    while (!arg.atEnd()) {
        QByteArray b;
        arg >> b;
        if (b.endsWith('\0')) {
            b.chop(1);
        }
        out << QString::fromUtf8(b);
    }
    arg.endArray();
    return out;
}

QDBusMessage fsCall(const QString &path, const QString &method)
{
    auto msg = QDBusMessage::createMethodCall(kUDisks, path, kFs, method);
    msg << QVariantMap();   // options
    return msg;
}
}

Devices::Devices(QObject *parent)
    : QObject(parent)
    , m_refresh(new QTimer(this))
{
    qDBusRegisterMetaType<InterfaceMap>();
    qDBusRegisterMetaType<ManagedObjects>();
    m_refresh->setSingleShot(true);
    m_refresh->setInterval(300);   // (devices come in a burst of changes)
    connect(m_refresh, &QTimer::timeout, this, &Devices::refresh);

    auto bus = QDBusConnection::systemBus();
    bus.connect(kUDisks, kRoot, QStringLiteral("org.freedesktop.DBus.ObjectManager"), QStringLiteral("InterfacesAdded"), this, SLOT(scheduleRefresh()));
    bus.connect(kUDisks, kRoot, QStringLiteral("org.freedesktop.DBus.ObjectManager"), QStringLiteral("InterfacesRemoved"), this, SLOT(scheduleRefresh()));
    bus.connect(kUDisks, QString(), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"), this, SLOT(scheduleRefresh()));
    refresh();
    m_started = true;
}

void Devices::scheduleRefresh()
{
    m_refresh->start();
}

void Devices::refresh()
{
    auto msg = QDBusMessage::createMethodCall(kUDisks, kRoot, QStringLiteral("org.freedesktop.DBus.ObjectManager"), QStringLiteral("GetManagedObjects"));
    const QDBusReply<ManagedObjects> reply = QDBusConnection::systemBus().call(msg, QDBus::Block, 2000);
    if (!reply.isValid()) {
        return;
    }
    const ManagedObjects objects = reply.value();
    QVariantList list;
    QSet<QString> seen;
    for (auto it = objects.cbegin(); it != objects.cend(); ++it) {
        const InterfaceMap &ifaces = it.value();
        const QVariantMap block = ifaces.value(kBlock);
        const bool hasFs = ifaces.contains(kFs);
        const bool encrypted = ifaces.contains(QStringLiteral("org.freedesktop.UDisks2.Encrypted"));
        if (block.isEmpty() || (!hasFs && !encrypted)) {
            continue;
        }
        if (block.value(QStringLiteral("HintIgnore")).toBool() || block.value(QStringLiteral("HintSystem")).toBool()) {
            continue;   // the computer's own disks
        }
        const QString drivePath = block.value(QStringLiteral("Drive")).value<QDBusObjectPath>().path();
        const QVariantMap drive = objects.value(QDBusObjectPath(drivePath)).value(kDrive);
        const QString bus = drive.value(QStringLiteral("ConnectionBus")).toString();
        if (!drive.value(QStringLiteral("Removable")).toBool() && bus != QLatin1String("usb") && bus != QLatin1String("sdio")) {
            continue;   // only removable things
        }
        const QStringList mounts = hasFs ? mountPoints(ifaces.value(kFs).value(QStringLiteral("MountPoints"))) : QStringList();
        QString label = block.value(QStringLiteral("HintName")).toString();
        if (label.isEmpty()) label = block.value(QStringLiteral("IdLabel")).toString();
        if (label.isEmpty()) label = (drive.value(QStringLiteral("Vendor")).toString() + QLatin1Char(' ') + drive.value(QStringLiteral("Model")).toString()).trimmed();
        const qulonglong size = block.value(QStringLiteral("Size")).toULongLong();
        if (label.isEmpty()) label = QLocale().formattedDataSize(qint64(size)) + QStringLiteral(" drive");
        QString icon = block.value(QStringLiteral("HintSymbolicIconName")).toString();
        if (icon.isEmpty()) {
            icon = bus == QLatin1String("sdio") || drive.value(QStringLiteral("Media")).toString().startsWith(QLatin1String("flash_sd"))
                       ? QStringLiteral("media-flash-sd-mmc-symbolic") : QStringLiteral("drive-removable-media-symbolic");
        }
        const QString path = it.key().path();
        seen.insert(path);
        list << QVariantMap{
            {QStringLiteral("path"), path},
            {QStringLiteral("drive"), drivePath},
            {QStringLiteral("label"), label},
            {QStringLiteral("size"), QLocale().formattedDataSize(qint64(size))},
            {QStringLiteral("mounted"), !mounts.isEmpty()},
            {QStringLiteral("mountPoint"), mounts.value(0)},
            {QStringLiteral("encrypted"), encrypted && !hasFs},
            {QStringLiteral("icon"), icon},
        };
        if (m_started && !m_known.contains(path)) {
            Q_EMIT deviceAdded(label);
        }
    }
    m_known = seen;
    if (list != m_devices) {
        m_devices = list;
        Q_EMIT changed();
    }
}

void Devices::mount(const QString &path)
{
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(fsCall(path, QStringLiteral("Mount")), 30000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        watcher->deleteLater();
        if (watcher->isError()) {
            Q_EMIT error(watcher->error().message());
        }
        scheduleRefresh();
    });
}

void Devices::open(const QString &path)
{
    for (const QVariant &v : std::as_const(m_devices)) {
        const QVariantMap d = v.toMap();
        if (d.value(QStringLiteral("path")).toString() != path) {
            continue;
        }
        if (d.value(QStringLiteral("encrypted")).toBool()) {
            // unlocking needs a password: the file manager asks for it
            QDesktopServices::openUrl(QUrl(QStringLiteral("file:///")));
            return;
        }
        if (d.value(QStringLiteral("mounted")).toBool()) {
            QDesktopServices::openUrl(QUrl::fromLocalFile(d.value(QStringLiteral("mountPoint")).toString()));
            return;
        }
        // mount, then open where it went
        auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(fsCall(path, QStringLiteral("Mount")), 30000), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
            watcher->deleteLater();
            const QDBusPendingReply<QString> reply = *watcher;
            if (reply.isError()) {
                Q_EMIT error(reply.error().message());
            } else {
                QDesktopServices::openUrl(QUrl::fromLocalFile(reply.value()));
            }
            scheduleRefresh();
        });
        return;
    }
}

void Devices::safelyRemove(const QString &path)
{
    QString drivePath;
    for (const QVariant &v : std::as_const(m_devices)) {
        if (v.toMap().value(QStringLiteral("path")).toString() == path) {
            drivePath = v.toMap().value(QStringLiteral("drive")).toString();
        }
    }
    if (drivePath.isEmpty()) {
        return;
    }
    // unmount every mounted file system on that drive (one by one, then remove the drive)
    auto bus = QDBusConnection::systemBus();
    QString failed;
    for (const QVariant &v : std::as_const(m_devices)) {
        const QVariantMap d = v.toMap();
        if (d.value(QStringLiteral("drive")).toString() == drivePath && d.value(QStringLiteral("mounted")).toBool()) {
            const QDBusMessage r = bus.call(fsCall(d.value(QStringLiteral("path")).toString(), QStringLiteral("Unmount")), QDBus::Block, 30000);
            if (r.type() == QDBusMessage::ErrorMessage) {
                failed = r.errorMessage();
            }
        }
    }
    if (!failed.isEmpty()) {
        Q_EMIT error(failed);   // (usually: something still has a file open on it)
        scheduleRefresh();
        return;
    }
    // power it off if it can be (USB sticks: safe to pull out), else eject the media
    auto get = QDBusMessage::createMethodCall(kUDisks, drivePath, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"));
    get << kDrive;
    const QDBusReply<QVariantMap> props = bus.call(get, QDBus::Block, 2000);
    const bool canPowerOff = props.isValid() && props.value().value(QStringLiteral("CanPowerOff")).toBool();
    auto msg = QDBusMessage::createMethodCall(kUDisks, drivePath, kDrive, canPowerOff ? QStringLiteral("PowerOff") : QStringLiteral("Eject"));
    msg << QVariantMap();
    bus.asyncCall(msg, 30000);
    scheduleRefresh();
}

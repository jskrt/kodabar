// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// Disks & devices (USB drives, SD cards, …), straight from UDisks: which removable file systems
// are there, mounted or not; mount / open / safely remove them.
//
// Devices reach QML as maps: { path (the block device's UDisks object), drive, label, size (text),
//   mounted, mountPoint, encrypted, icon }
#pragma once

#include <QObject>
#include <QSet>
#include <QVariantList>

class QTimer;

class Devices : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList devices READ devices NOTIFY changed)

public:
    explicit Devices(QObject *parent = nullptr);

    QVariantList devices() const { return m_devices; }

    // mounts it if needed, then opens it in the file manager
    Q_INVOKABLE void open(const QString &path);
    Q_INVOKABLE void mount(const QString &path);
    // unmounts everything on the device's drive, then ejects / powers it off: safe to unplug
    Q_INVOKABLE void safelyRemove(const QString &path);

Q_SIGNALS:
    void changed();
    void deviceAdded(const QString &label);   // plugged in (not at startup)
    void error(const QString &message);

private Q_SLOTS:
    void scheduleRefresh();

private:
    void refresh();
    QTimer *m_refresh = nullptr;
    QVariantList m_devices;
    QSet<QString> m_known;     // paths seen (to tell new devices)
    bool m_started = false;
};

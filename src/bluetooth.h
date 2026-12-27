// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// Bluetooth for the bar's dropdown, straight from BlueZ over D-Bus: the adapter (on/off) and
// your paired devices (connected or not, battery level), with connect / disconnect.
// (Plasma's BluezQt QML module doesn't start up outside plasmashell, so this talks to BlueZ itself.)
#pragma once

#include <QObject>
#include <QSet>
#include <QVariantList>

class QTimer;

class Bluetooth : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY changed)            // there's an adapter
    Q_PROPERTY(bool on READ on WRITE setOn NOTIFY changed)
    // paired devices, connected first: { path, name, icon, connected, connecting, battery (-1 = unknown) }
    Q_PROPERTY(QVariantList devices READ devices NOTIFY changed)
    Q_PROPERTY(int connectedCount READ connectedCount NOTIFY changed)

public:
    explicit Bluetooth(QObject *parent = nullptr);

    bool available() const { return !m_adapter.isEmpty(); }
    bool on() const { return m_on; }
    QVariantList devices() const { return m_devices; }
    int connectedCount() const;

    void setOn(bool on);
    // connects a device, or disconnects it if it's connected
    Q_INVOKABLE void toggleDevice(const QString &path);

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void scheduleRefresh();

private:
    void refresh();

    QTimer *m_refresh = nullptr;
    QString m_adapter;          // BlueZ object path of the first adapter
    bool m_on = false;
    QVariantList m_devices;
    QSet<QString> m_connecting; // devices we asked to connect, until BlueZ answers
};

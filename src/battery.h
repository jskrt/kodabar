// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// The battery, for the bar's icon and dropdown: level, charging state and time left, from UPower.
#pragma once

#include <QObject>
#include <QString>

class QTimer;

class Battery : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool present READ present NOTIFY changed)          // a laptop battery (not a desktop)
    Q_PROPERTY(int percent READ percent NOTIFY changed)
    // UPower's state: 1 charging, 2 discharging, 4 full, 5 plugged in but not charging (a charge limit)
    Q_PROPERTY(int state READ state NOTIFY changed)
    Q_PROPERTY(bool pluggedIn READ pluggedIn NOTIFY changed)
    Q_PROPERTY(qint64 seconds READ seconds NOTIFY changed)        // to empty, or to full while charging (0 = unknown)
    Q_PROPERTY(QString icon READ icon NOTIFY changed)

public:
    explicit Battery(QObject *parent = nullptr);

    bool present() const { return m_present; }
    int percent() const { return m_percent; }
    int state() const { return m_state; }
    bool pluggedIn() const { return m_state == 1 || m_state == 4 || m_state == 5; }
    qint64 seconds() const { return m_seconds; }
    QString icon() const;

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void scheduleRefresh();

private:
    void refresh();
    QTimer *m_refresh = nullptr;
    bool m_present = false;
    int m_percent = 0;
    int m_state = 0;
    qint64 m_seconds = 0;
};

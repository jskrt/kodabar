// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// Night Light (KWin's), for the brightness dropdown: whether it's set up and tinting, and
// pausing / resuming it.
#pragma once

#include <QObject>

class QTimer;

class NightLight : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY changed)   // turned on in System Settings
    Q_PROPERTY(bool on READ on WRITE setOn NOTIFY changed)      // not paused
    Q_PROPERTY(bool tinting READ tinting NOTIFY changed)        // warmer than daylight right now

public:
    explicit NightLight(QObject *parent = nullptr);
    ~NightLight() override;

    bool available() const { return m_available && m_enabled; }
    bool on() const { return available() && !m_inhibited; }
    bool tinting() const { return on() && m_current < m_day; }
    // pause (until resumed here, or until the bar quits) / resume
    void setOn(bool on);

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void scheduleRefresh();

private:
    void refresh();
    QTimer *m_refresh = nullptr;
    bool m_available = false;
    bool m_enabled = false;
    bool m_inhibited = false;
    uint m_current = 6500;
    uint m_day = 6500;
    uint m_cookie = 0;   // our pause (0 = none)
};

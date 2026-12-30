// SPDX-FileCopyrightText: 2026 Jaskeerat Sethi
// SPDX-License-Identifier: GPL-3.0-or-later
// A dropdown that slides out of the bar's bottom edge and back into it (clipped there), drawn
// with the theme's popup background like every other popup. Put its content inside; it sizes
// itself to the content's implicit size.
import QtQuick
import org.kde.ksvg as KSvg

Item {
    id: dd

    property bool open: false
    property real panelX: 0             // where the panel's left edge goes
    property int pad: 10
    default property alias content: inner.data
    readonly property alias panel: panel
    readonly property bool showing: visible   // still on screen (also while sliding away)
    signal geometryChanged()

    y: parent ? 0 : 0
    width: parent ? parent.width : 0
    height: panel.height + 8
    clip: true
    visible: open || panel.y > -panel.height

    Item {
        id: panel
        x: dd.panelX
        // (Koda motion: drops out of the bar and tucks back on a spring; see MOTION.md)
        KodaSpring { id: drop; to: dd.open ? 0 : -panel.height - 1; initial: -panel.height - 1 }
        y: drop.value
        width: inner.implicitWidth + 2 * dd.pad
        height: inner.implicitHeight + 2 * dd.pad
        onYChanged: dd.geometryChanged()
        onWidthChanged: dd.geometryChanged()
        onHeightChanged: dd.geometryChanged()
        onXChanged: dd.geometryChanged()

        KSvg.FrameSvgItem {
            anchors.fill: parent
            imagePath: "dialogs/background"
        }
        MouseArea { anchors.fill: parent }   // clicks on the panel stay here (not "click outside")

        Item {
            id: inner
            x: dd.pad
            y: dd.pad
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
        }
    }
    onVisibleChanged: geometryChanged()

    // its blur shape, for the window's regions (only the part below the bar)
    function shape(barBottom) {
        if (!visible || panel.y + panel.height <= 1) return null
        return { x: panel.x, y: barBottom + panel.y, width: panel.width, height: panel.height, radius: 11, clipTop: barBottom }
    }
}

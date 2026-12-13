// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <QQuickFramebufferObject>
#include <QtQml/qqmlregistration.h>

class Mpv;

// The desktop UI's video: an embedded Mpv (vo=libmpv) drawn through the
// OpenGL render API into this item. Disc-menu overlays come through mpv as
// in Game Mode. No HDR output: the render API gives an SDR OpenGL frame.
class MpvVideoItem : public QQuickFramebufferObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(Mpv *mpv READ mpv WRITE setMpv NOTIFY mpvChanged)
public:
    explicit MpvVideoItem(QQuickItem *parent = nullptr);
    Renderer *createRenderer() const override;
    Mpv *mpv() const { return m_mpv; }
    void setMpv(Mpv *mpv);

signals:
    void mpvChanged();
    // from mpv's render thread: a new frame is ready
    void frameReady();

private:
    Mpv *m_mpv = nullptr;
};

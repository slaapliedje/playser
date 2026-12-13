// SPDX-License-Identifier: GPL-3.0-or-later
#include "MpvVideoItem.h"

#include <QOpenGLContext>
#include <QOpenGLFramebufferObject>
#include <QQuickOpenGLUtils>
#include <QQuickWindow>
#include <mpv/render_gl.h>

#include "Mpv.h"

namespace {

void *getProcAddress(void *, const char *name)
{
    QOpenGLContext *gl = QOpenGLContext::currentContext();
    return gl ? reinterpret_cast<void *>(gl->getProcAddress(name)) : nullptr;
}

class MpvRenderer : public QQuickFramebufferObject::Renderer
{
public:
    explicit MpvRenderer(const MpvVideoItem *item) : m_item(item) {}
    ~MpvRenderer() override
    {
        if (m_ctx)
            mpv_render_context_free(m_ctx);
    }

    QOpenGLFramebufferObject *createFramebufferObject(const QSize &size) override
    {
        if (!m_ctx && m_item->mpv())
            init();
        return QQuickFramebufferObject::Renderer::createFramebufferObject(size);
    }

    void render() override
    {
        if (!m_ctx)
            return;
        QOpenGLFramebufferObject *fbo = framebufferObject();
        mpv_opengl_fbo target{ int(fbo->handle()), fbo->width(), fbo->height(), 0 };
        int flipY = 0; // Qt Quick shows the FBO as mpv draws it
        mpv_render_param params[] = {
            { MPV_RENDER_PARAM_OPENGL_FBO, &target },
            { MPV_RENDER_PARAM_FLIP_Y, &flipY },
            { MPV_RENDER_PARAM_INVALID, nullptr },
        };
        mpv_render_context_render(m_ctx, params);
        QQuickOpenGLUtils::resetOpenGLState();
    }

private:
    void init()
    {
        mpv_opengl_init_params gl{ getProcAddress, nullptr };
        int advanced = 1;
        mpv_render_param params[] = {
            { MPV_RENDER_PARAM_API_TYPE, const_cast<char *>(MPV_RENDER_API_TYPE_OPENGL) },
            { MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, &gl },
            { MPV_RENDER_PARAM_ADVANCED_CONTROL, &advanced },
            { MPV_RENDER_PARAM_INVALID, nullptr },
        };
        if (mpv_render_context_create(&m_ctx, m_item->mpv()->handle(), params) < 0) {
            qWarning("mpv: render context failed");
            m_ctx = nullptr;
            return;
        }
        mpv_render_context_set_update_callback(m_ctx, [](void *item) {
            emit static_cast<MpvVideoItem *>(item)->frameReady();
        }, const_cast<MpvVideoItem *>(m_item));
        QMetaObject::invokeMethod(m_item->mpv(), "setRenderReady", Qt::QueuedConnection);
    }

    const MpvVideoItem *m_item;
    mpv_render_context *m_ctx = nullptr;
};

} // namespace

MpvVideoItem::MpvVideoItem(QQuickItem *parent) : QQuickFramebufferObject(parent)
{
    connect(this, &MpvVideoItem::frameReady, this, &QQuickItem::update, Qt::QueuedConnection);
}

QQuickFramebufferObject::Renderer *MpvVideoItem::createRenderer() const
{
    return new MpvRenderer(this);
}

void MpvVideoItem::setMpv(Mpv *mpv)
{
    if (mpv == m_mpv)
        return;
    m_mpv = mpv;
    emit mpvChanged();
    update();
}

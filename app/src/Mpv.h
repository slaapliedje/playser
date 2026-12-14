// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <QElapsedTimer>
#include <QImage>
#include <QObject>
#include <QRect>
#include <QSize>
#include <QTimer>
#include <QVariant>
#include <QtQml/qqmlregistration.h>

struct mpv_handle;

// libmpv player that owns its own window (vo=gpu-next). The app has no other
// window: video, disc menus and the QML UI are all composited by mpv, the UI
// as an overlay-add bitmap (see UiRenderer). This keeps HDR output intact,
// which the OpenGL render API can't provide (docs/spike-results.md, 0c/0d).
//
// Everything going to mpv is async; state comes back as observed properties.
class Mpv : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("created by the application")

    Q_PROPERTY(bool paused READ paused NOTIFY pausedChanged)
    Q_PROPERTY(bool idle READ idle NOTIFY idleChanged)
    Q_PROPERTY(double position READ position NOTIFY positionChanged)
    Q_PROPERTY(double duration READ duration NOTIFY durationChanged)
    Q_PROPERTY(QString mediaTitle READ mediaTitle NOTIFY mediaTitleChanged)
    Q_PROPERTY(int chapter READ chapter NOTIFY chapterChanged)
    Q_PROPERTY(QVariantList chapters READ chapters NOTIFY chaptersChanged)
    Q_PROPERTY(QVariantList tracks READ tracks NOTIFY tracksChanged)
    // codecs to send to the receiver undecoded (mpv audio-spdif), e.g.
    // "ac3,truehd"; empty decodes everything
    Q_PROPERTY(QString passthrough READ passthrough WRITE setPassthrough NOTIFY passthroughChanged)
    // 3D glasses connected (in 2D or 3D mode): 3D discs play in 3D
    Q_PROPERTY(bool stereoDisplay READ stereoDisplay NOTIFY stereoDisplayChanged)
    // that display is in side-by-side 3D mode (setSideBySide)
    Q_PROPERTY(bool sideBySide READ sideBySide NOTIFY sideBySideChanged)

public:
    // Transfer function overlays must be encoded with: the display's when
    // mpv takes overlays in display colorspace (our patched mpv's
    // overlay-colorspace=display), else the video's, which stock mpv
    // assumes them to be in.
    enum class Transfer { Sdr, Pq, Hlg };

    // options: extra "name=value" mpv options (testing). embedded: no
    // window of mpv's own; video is drawn into the desktop UI's window
    // through the render API (MpvVideoItem), without HDR output.
    explicit Mpv(bool fullscreen, const QStringList &options = {}, bool embedded = false,
                 QObject *parent = nullptr);
    ~Mpv() override;

    // Sets options (e.g. bluray-device), then loads url, starting at
    // `start` seconds if > 0 (a per-file option, so it doesn't stick).
    Q_INVOKABLE void load(const QString &url, const QVariantMap &options = {}, double start = 0);
    // Loads url with per-file options ("name=value"), which apply to this
    // file only.
    void loadFile(const QString &url, const QStringList &fileOptions);
    Q_INVOKABLE void stop();
    Q_INVOKABLE void command(const QVariantList &args);
    Q_INVOKABLE void setMpvProperty(const QString &name, const QVariant &value);

    // Shows a premultiplied BGRA image (QImage::Format_ARGB32_Premultiplied)
    // scaled to `dst` (window pixels of one eye's view, see osdSize();
    // empty: the whole view); a null image removes the overlay. Higher ids
    // are drawn on top. Only one overlay-add per id is in flight; newer
    // images replace queued ones.
    void setOverlay(int id, const QImage &image, const QRect &dst = {});
    // On a side-by-side display: a different image for each eye, at the
    // same place in each view (for things in front of or behind the
    // screen); elsewhere the left one.
    void setOverlayEyes(int id, const QImage &left, const QImage &right, const QRect &dst);

    // Side-by-side 3D display (e.g. XR glasses in 3D mode), as `size` (the
    // display's mode; empty: off). The window is then exactly that size
    // rather than fullscreen, so the compositor shows it 1:1 (gamescope fits
    // a fullscreen app's 16:9 window into the middle), and each half is one
    // eye's view: overlays are drawn into both, 2D video is shown in both
    // (flat), and stereo video (setStereoVideo) is shown as it is.
    void setSideBySide(const QSize &size);
    bool sideBySide() const { return !m_sbsSize.isEmpty(); }
    // The video being loaded is 3D (H.264 MVC), decoded side by side by
    // libedge264mvc; baseRight: its base view is the right eye.
    void setStereoVideo(bool on, bool baseRight = false);
    // glasses in 2D asked for 3D (VitureGlasses), to be set back to 2D when
    // the stereo video ends. True if asked: the display goes away for about
    // two seconds and comes back side by side (sideBySideChanged).
    bool switchGlassesTo3D();
    // A display that can show 3D is connected (XR glasses, in 2D or 3D mode).
    void setStereoDisplay(bool on)
    {
        if (on != m_stereoDisplay) {
            m_stereoDisplay = on;
            emit stereoDisplayChanged();
        }
    }
    bool stereoDisplay() const { return m_stereoDisplay; }
    // Plays through the glasses' audio, on this sound card (as in PipeWire's
    // node names, "pci-0000_c2_00.1"; empty: the default output). Decoded:
    // glasses take PCM, so passthrough is off meanwhile.
    void setGlassesAudio(const QString &card);
    void screenshot(const QString &path);
    // drawn through the render API (MpvVideoItem)
    bool embedded() const { return m_embedded; }
    // embedded: MpvVideoItem has a render context, so files can load
    Q_INVOKABLE void setRenderReady();

    bool paused() const { return m_paused; }
    bool idle() const { return m_idle; }
    double position() const { return m_position; }
    double duration() const { return m_duration; }
    QString mediaTitle() const { return m_mediaTitle; }
    int chapter() const { return m_chapter; }
    QVariantList chapters() const { return m_chapters; }
    QString passthrough() const { return m_passthrough; }
    void setPassthrough(const QString &codecs);
    QVariantList tracks() const { return m_tracks; }
    // mpv's volume as a gain (1 at 100%), 0 when muted: for sounds played
    // beside mpv (SoundEffects)
    float gain() const;
    // one eye's view: the window, or half of it on a side-by-side display
    QSize osdSize() const { return m_osdSize; }
    // where the video is drawn in one eye's view (empty without video), and
    // its storage size
    QRect videoRect() const { return m_videoRect; }
    QSize videoSize() const { return m_videoSize; }
    // The audio watchdog takes a clock standing still for a failing audio
    // output; disc menus stop it on purpose (still frames), so DiscNav turns
    // it off while it plays.
    void setStallCheck(bool on) { m_stallCheck = on; }
    // for registering stream protocols (mpv/stream_cb.h) and the render API
    mpv_handle *handle() const { return m_mpv; }
    Transfer transfer() const { return m_transfer; }

signals:
    void pausedChanged();
    void idleChanged();
    void positionChanged();
    void durationChanged();
    void mediaTitleChanged();
    void chapterChanged();
    void chaptersChanged();
    void tracksChanged();
    void passthroughChanged();
    void stereoDisplayChanged();
    void sideBySideChanged();
    void osdSizeChanged();
    void videoGeometryChanged();
    void transferChanged();
    void fileLoaded();
    // audio output stalled playback and was worked around (AudioWatchdog);
    // message is for the viewer
    void audioProblem(const QString &message);
    void endFile(const QString &reason);
    // a key pressed in mpv's window, by mpv key name ("UP", "ENTER", "i")
    void keyPressed(const QString &name);
    void closeRequested();

private slots:
    void processEvents();

private:
    struct OverlaySlot {
        quint64 inFlight = 0;   // reply id of the pending overlay-add/remove
        QImage sending;         // keeps the bitmap alive until mpv copied it
        QImage queued;
        QRect queuedDst;
        bool hasQueued = false;
        bool shown = false;
    };
    void setOverlaySlot(int id, const QImage &image, const QRect &dst);
    void sendOverlay(int id, const QImage &image, const QRect &dst);
    void applyStereo();
    void glassesTo2D();
    void updateOsdSize();
    void updateVideoRect();
    void checkAudioStall();
    void applySpdif(bool on);
    void onAudioOutputBusy();
    void commandAsync(const QVariantList &args, quint64 replyId = 0);

    mpv_handle *m_mpv = nullptr;
    bool m_paused = false;
    bool m_idle = true;
    double m_position = 0;
    double m_duration = 0;
    QString m_mediaTitle;
    int m_chapter = -1;
    QVariantList m_chapters;
    QVariantList m_tracks;
    QSize m_windowSize; // mpv's osd-dimensions
    QSize m_osdSize;    // one eye's view
    QRect m_videoRect;
    bool m_fullscreen = false; // asked for at startup
    bool m_embedded = false;
    bool m_renderReady = false;
    QList<QVariantList> m_pendingLoads;
    QSize m_sbsSize;
    bool m_stereoVideo = false;
    bool m_baseRight = false;
    bool m_glassesSwitched = false; // to 3D by us, for 3D video: back to 2D after
    bool m_glassesTo2D = false; // to switch back once nothing plays
    bool m_stereoDisplay = false;
    QString m_glassesAudio;
    QHash<QString, QString> m_stereoOptions; // as last set by applyStereo
    QSize m_videoDisplay; // the video's display size (aspect applied)
    bool m_stallCheck = true;
    QSize m_videoSize;
    Transfer m_transfer = Transfer::Sdr;
    bool m_displayOverlays = false; // mpv takes overlays in display colorspace
    QString m_display; // the display's colorspace, as last logged
    QHash<int, OverlaySlot> m_overlays;
    quint64 m_nextReply = 1000;
    qint64 m_currentEntry = -1; // playlist entry of the latest START_FILE

    // audio watchdog: a failing audio output (e.g. PipeWire "no target node"
    // for passthrough, docs/spike-results.md 0c) stops mpv's clock and
    // freezes the picture
    QTimer m_audioWatchdog;
    bool m_loaded = false;
    bool m_seeking = false;
    bool m_pausedForCache = false;
    QElapsedTimer m_cacheWait; // since playback paused to wait for data
    qint64 m_frameDrops = 0, m_decoderDrops = 0; // mpv's counts (per file)
    qint64 m_newFrameDrops = 0, m_newDecoderDrops = 0; // not logged yet
    QElapsedTimer m_dropReport;
    bool m_hasAudio = false;
    QString m_spdif;
    double m_lastPosition = -1;
    int m_stalledSecs = 0;
    int m_recovery = 0; // steps taken for this file

    // passthrough: off for the session once it stalled; while the output is
    // busy (another stream on it, e.g. Steam's UI sounds for ~18 s after one
    // plays) decoded now and retried once later in the file
    QString m_passthrough;
    bool m_passthroughFailed = false;
    bool m_outputBusy = false;
    bool m_busyRetried = false;
};

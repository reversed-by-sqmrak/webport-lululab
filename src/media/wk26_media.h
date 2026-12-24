/*
 * media engine for the web port: libvlc based MediaPlayerPrivate, poster
 * frame capture and the native fullscreen handoff used by the movie library
 */

#pragma once

#if ENABLE(VIDEO)

#include <WebCore/DestinationColorSpace.h>
#include <WebCore/FloatRect.h>
#include <WebCore/GraphicsContext.h>
#include <WebCore/IntSize.h>
#include <WebCore/MediaPlayer.h>
#include <WebCore/MediaPlayerPrivate.h>
#include <WebCore/NativeImage.h>
#include <WebCore/PlatformTimeRanges.h>
#include <WebCore/Timer.h>
#include <atomic>
#include <memory>
#include <CoreFoundation/CoreFoundation.h>
#include <wtf/Lock.h>
#include <wtf/RefPtr.h>
#include <wtf/RetainPtr.h>
#include <wtf/ThreadSafeRefCounted.h>
#include <wtf/ThreadSafeWeakPtr.h>
#include <wtf/Vector.h>
#include <wtf/text/WTFString.h>

typedef struct libvlc_instance_t libvlc_instance_t;
typedef struct libvlc_media_t libvlc_media_t;
typedef struct libvlc_media_player_t libvlc_media_player_t;
struct libvlc_event_t;

namespace WebCore {

struct VLCPlayerState;
struct VLCAudioOutput;
struct NativeMovieToken;
class FirstFrameJob;
class MediaPlayerPrivateVLC;
class VLCMediaStream;

class MediaPlayerPrivateVLC final : public MediaPlayerPrivateInterface {
public:
    explicit MediaPlayerPrivateVLC(MediaPlayer*);
    ~MediaPlayerPrivateVLC() override;

    static void registerMediaEngine(MediaEngineRegistrar);

    void load(const String&) final;
    void load(const URL&, const LoadOptions&, MediaSourcePrivateClient&) final;
    void cancelLoad() final;
    void prepareToPlay() final;
    void play() final;
    void pause() final;
    bool paused() const final;
    void setPageIsVisible(bool) final;
    void setVisibleInViewport(bool) final;
    MediaTime duration() const final;
    MediaTime currentTime() const final;
    void seekToTarget(const SeekTarget&) final;
    bool seeking() const final;
    void setRateDouble(double) final;
    double rate() const final;
    void setVolumeDouble(double) final;
    void setMuted(bool) final;
    MediaPlayer::NetworkState networkState() const final;
    MediaPlayer::ReadyState readyState() const final;
    const PlatformTimeRanges& seekable() const final;
    MediaTime maxTimeSeekable() const final;
    const PlatformTimeRanges& buffered() const final;
    bool didLoadingProgress() const final;
    void setPresentationSize(const IntSize&) final;
    void paint(GraphicsContext&, const FloatRect&) final;
    RefPtr<NativeImage> nativeImageForCurrentTime() final;
    DestinationColorSpace colorSpace() final;
    void setPreload(MediaPlayer::Preload) final;
    bool hasAvailableVideoFrame() const final;
    std::optional<VideoPlaybackQualityMetrics> videoPlaybackQualityMetrics() final;
    FloatSize naturalSize() const final;
    bool hasVideo() const final;
    bool hasAudio() const final;
    RefPtr<VideoFrame> videoFrameForCurrentTime() final { return nullptr; }
    String engineDescription() const final { return "libvlc"_s; }

    void tearDown();
    void stopAudioQueue(bool dispose);
    libvlc_instance_t* createInstanceIfNeeded();
    bool hlsNativeEnabled();
    bool urlLooksLikeHLS(const String&);
    void prerollFinished();
    void audioFormatReady();
    void startAudioQueueIfNeeded();
    bool presentNativeFullscreen();
    void nativeMovieDidExit(double position, bool ended);
    void firstFrameCaptured(RefPtr<NativeImage>&&, unsigned width, unsigned height);
    void maybeRequestFirstFrame(const char*, bool);
    bool nativeWillPlay() const;
    bool demuxerHasVideoTrack() const;

private:
    friend class FirstFrameJob;
    friend class FirstFrameCapture;
    friend struct VLCPlayerState;

public:
    void ref() const final { m_refCount.fetch_add(1, std::memory_order_relaxed); }
    void deref() const final
    {
        if (m_refCount.fetch_sub(1, std::memory_order_acq_rel) == 1)
            delete this;
    }
    constexpr MediaPlayerType mediaPlayerType() const final { return MediaPlayerType::Null; }
    bool supportsScanning() const final { return true; }

private:

    RefPtr<MediaPlayer> lockPlayer() const { return m_player.get(); }

    static unsigned videoFormat(void**, char*, unsigned*, unsigned*, unsigned*, unsigned*);
    static void* videoLock(void*, void**);
    static void videoUnlock(void*, void*, void**);
    static void videoDisplay(void*, void*);
    static int audioFormat(void**, char*, unsigned*, unsigned*);
    static void audioPlay(void*, void*, unsigned);
    static void audioFlush(void*, int64_t);
    static void audioDrain(void*);
    static void eventCallback(const libvlc_event_t*, void*);

    mutable std::atomic<uint32_t> m_refCount { 1 };
    ThreadSafeWeakPtr<MediaPlayer> m_player;
    RefPtr<VLCPlayerState> m_state;
    libvlc_instance_t* m_instance { nullptr };
    libvlc_media_t* m_media { nullptr };
    libvlc_media_player_t* m_mp { nullptr };
    RefPtr<VLCMediaStream> m_stream;
    String m_url;
    RefPtr<NativeImage> m_image;
    MediaPlayer::NetworkState m_networkState { MediaPlayer::NetworkState::Empty };
    mutable PlatformTimeRanges m_buffered;
    double m_nativeDuration { 0 };
    double m_nativePosition { 0 };
    double m_rate { 1 };
    double m_volume { 1 };
    bool m_nativeFastPath { false };
    bool m_nativeMovieActive { false };
    bool m_playing { false };
    bool m_playRequested { false };
    bool m_muted { false };
    bool m_pageVisible { true };
    bool m_visibleInViewport { true };
    bool m_hasImage { false };
    bool m_seeking { false };
    unsigned m_firstFrameState { 0 };
    unsigned m_firstFrameRequestCount { 0 };
    IntSize m_presentationSize;
    std::unique_ptr<VLCAudioOutput> m_audioOutput;
    RefPtr<NativeMovieToken> m_nativeMovieToken;
};

class FirstFrameJob final : public ThreadSafeRefCounted<FirstFrameJob> {
public:
    explicit FirstFrameJob(MediaPlayerPrivateVLC&);
    ~FirstFrameJob();

    bool start();
    void frameArrived();
    bool pollStopped();
    void releasePipeline(bool notify);
    void finish(const char*);

    MediaPlayerPrivateVLC* engine() const { return m_engine.get(); }

private:
    friend class FirstFrameCapture;
    static unsigned videoFormat(void**, char*, unsigned*, unsigned*, unsigned*, unsigned*);
    static void* videoLock(void*, void**);
    static void videoUnlock(void*, void*, void**);
    static void videoDisplay(void*, void*);

    void handleFrameFormat(char* chroma, unsigned& width, unsigned& height);
    void publishFrame();

    RefPtr<MediaPlayerPrivateVLC> m_engine;
    String m_url;
    libvlc_instance_t* m_instance { nullptr };
    libvlc_media_t* m_media { nullptr };
    libvlc_media_player_t* m_mp { nullptr };
    RefPtr<VLCMediaStream> m_stream;
    Timer m_timeoutTimer;
    Timer m_stopTimer;
    WTF::Lock m_frameLock;
    void* m_currentFrame { nullptr };
    void* m_publishedFrame { nullptr };
    Vector<void*> m_spareFrames;
    unsigned m_frameWidth { 0 };
    unsigned m_frameHeight { 0 };
    unsigned m_frameStride { 0 };
    unsigned m_frameSize { 0 };
    std::atomic<bool> m_finished { false };
    unsigned m_stopPollCount { 0 };
    RefPtr<NativeImage> m_image;
    unsigned m_imageWidth { 0 };
    unsigned m_imageHeight { 0 };
};

class FirstFrameCapture {
public:
    static FirstFrameCapture& singleton()
    {
        static FirstFrameCapture capture [[clang::no_destroy]];
        return capture;
    }

    void request(MediaPlayerPrivateVLC&);
    void forget(MediaPlayerPrivateVLC&);
    void startNext();
    void jobFinished(FirstFrameJob&);

private:
    Vector<MediaPlayerPrivateVLC*> m_pending;
    RefPtr<FirstFrameJob> m_job;
};

} // namespace WebCore

extern "C" CFTypeRef WK26WebPTranscodeToPNG(CFDataRef);
extern "C" CFDataRef wk26_webp_transcode(CFDataRef, int*);

#endif

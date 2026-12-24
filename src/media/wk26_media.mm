/*
 * libvlc backed MediaPlayerPrivate for the web port. the engine plays audio
 * through AudioQueue, hands the video frames to WebCore as CGImages and
 * delegates HLS video to the native movie library when it is loaded
 */

#include "wk26_media.h"

#include <AudioToolbox/AudioToolbox.h>
#import <AVFoundation/AVFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <dlfcn.h>
#include <string.h>
#include <stdarg.h>
#include <wtf/Condition.h>
#include <wtf/FastMalloc.h>
#include <wtf/HashSet.h>
#include <wtf/MainThread.h>
#include <wtf/MonotonicTime.h>
#include <wtf/NotFound.h>
#include <wtf/Seconds.h>
#include <wtf/text/ASCIILiteral.h>
#include <wtf/text/AtomString.h>
#include <wtf/text/MakeString.h>
#include <wtf/text/StringToIntegerConversion.h>
#include <WebCore/ImageTypes.h>
#include <WebCore/HTTPHeaderNames.h>
#include <WebCore/PlatformMediaResourceLoader.h>
#include <WebCore/ResourceRequest.h>
#include <WebCore/ResourceResponse.h>
#include <WebCore/SharedBuffer.h>
#include <span>

typedef struct libvlc_event_t {
    int type;
    void* p_obj;
    union {
        struct {
            int64_t new_time;
        } media_player_time_changed;
        struct {
            int64_t new_length;
        } media_player_length_changed;
        struct {
            int new_state;
        } media_player_state_changed;
        struct {
            unsigned new_count;
        } media_player_vout;
        char padding[64];
    } u;
} libvlc_event_t;

namespace WebCore {

typedef struct libvlc_event_manager_t libvlc_event_manager_t;
typedef struct libvlc_media_tracklist_t libvlc_media_tracklist_t;



typedef int (*libvlc_media_open_cb)(void*, void**, uint64_t*);
typedef ssize_t (*libvlc_media_read_cb)(void*, unsigned char*, size_t);
typedef int (*libvlc_media_seek_cb)(void*, uint64_t);
typedef void (*libvlc_media_close_cb)(void*);
typedef unsigned (*libvlc_video_format_cb)(void**, char*, unsigned*, unsigned*, unsigned*, unsigned*);
typedef void (*libvlc_video_cleanup_cb)(void**);
typedef void* (*libvlc_video_lock_cb)(void*, void**);
typedef void (*libvlc_video_unlock_cb)(void*, void*, void**);
typedef void (*libvlc_video_display_cb)(void*, void*);
typedef int (*libvlc_audio_setup_cb)(void**, char*, unsigned*, unsigned*);
typedef void (*libvlc_audio_cleanup_cb)(void**);
typedef void (*libvlc_audio_play_cb)(void*, void*, unsigned);
typedef void (*libvlc_audio_pause_cb)(void*, int64_t);
typedef void (*libvlc_audio_resume_cb)(void*, int64_t);
typedef void (*libvlc_audio_flush_cb)(void*, int64_t);
typedef void (*libvlc_audio_drain_cb)(void*);
typedef void (*libvlc_log_cb)(void*, int, const char*, va_list);
typedef void (*libvlc_event_cb)(const libvlc_event_t*, void*);

extern "C" {
libvlc_instance_t* libvlc_new(int argc, const char* const* argv);
void libvlc_release(libvlc_instance_t*);
void libvlc_log_set(libvlc_instance_t*, libvlc_log_cb, void*);
libvlc_media_t* libvlc_media_new_callbacks(libvlc_instance_t*, libvlc_media_open_cb, libvlc_media_read_cb, libvlc_media_seek_cb, libvlc_media_close_cb, void*);
void libvlc_media_add_option(libvlc_media_t*, const char*);
void libvlc_media_release(libvlc_media_t*);
libvlc_media_tracklist_t* libvlc_media_get_tracklist(libvlc_media_t*, int type);
size_t libvlc_media_tracklist_count(libvlc_media_tracklist_t*);
void libvlc_media_tracklist_delete(libvlc_media_tracklist_t*);
libvlc_media_player_t* libvlc_media_player_new_from_media(libvlc_instance_t*, libvlc_media_t*);
void libvlc_media_player_release(libvlc_media_player_t*);
int libvlc_media_player_play(libvlc_media_player_t*);
void libvlc_media_player_set_pause(libvlc_media_player_t*, int pause);
void libvlc_media_player_stop_async(libvlc_media_player_t*);
int libvlc_media_player_get_state(libvlc_media_player_t*);
int64_t libvlc_media_player_get_time(libvlc_media_player_t*);
int libvlc_media_player_set_time(libvlc_media_player_t*, int64_t, bool fast);
int libvlc_media_player_set_rate(libvlc_media_player_t*, float rate);
int libvlc_media_player_is_seekable(libvlc_media_player_t*);
libvlc_event_manager_t* libvlc_media_player_event_manager(libvlc_media_player_t*);
int libvlc_event_attach(libvlc_event_manager_t*, int event_type, libvlc_event_cb, void*);
void libvlc_video_set_callbacks(libvlc_media_player_t*, libvlc_video_lock_cb, libvlc_video_unlock_cb, libvlc_video_display_cb, void*);
void libvlc_video_set_format_callbacks(libvlc_media_player_t*, libvlc_video_format_cb, libvlc_video_cleanup_cb);
int libvlc_video_get_size(libvlc_media_player_t*, unsigned number, unsigned* width, unsigned* height);
void libvlc_audio_set_callbacks(libvlc_media_player_t*, libvlc_audio_play_cb, libvlc_audio_pause_cb, libvlc_audio_resume_cb, libvlc_audio_flush_cb, libvlc_audio_drain_cb, void*);
void libvlc_audio_set_format_callbacks(libvlc_media_player_t*, libvlc_audio_setup_cb, libvlc_audio_cleanup_cb);
}

struct VLCAudioOutput {
    AudioQueueRef queue { nullptr };
    AudioQueueBufferRef buffers[3] { };
    UInt32 bufferBytes { 0 };
    unsigned channels { 0 };
    double sampleRate { 0 };
    bool running { false };
    RefPtr<VLCPlayerState> state;
};

struct VLCPlayerState final : public ThreadSafeRefCounted<VLCPlayerState> {
    ThreadSafeWeakPtr<MediaPlayer> player;
    MediaPlayerPrivateVLC* engine { nullptr };
    std::atomic<bool> videoTrackSeen { false };
    std::atomic<bool> audioTrackSeen { false };
    std::atomic<bool> ended { false };
    std::atomic<bool> error { false };
    std::atomic<bool> hasPicture { false };
    std::atomic<int64_t> lengthMicroseconds { 0 };
    std::atomic<unsigned> width { 0 };
    std::atomic<unsigned> height { 0 };

    WTF::Lock frameLock;
    void* currentFrame { nullptr };
    void* publishedFrame { nullptr };
    Vector<void*> spareFrames;
    unsigned frameWidth { 0 };
    unsigned frameHeight { 0 };
    unsigned frameBytesPerRow { 0 };
    unsigned frameSize { 0 };

    ~VLCPlayerState()
    {
        if (currentFrame)
            fastFree(currentFrame);
        if (publishedFrame)
            fastFree(publishedFrame);
        for (void* frame : spareFrames)
            fastFree(frame);
    }

    WTF::Lock audioLock;
    Vector<int16_t> audioSamples;
    size_t audioReadOffset { 0 };
    unsigned audioSampleRate { 0 };
    unsigned audioChannels { 0 };

    WTF::Lock stopLock;
    WTF::Condition stopCondition;
};

/* libvlc reads through WebCore's resource loader so range requests, cookies and tls use the page session */
class VLCMediaStream final : public PlatformMediaResourceClient {
public:
    static RefPtr<VLCMediaStream> create(MediaPlayer* player, const String& url)
    {
        return adoptRef(*new VLCMediaStream(player, url));
    }

    VLCMediaStream(MediaPlayer* player, const String& url)
        : m_url(url)
    {
        if (player)
            m_player = *player;
    }

    ~VLCMediaStream() override
    {
        close();
    }

    void start()
    {
        Locker locker { m_lock };
        scheduleRequestLocked(0);
    }

    int open(void** data, uint64_t* size)
    {
        Locker locker { m_lock };
        if (!m_responseReceived && !m_finished && !m_failed && !m_closed) {
            m_condition.waitUntil(m_lock, MonotonicTime::now() + Seconds(30), [&] {
                return m_responseReceived || m_finished || m_failed || m_closed;
            });
        }
        if (m_closed || (m_failed && !m_responseReceived))
            return -1;
        if (!m_responseReceived && !m_finished)
            return -1;

        m_position = m_requestStart;
        if (data)
            *data = this;
        if (size)
            *size = m_totalLength ? m_totalLength : static_cast<uint64_t>(-1);
        return 0;
    }

    ssize_t read(void* destination, size_t length)
    {
        auto* bytes = static_cast<uint8_t*>(destination);
        Locker locker { m_lock };
        for (;;) {
            if (m_closed || m_failed)
                return -1;

            uint64_t bufferEnd = m_requestStart + m_buffer.size();
            if (m_position >= m_requestStart && m_position < bufferEnd) {
                size_t offset = static_cast<size_t>(m_position - m_requestStart);
                size_t available = m_buffer.size() - offset;
                size_t count = length < available ? length : available;
                memcpy(bytes, m_buffer.span().data() + offset, count);
                m_position += count;
                return static_cast<ssize_t>(count);
            }
            if (m_finished || (m_totalLength && m_position >= m_totalLength))
                return 0;

            scheduleRequestLocked(m_position);
            if (!m_condition.waitUntil(m_lock, MonotonicTime::now() + Seconds(30)))
                return -1;
        }
    }

    int seek(uint64_t offset)
    {
        Locker locker { m_lock };
        if (m_closed)
            return -1;

        m_position = offset;
        uint64_t bufferEnd = m_requestStart + m_buffer.size();
        if (offset < m_requestStart
            || offset > bufferEnd + 0x40000
            || (offset > bufferEnd && (m_finished || m_failed || !m_resource)))
            scheduleRequestLocked(offset);
        return 0;
    }

    void close()
    {
        RefPtr<PlatformMediaResource> resource;
        {
            Locker locker { m_lock };
            if (m_closed)
                return;
            m_closed = true;
            m_condition.notifyAll();
            resource = WTF::move(m_resource);
        }
        if (resource)
            resource->shutdown();
    }

private:
    void scheduleRequestLocked(uint64_t offset)
    {
        if (m_closed)
            return;
        m_pendingOffset = offset;
        if (m_pendingRequest)
            return;
        m_pendingRequest = true;
        RefPtr<VLCMediaStream> protectedThis { this };
        WTF::callOnMainThread([protectedThis] {
            protectedThis->runPendingRequest();
        });
    }

    void runPendingRequest()
    {
        uint64_t offset;
        {
            Locker locker { m_lock };
            if (m_closed) {
                m_pendingRequest = false;
                return;
            }
            offset = m_pendingOffset;
            m_pendingRequest = false;
        }
        requestData(offset);
    }

    void requestData(uint64_t offset)
    {
        RefPtr<MediaPlayer> player;
        RefPtr<PlatformMediaResource> oldResource;
        {
            Locker locker { m_lock };
            if (m_closed)
                return;
            player = m_player.get();
            oldResource = WTF::move(m_resource);
            m_requestStart = offset;
            m_buffer.clear();
            m_responseReceived = false;
            m_finished = false;
            m_failed = false;
            if (offset > m_position)
                m_position = offset;
        }
        if (oldResource)
            oldResource->shutdown();
        if (!player) {
            fail();
            return;
        }

        Ref<PlatformMediaResourceLoader> loader = player->mediaResourceLoader();
        URL url(m_url);
        if (url.isEmpty()) {
            fail();
            return;
        }
        ResourceRequest request(WTF::move(url));
        request.setCachePolicy(ResourceRequestCachePolicy::ReturnCacheDataElseLoad);
        if (offset)
            request.setHTTPHeaderField(HTTPHeaderName::Range, makeString("bytes="_s, offset, '-'));
        RefPtr<PlatformMediaResource> resource = loader->requestResource(WTF::move(request), PlatformMediaResourceLoader::DisallowCaching);
        if (!resource) {
            fail();
            return;
        }
        resource->setClient(RefPtr<PlatformMediaResourceClient> { this });

        bool closed = false;
        {
            Locker locker { m_lock };
            if (m_closed)
                closed = true;
            else
                m_resource = resource;
        }
        if (closed)
            resource->shutdown();
    }

    void fail()
    {
        bool notify = false;
        {
            Locker locker { m_lock };
            if (!m_closed && !m_failed) {
                m_failed = true;
                notify = true;
            }
        }
        if (notify)
            m_condition.notifyAll();
    }

    void responseReceived(PlatformMediaResource& resource, const ResourceResponse& response, CompletionHandler<void(ShouldContinuePolicyCheck)>&& completion) final
    {
        bool accepted = false;
        {
            Locker locker { m_lock };
            if (&resource == m_resource.get() && !m_closed) {
                accepted = true;
                m_responseReceived = true;
                if (response.httpStatusCode() >= 400)
                    m_failed = true;
                else if (!m_totalLength) {
                    String contentRange = response.httpHeaderField(HTTPHeaderName::ContentRange);
                    if (!contentRange.isEmpty()) {
                        size_t slash = contentRange.find('/');
                        if (slash != notFound) {
                            if (auto length = parseInteger<uint64_t>(StringView(contentRange).substring(slash + 1)))
                                m_totalLength = *length;
                        }
                    } else if (!m_requestStart) {
                        long long expected = response.expectedContentLength();
                        if (expected > 0)
                            m_totalLength = static_cast<uint64_t>(expected);
                    }
                }
            }
        }
        if (accepted)
            m_condition.notifyAll();
        completion(ShouldContinuePolicyCheck::Yes);
    }

    void dataReceived(PlatformMediaResource& resource, const SharedBuffer& buffer) final
    {
        RefPtr<PlatformMediaResource> stopResource;
        bool appended = false;
        {
            Locker locker { m_lock };
            if (&resource != m_resource.get() || m_closed)
                return;
            auto bytes = buffer.span();
            if (!bytes.empty()) {
                m_buffer.append(bytes);
                appended = true;
                /* stop the request 12 MiB ahead of the reader so large files do not stay in memory */
                if (m_position + kVLCStreamBufferWindow < m_requestStart + m_buffer.size())
                    stopResource = WTF::move(m_resource);
            }
        }
        if (appended)
            m_condition.notifyAll();
        if (stopResource)
            stopResource->shutdown();
    }

    void loadFailed(PlatformMediaResource& resource, const ResourceError&) final
    {
        bool accepted = false;
        {
            Locker locker { m_lock };
            if (&resource == m_resource.get() && !m_closed) {
                m_failed = true;
                accepted = true;
            }
        }
        if (accepted)
            m_condition.notifyAll();
    }

    void loadFinished(PlatformMediaResource& resource, const NetworkLoadMetrics&) final
    {
        bool accepted = false;
        {
            Locker locker { m_lock };
            if (&resource == m_resource.get() && !m_closed) {
                m_finished = true;
                accepted = true;
            }
        }
        if (accepted)
            m_condition.notifyAll();
    }

    static constexpr uint64_t kVLCStreamBufferWindow = 12 * 1024 * 1024;

    ThreadSafeWeakPtr<MediaPlayer> m_player;
    String m_url;
    RefPtr<PlatformMediaResource> m_resource;
    WTF::Lock m_lock;
    WTF::Condition m_condition;
    Vector<uint8_t> m_buffer;
    uint64_t m_requestStart { 0 };
    uint64_t m_position { 0 };
    uint64_t m_totalLength { 0 };
    uint64_t m_pendingOffset { 0 };
    bool m_pendingRequest { false };
    bool m_responseReceived { false };
    bool m_finished { false };
    bool m_failed { false };
    bool m_closed { false };
};

struct NativeMovieToken final : ThreadSafeRefCounted<NativeMovieToken> {
    explicit NativeMovieToken(MediaPlayerPrivateVLC* e)
        : engine(e)
    {
    }

    MediaPlayerPrivateVLC* engine { nullptr };
};

struct FrameReleaseContext {
    RefPtr<VLCPlayerState> state;
    void* data { nullptr };
};

namespace {

const char* const kVLCLowMemArgs[] = {
    "--no-osd",
    "--no-video-title-show",
    "--no-sub-autodetect-file",
    "--no-stats",
    "--vout=vmem",
    "--aout=amem",
    "--clock-jitter=0",
    "--verbose=0",
    "--ignore-config",
    "--network-caching=1500",
    "--avcodec-threads=1",
};

const char* const kVLCAllButAvcodecArgs[] = {
    "--no-osd",
    "--no-video-title-show",
    "--no-sub-autodetect-file",
    "--no-stats",
    "--vout=vmem",
    "--aout=amem",
    "--clock-jitter=0",
    "--verbose=0",
    "--ignore-config",
    "--network-caching=1500",
};

const char* const kVLCBaseArgs[] = {
    "--no-osd",
    "--no-video-title-show",
    "--no-sub-autodetect-file",
    "--no-stats",
    "--vout=vmem",
    "--aout=amem",
    "--clock-jitter=0",
    "--verbose=0",
};

const char* const kVLCMinimalArgs[] = {
    "--vout=vmem",
    "--aout=amem",
};

void vlcLogCallback(void*, int, const char*, va_list)
{
}

void* s_vlcHandle = nullptr;
bool s_vlcLoadAttempted = false;

void* ensureVLCLoaded()
{
    if (!s_vlcLoadAttempted) {
        s_vlcLoadAttempted = true;
        s_vlcHandle = dlopen("/usr/lib/libvlc.dylib", RTLD_LAZY | RTLD_GLOBAL);
    }
    return s_vlcHandle;
}

int mediaStreamOpen(void* opaque, void** data, uint64_t* size)
{
    return static_cast<VLCMediaStream*>(opaque)->open(data, size);
}

ssize_t mediaStreamRead(void* opaque, unsigned char* bytes, size_t length)
{
    return static_cast<VLCMediaStream*>(opaque)->read(bytes, length);
}

int mediaStreamSeek(void* opaque, uint64_t offset)
{
    return static_cast<VLCMediaStream*>(opaque)->seek(offset);
}

libvlc_media_t* mediaForStream(libvlc_instance_t* instance, VLCMediaStream* stream)
{
    if (!instance || !stream)
        return nullptr;
    return libvlc_media_new_callbacks(instance, mediaStreamOpen, mediaStreamRead, mediaStreamSeek, nullptr, stream);
}

libvlc_instance_t* createVLCInstance()
{
    if (!ensureVLCLoaded())
        return nullptr;

    libvlc_instance_t* instance = nullptr;
    if (!instance)
        instance = libvlc_new(sizeof(kVLCLowMemArgs) / sizeof(kVLCLowMemArgs[0]), kVLCLowMemArgs);
    if (!instance)
        instance = libvlc_new(sizeof(kVLCAllButAvcodecArgs) / sizeof(kVLCAllButAvcodecArgs[0]), kVLCAllButAvcodecArgs);
    if (!instance)
        instance = libvlc_new(sizeof(kVLCBaseArgs) / sizeof(kVLCBaseArgs[0]), kVLCBaseArgs);
    if (!instance)
        instance = libvlc_new(sizeof(kVLCMinimalArgs) / sizeof(kVLCMinimalArgs[0]), kVLCMinimalArgs);
    if (!instance)
        instance = libvlc_new(0, nullptr);
    if (instance)
        libvlc_log_set(instance, vlcLogCallback, nullptr);
    return instance;
}

void freeFrameData(const void* data)
{
    fastFree(const_cast<void*>(data));
}

void releaseFrameData(void* info, const void* data, size_t)
{
    (void)info;
    freeFrameData(data);
}

void returnFrameLocked(VLCPlayerState& state, void* data)
{
    if (!data)
        return;
    if (state.spareFrames.size() < 6)
        state.spareFrames.append(data);
    else
        fastFree(data);
}

void releaseRecycledFrame(void* info, const void*, size_t)
{
    auto* context = static_cast<FrameReleaseContext*>(info);
    if (!context)
        return;
    if (context->state) {
        Locker locker { context->state->frameLock };
        returnFrameLocked(*context->state, context->data);
    } else if (context->data)
        fastFree(context->data);
    delete context;
}

bool isStoppedVLCState(int state)
{
    return state >= 0 && state <= 7 && ((1 << state) & 0xA1);
}

String normalizedURL(const String& input)
{
    String url = input;
    size_t query = url.find('?');
    if (query != notFound)
        url = url.left(query);
    size_t fragment = url.find('#');
    if (fragment != notFound)
        url = url.left(fragment);
    return url.convertToASCIILowercase();
}

bool isHLSMimeType(const String& mime)
{
    return mime == "application/vnd.apple.mpegurl"_s
        || mime == "application/x-mpegurl"_s
        || mime == "application/mpegurl"_s
        || mime == "audio/mpegurl"_s
        || mime == "audio/x-mpegurl"_s
        || mime == "vnd.apple.mpegurl"_s;
}

bool isNativeVideoContainer(const String& container)
{
    return container == "video/mp4"_s
        || container == "video/x-m4v"_s
        || container == "video/quicktime"_s
        || container == "video/3gpp"_s
        || container == "video/3gpp2"_s
        || container == "video/mp4v-es"_s;
}

bool isSupportedContainer(const String& container)
{
    static const ASCIILiteral types[] = {
        "video/mp4"_s, "audio/mp4"_s, "video/x-m4v"_s, "audio/x-m4a"_s, "video/quicktime"_s,
        "video/webm"_s, "audio/webm"_s, "video/x-matroska"_s, "video/ogg"_s, "audio/ogg"_s,
        "application/ogg"_s, "audio/mpeg"_s, "audio/mp3"_s, "audio/aac"_s, "audio/x-aac"_s,
        "audio/flac"_s, "audio/x-flac"_s, "audio/wav"_s, "audio/x-wav"_s, "video/mpeg"_s,
        "video/3gpp"_s, "video/avi"_s, "video/x-msvideo"_s, "video/3gpp2"_s, "video/mp4v-es"_s,
        "application/vnd.apple.mpegurl"_s, "application/x-mpegurl"_s, "audio/x-mpegurl"_s,
        "audio/mpegurl"_s, "application/mpegurl"_s, "vnd.apple.mpegurl"_s,
    };
    for (ASCIILiteral type : types) {
        if (container == type)
            return true;
    }
    return false;
}

enum class CodecFamily {
    Native,
    VLC,
};

bool codecAllowed(const String& codec, CodecFamily family)
{
    static const ASCIILiteral nativePrefixes[] = {
        "avc1"_s, "avc3"_s, "h264"_s, "mp4v"_s, "mp4a"_s, "mp3"_s, ".mp3"_s, "aac"_s, "alac"_s,
    };
    static const ASCIILiteral vlcPrefixes[] = {
        "avc1"_s, "avc3"_s, "h264"_s, "mp4a"_s, "mp4v"_s, "mp3"_s, "vp8"_s, "vp9"_s, "vp09"_s,
        "vorbis"_s, "opus"_s, "flac"_s, "theora"_s, "pcm"_s, "1"_s,
    };
    if (family == CodecFamily::Native) {
        for (ASCIILiteral prefix : nativePrefixes) {
            if (codec.startsWith(prefix))
                return true;
        }
        return false;
    }
    for (ASCIILiteral prefix : vlcPrefixes) {
        if (codec.startsWith(prefix))
            return true;
    }
    return false;
}

typedef int (*WK26NativeMoviePresentFn)(const char*, double, void (*)(void*, double, BOOL), void*);
typedef void (*WK26NativeMovieDismissFn)(void);
typedef int (*WK26NativeMovieIsActiveFn)(void);
typedef double (*WK26NativeMovieCurrentTimeFn)(void);
typedef void (*WK26NativeMovieSeekFn)(double);
typedef int (*WK26NativeMovieLastErrorFn)(void);
typedef double (*WK26NativeMovieDurationFn)(void);
typedef void (*WK26MemFullscreenBeginFn)(void);

struct NativeMovieFunctions {
    WK26NativeMoviePresentFn present { nullptr };
    WK26NativeMovieDismissFn dismiss { nullptr };
    WK26NativeMovieIsActiveFn isActive { nullptr };
    WK26NativeMovieCurrentTimeFn currentTime { nullptr };
    WK26NativeMovieSeekFn seek { nullptr };
    WK26NativeMovieLastErrorFn lastError { nullptr };
    WK26NativeMovieDurationFn duration { nullptr };
    WK26MemFullscreenBeginFn memoryFullscreenBegin { nullptr };
    bool initialized { false };
    bool available { false };
};

NativeMovieFunctions& nativeMovieFunctions()
{
    static NativeMovieFunctions functions;
    if (!functions.initialized) {
        functions.initialized = true;
        functions.present = reinterpret_cast<WK26NativeMoviePresentFn>(dlsym(RTLD_DEFAULT, "wk26_native_movie_present"));
        functions.dismiss = reinterpret_cast<WK26NativeMovieDismissFn>(dlsym(RTLD_DEFAULT, "wk26_native_movie_dismiss"));
        functions.isActive = reinterpret_cast<WK26NativeMovieIsActiveFn>(dlsym(RTLD_DEFAULT, "wk26_native_movie_is_active"));
        functions.currentTime = reinterpret_cast<WK26NativeMovieCurrentTimeFn>(dlsym(RTLD_DEFAULT, "wk26_native_movie_current_time"));
        functions.seek = reinterpret_cast<WK26NativeMovieSeekFn>(dlsym(RTLD_DEFAULT, "wk26_native_movie_seek"));
        functions.lastError = reinterpret_cast<WK26NativeMovieLastErrorFn>(dlsym(RTLD_DEFAULT, "wk26_native_movie_last_error"));
        functions.duration = reinterpret_cast<WK26NativeMovieDurationFn>(dlsym(RTLD_DEFAULT, "wk26_native_movie_duration"));
        functions.memoryFullscreenBegin = reinterpret_cast<WK26MemFullscreenBeginFn>(dlsym(RTLD_DEFAULT, "wk26_mem_fullscreen_begin"));
        functions.available = functions.present && functions.dismiss && functions.isActive && functions.currentTime;
    }
    return functions;
}

bool nativeMovieAvailable()
{
    return nativeMovieFunctions().available;
}

void nativeMovieExitCallback(void* context, double position, BOOL ended);

class MediaPlayerFactoryVLC final : public MediaPlayerFactory {
public:
    MediaPlayerEnums::MediaEngineIdentifier identifier() const final
    {
        return MediaPlayerEnums::MediaEngineIdentifier::MediaFoundation;
    }

    Ref<MediaPlayerPrivateInterface> createMediaEnginePlayer(MediaPlayer& player) const final
    {
        return adoptRef(*new MediaPlayerPrivateVLC(&player));
    }

    void getSupportedTypes(HashSet<String>& types) const final
    {
        static const ASCIILiteral supported[] = {
            "video/mp4"_s, "audio/mp4"_s, "video/x-m4v"_s, "audio/x-m4a"_s, "video/quicktime"_s,
            "video/webm"_s, "audio/webm"_s, "video/x-matroska"_s, "video/ogg"_s, "audio/ogg"_s,
            "application/ogg"_s, "audio/mpeg"_s, "audio/mp3"_s, "audio/aac"_s, "audio/x-aac"_s,
            "audio/flac"_s, "audio/x-flac"_s, "audio/wav"_s, "audio/x-wav"_s, "video/mpeg"_s,
            "video/3gpp"_s, "video/avi"_s, "video/x-msvideo"_s, "video/3gpp2"_s, "video/mp4v-es"_s,
        };
        for (ASCIILiteral type : supported)
            types.add(String(type));

        if (nativeMovieAvailable()) {
            types.add(String("application/vnd.apple.mpegurl"_s));
            types.add(String("application/x-mpegurl"_s));
            types.add(String("audio/x-mpegurl"_s));
            types.add(String("audio/mpegurl"_s));
        }
    }

    MediaPlayer::SupportsType supportsTypeAndCodecs(const MediaEngineSupportParameters& parameters) const final
    {
        if (parameters.isMediaSource || parameters.isMediaStream)
            return MediaPlayer::SupportsType::IsNotSupported;

        String container = parameters.type.containerType().convertToASCIILowercase();
        if (isHLSMimeType(container))
            return nativeMovieAvailable() ? MediaPlayer::SupportsType::IsSupported : MediaPlayer::SupportsType::IsNotSupported;

        if (container.isEmpty() || !isSupportedContainer(container))
            return MediaPlayer::SupportsType::IsNotSupported;

        bool nativeVideoOnly = nativeMovieAvailable() && container.startsWith("video/"_s) && isNativeVideoContainer(container);

        Vector<String> codecs = parameters.type.codecs();
        if (codecs.isEmpty())
            return MediaPlayer::SupportsType::MayBeSupported;

        for (String codec : codecs) {
            codec = codec.convertToASCIILowercase();
            if (!codecAllowed(codec, nativeVideoOnly ? CodecFamily::Native : CodecFamily::VLC))
                return MediaPlayer::SupportsType::IsNotSupported;
        }
        return MediaPlayer::SupportsType::IsSupported;
    }
};

} // namespace


namespace {

void audioPauseNoOp(void*, int64_t)
{
}

void audioResumeNoOp(void*, int64_t)
{
}

void audioDrainNoOp(void*)
{
}

} // namespace

unsigned MediaPlayerPrivateVLC::videoFormat(void** opaque, char* chroma, unsigned* width, unsigned* height, unsigned* pitches, unsigned* lines)
{
    auto* state = static_cast<VLCPlayerState*>(*opaque);
    if (!state || !width || !height || !chroma)
        return 0;

    chroma[0] = 'B';
    chroma[1] = 'G';
    chroma[2] = 'R';
    chroma[3] = 'X';

    unsigned frameWidth = *width;
    unsigned frameHeight = *height;
    unsigned bytesPerRow = frameWidth * 4;
    {
        Locker locker { state->frameLock };
        if (state->currentFrame) {
            fastFree(state->currentFrame);
            state->currentFrame = nullptr;
        }
        if (state->publishedFrame) {
            fastFree(state->publishedFrame);
            state->publishedFrame = nullptr;
        }
        for (void* frame : state->spareFrames)
            fastFree(frame);
        state->spareFrames.clear();
        state->frameWidth = frameWidth;
        state->frameHeight = frameHeight;
        state->frameBytesPerRow = bytesPerRow;
        state->frameSize = bytesPerRow * frameHeight;
    }
    state->width = frameWidth;
    state->height = frameHeight;
    state->videoTrackSeen = true;
    state->hasPicture = false;

    if (pitches)
        pitches[0] = bytesPerRow;
    if (lines)
        lines[0] = frameHeight;
    return 1;
}

void* MediaPlayerPrivateVLC::videoLock(void* opaque, void** planes)
{
    auto* state = static_cast<VLCPlayerState*>(opaque);
    if (!state || !planes)
        return nullptr;

    Locker locker { state->frameLock };
    if (!state->frameSize)
        return nullptr;
    if (!state->currentFrame) {
        if (!state->spareFrames.isEmpty()) {
            state->currentFrame = state->spareFrames.last();
            state->spareFrames.removeLast();
        } else {
            state->currentFrame = fastMalloc(state->frameSize);
            if (!state->currentFrame)
                return nullptr;
        }
    }
    planes[0] = state->currentFrame;
    return state->currentFrame;
}

void MediaPlayerPrivateVLC::videoUnlock(void*, void*, void**)
{
}

void MediaPlayerPrivateVLC::videoDisplay(void* opaque, void*)
{
    auto* state = static_cast<VLCPlayerState*>(opaque);
    if (!state)
        return;

    bool published = false;
    {
        Locker locker { state->frameLock };
        if (state->currentFrame && state->frameSize) {
            if (state->publishedFrame)
                returnFrameLocked(*state, state->publishedFrame);
            state->publishedFrame = state->currentFrame;
            state->currentFrame = nullptr;
            published = true;
        }
    }
    if (!published)
        return;

    state->hasPicture = true;
    RefPtr<VLCPlayerState> protectedState(state);
    WTF::callOnMainThread([protectedState] {
        RefPtr player = protectedState->player.get();
        MediaPlayerPrivateVLC* engine = protectedState->engine;
        if (player) {
            player->readyStateChanged();
            player->characteristicChanged();
            player->sizeChanged();
            player->firstVideoFrameAvailable();
            player->repaint();
        }
        if (engine && engine->m_playRequested && !engine->m_playing && engine->m_mp) {
            engine->m_playRequested = false;
            libvlc_media_player_set_pause(engine->m_mp, 1);
        }
    });
}

int MediaPlayerPrivateVLC::audioFormat(void** opaque, char* chroma, unsigned* rate, unsigned* channels)
{
    auto* state = static_cast<VLCPlayerState*>(*opaque);
    if (!state || !chroma || !rate || !channels)
        return -1;

    chroma[0] = 'S';
    chroma[1] = '1';
    chroma[2] = '6';
    chroma[3] = 'N';

    unsigned channelCount = *channels;
    if (channelCount > 2)
        channelCount = 2;
    *channels = channelCount;

    {
        Locker locker { state->audioLock };
        state->audioSampleRate = *rate;
        state->audioChannels = channelCount;
        state->audioSamples.clear();
        state->audioReadOffset = 0;
    }
    state->audioTrackSeen = true;

    RefPtr<VLCPlayerState> protectedState(state);
    WTF::callOnMainThread([protectedState] {
        if (protectedState->engine)
            protectedState->engine->audioFormatReady();
        if (RefPtr player = protectedState->player.get())
            player->characteristicChanged();
    });
    return 0;
}

void MediaPlayerPrivateVLC::audioPlay(void* opaque, void* samples, unsigned frameCount)
{
    auto* state = static_cast<VLCPlayerState*>(opaque);
    if (!state || !samples || !frameCount)
        return;

    Locker locker { state->audioLock };
    unsigned channels = state->audioChannels;
    if (!channels)
        return;

    size_t sampleCount = static_cast<size_t>(frameCount) * channels;
    const auto* source = static_cast<const int16_t*>(samples);
    state->audioSamples.append(std::span<const int16_t>(source, sampleCount));

    size_t byteCap = static_cast<size_t>(state->audioSampleRate) * channels * 4;
    if (!byteCap)
        byteCap = state->audioChannels * 48000 * 4;
    size_t sampleCap = byteCap / sizeof(int16_t);
    if (state->audioSamples.size() > sampleCap) {
        size_t removeCount = state->audioSamples.size() - sampleCap;
        if (removeCount > state->audioReadOffset)
            removeCount = state->audioReadOffset;
        if (removeCount)
            state->audioSamples.removeAt(0, removeCount);
    }
}

void MediaPlayerPrivateVLC::audioFlush(void* opaque, int64_t)
{
    auto* state = static_cast<VLCPlayerState*>(opaque);
    if (!state)
        return;
    Locker locker { state->audioLock };
    state->audioSamples.clear();
    state->audioReadOffset = 0;
}

void MediaPlayerPrivateVLC::audioDrain(void*)
{
}

void audioQueueOutputCallback(void* context, AudioQueueRef queue, AudioQueueBufferRef buffer)
{
    auto* output = static_cast<VLCAudioOutput*>(context);
    if (!output || !output->state || !buffer)
        return;
    VLCPlayerState* state = output->state.get();
    size_t bytes = buffer->mAudioDataBytesCapacity;
    auto* destination = static_cast<int16_t*>(buffer->mAudioData);
    size_t sampleCapacity = bytes / sizeof(int16_t);
    memset(destination, 0, bytes);

    {
        Locker locker { state->audioLock };
        size_t available = state->audioSamples.size() - state->audioReadOffset;
        size_t take = available < sampleCapacity ? available : sampleCapacity;
        if (take) {
            memcpy(destination, state->audioSamples.span().data() + state->audioReadOffset, take * sizeof(int16_t));
            state->audioReadOffset += take;
            if (state->audioReadOffset > 8192) {
                state->audioSamples.removeAt(0, state->audioReadOffset);
                state->audioReadOffset = 0;
            }
        }
    }

    buffer->mAudioDataByteSize = static_cast<UInt32>(bytes);
    AudioQueueEnqueueBuffer(queue, buffer, 0, nullptr);
}

void MediaPlayerPrivateVLC::eventCallback(const libvlc_event_t* event, void* opaque)
{
    auto* state = static_cast<VLCPlayerState*>(opaque);
    if (!event || !state)
        return;

    switch (event->type) {
    case 0x104:
    case 0x105: {
        RefPtr<VLCPlayerState> protectedState(state);
        WTF::callOnMainThread([protectedState] {
            if (RefPtr player = protectedState->player.get())
                player->playbackStateChanged();
        });
        break;
    }
    case 0x109: {
        state->ended = true;
        RefPtr<VLCPlayerState> protectedState(state);
        WTF::callOnMainThread([protectedState] {
            if (RefPtr player = protectedState->player.get()) {
                player->timeChanged();
                player->playbackStateChanged();
            }
        });
        break;
    }
    case 0x10a: {
        state->error = true;
        RefPtr<VLCPlayerState> protectedState(state);
        WTF::callOnMainThread([protectedState] {
            if (RefPtr player = protectedState->player.get())
                player->networkStateChanged();
        });
        break;
    }
    case 0x10b: {
        RefPtr<VLCPlayerState> protectedState(state);
        WTF::callOnMainThread([protectedState] {
            if (RefPtr player = protectedState->player.get())
                player->timeChanged();
        });
        break;
    }
    case 0x111: {
        state->lengthMicroseconds = event->u.media_player_length_changed.new_length;
        RefPtr<VLCPlayerState> protectedState(state);
        WTF::callOnMainThread([protectedState] {
            if (RefPtr player = protectedState->player.get()) {
                player->durationChanged();
                player->readyStateChanged();
            }
            if (protectedState->engine)
                protectedState->engine->maybeRequestFirstFrame(nullptr, false);
        });
        break;
    }
    case 0x112: {
        RefPtr<VLCPlayerState> protectedState(state);
        WTF::callOnMainThread([protectedState] {
            if (RefPtr player = protectedState->player.get()) {
                player->sizeChanged();
                player->readyStateChanged();
            }
        });
        break;
    }
    default:
        break;
    }
}

libvlc_instance_t* MediaPlayerPrivateVLC::createInstanceIfNeeded()
{
    if (m_instance)
        return m_instance;
    m_instance = createVLCInstance();
    if (!m_instance && m_state)
        m_state->error = true;
    return m_instance;
}


MediaPlayerPrivateVLC::MediaPlayerPrivateVLC(MediaPlayer* player)
    : m_player(player)
{
    m_state = adoptRef(*new VLCPlayerState);
    m_state->player = ThreadSafeWeakPtr<MediaPlayer>(player);
    m_state->engine = this;
}

MediaPlayerPrivateVLC::~MediaPlayerPrivateVLC()
{
    tearDown();
}

void MediaPlayerPrivateVLC::tearDown()
{
    FirstFrameCapture::singleton().forget(*this);
    if (m_state)
        m_state->engine = nullptr;

    if (m_nativeMovieActive) {
        auto& functions = nativeMovieFunctions();
        if (functions.dismiss)
            functions.dismiss();
    }
    if (m_nativeMovieToken) {
        m_nativeMovieToken->engine = nullptr;
        m_nativeMovieToken = nullptr;
    }
    m_nativeMovieActive = false;
    m_nativeFastPath = false;
    m_playing = false;
    m_playRequested = false;
    m_seeking = false;

    stopAudioQueue(true);
    m_audioOutput.reset();

    if (m_mp) {
        libvlc_media_player_stop_async(m_mp);
        if (m_state) {
            Locker locker { m_state->stopLock };
            for (int i = 0; i < 50; ++i) {
                if (isStoppedVLCState(libvlc_media_player_get_state(m_mp)))
                    break;
                m_state->stopCondition.waitUntil(m_state->stopLock, MonotonicTime::now() + Seconds(0.02));
            }
        }
        libvlc_media_player_release(m_mp);
        m_mp = nullptr;
    }
    if (m_media) {
        libvlc_media_release(m_media);
        m_media = nullptr;
    }
    if (m_stream) {
        m_stream->close();
        m_stream = nullptr;
    }
    if (m_instance) {
        libvlc_release(m_instance);
        m_instance = nullptr;
    }

    m_image = nullptr;
    m_hasImage = false;
    m_firstFrameState = 0;
    m_firstFrameRequestCount = 0;
    m_buffered = PlatformTimeRanges();

    if (m_state) {
        m_state->ended = false;
        m_state->error = false;
        m_state->hasPicture = false;
        m_state->videoTrackSeen = false;
        m_state->audioTrackSeen = false;
        m_state->lengthMicroseconds = 0;
        Locker frameLocker { m_state->frameLock };
        if (m_state->currentFrame) {
            fastFree(m_state->currentFrame);
            m_state->currentFrame = nullptr;
        }
        if (m_state->publishedFrame) {
            fastFree(m_state->publishedFrame);
            m_state->publishedFrame = nullptr;
        }
        for (void* frame : m_state->spareFrames)
            fastFree(frame);
        m_state->spareFrames.clear();
        m_state->frameSize = 0;
        m_state->frameWidth = 0;
        m_state->frameHeight = 0;
        m_state->frameBytesPerRow = 0;
    }

    if (m_state) {
        Locker audioLocker { m_state->audioLock };
        m_state->audioSamples.clear();
        m_state->audioReadOffset = 0;
    }
}

void MediaPlayerPrivateVLC::cancelLoad()
{
    tearDown();
    m_networkState = MediaPlayer::NetworkState::Empty;
}

bool MediaPlayerPrivateVLC::hlsNativeEnabled()
{
    return nativeMovieAvailable();
}

bool MediaPlayerPrivateVLC::urlLooksLikeHLS(const String& url)
{
    String normalized = normalizedURL(url);
    if (normalized.isEmpty())
        return false;
    if (normalized.endsWith(".m3u8"_s) || normalized.endsWith(".m3u"_s))
        return true;
    if (normalized.find("/hls_variant/"_s) != notFound)
        return true;
    return normalized.find("/hls_playlist/"_s) != notFound;
}

bool MediaPlayerPrivateVLC::nativeWillPlay() const
{
    auto* self = const_cast<MediaPlayerPrivateVLC*>(this);
    if (!self->hlsNativeEnabled() || m_url.isEmpty())
        return false;
    return m_url.startsWith("http://"_s) || m_url.startsWith("https://"_s) || m_url.startsWith("file://"_s);
}

void MediaPlayerPrivateVLC::load(const URL&, const LoadOptions&, MediaSourcePrivateClient&)
{
    m_networkState = MediaPlayer::NetworkState::FormatError;
    if (RefPtr player = lockPlayer())
        player->networkStateChanged();
}

void MediaPlayerPrivateVLC::load(const String& url)
{
    tearDown();

    if (!m_state) {
        m_state = adoptRef(*new VLCPlayerState);
        m_state->player = ThreadSafeWeakPtr<MediaPlayer>(m_player.get());
    }
    m_state->engine = this;
    m_url = url;
    m_networkState = MediaPlayer::NetworkState::Empty;
    m_buffered = PlatformTimeRanges();
    m_nativePosition = 0;
    m_nativeDuration = 0;

    if (hlsNativeEnabled() && urlLooksLikeHLS(url) && nativeWillPlay()) {
        m_nativeFastPath = true;
        m_state->videoTrackSeen = true;
        m_state->audioTrackSeen = true;
        m_networkState = MediaPlayer::NetworkState::Loaded;
        if (RefPtr player = lockPlayer()) {
            player->networkStateChanged();
            player->readyStateChanged();
            player->characteristicChanged();
        }
        return;
    }

    m_nativeFastPath = false;
    libvlc_instance_t* instance = createInstanceIfNeeded();
    if (!instance) {
        m_networkState = MediaPlayer::NetworkState::FormatError;
        if (RefPtr player = lockPlayer())
            player->networkStateChanged();
        return;
    }

    RefPtr<MediaPlayer> player = lockPlayer();
    m_stream = VLCMediaStream::create(player.get(), m_url);
    m_stream->start();
    m_media = mediaForStream(instance, m_stream.get());
    if (!m_media) {
        m_stream->close();
        m_stream = nullptr;
        m_networkState = MediaPlayer::NetworkState::FormatError;
        if (RefPtr player = lockPlayer())
            player->networkStateChanged();
        return;
    }

    if (nativeWillPlay())
        libvlc_media_add_option(m_media, ":no-video");

    m_mp = libvlc_media_player_new_from_media(instance, m_media);
    if (!m_mp) {
        libvlc_media_release(m_media);
        m_media = nullptr;
        m_stream->close();
        m_stream = nullptr;
        m_networkState = MediaPlayer::NetworkState::FormatError;
        if (RefPtr player = lockPlayer())
            player->networkStateChanged();
        return;
    }

    libvlc_video_set_format_callbacks(m_mp, videoFormat, nullptr);
    libvlc_video_set_callbacks(m_mp, videoLock, videoUnlock, videoDisplay, m_state.get());
    libvlc_audio_set_format_callbacks(m_mp, audioFormat, nullptr);
    libvlc_audio_set_callbacks(m_mp, audioPlay, audioPauseNoOp, audioResumeNoOp, audioFlush, audioDrainNoOp, m_state.get());

    if (libvlc_event_manager_t* manager = libvlc_media_player_event_manager(m_mp)) {
        static const int events[] = { 0x104, 0x105, 0x109, 0x10a, 0x111, 0x10b, 0x112 };
        for (int event : events)
            libvlc_event_attach(manager, event, eventCallback, m_state.get());
    }

    m_networkState = MediaPlayer::NetworkState::Loading;
    if (RefPtr player = lockPlayer()) {
        player->networkStateChanged();
        player->readyStateChanged();
    }

    if (m_mp && !m_playing && !m_playRequested) {
        m_playRequested = true;
        libvlc_media_player_play(m_mp);
    }
}

void MediaPlayerPrivateVLC::prepareToPlay()
{
    if (!m_mp || m_playing || m_playRequested)
        return;
    m_playRequested = true;
    libvlc_media_player_play(m_mp);
}

void MediaPlayerPrivateVLC::prerollFinished()
{
    if (m_playRequested && !m_playing && m_mp) {
        m_playRequested = false;
        libvlc_media_player_set_pause(m_mp, 1);
    }
}

void MediaPlayerPrivateVLC::audioFormatReady()
{
    if (!m_nativeMovieActive && m_playing)
        startAudioQueueIfNeeded();
}

bool MediaPlayerPrivateVLC::presentNativeFullscreen()
{
    if (m_nativeMovieActive)
        return true;
    if (!hlsNativeEnabled() || !demuxerHasVideoTrack())
        return false;
    if (!(m_url.startsWith("http://"_s) || m_url.startsWith("https://"_s) || m_url.startsWith("file://"_s)))
        return false;

    auto& functions = nativeMovieFunctions();
    if (!functions.present || !functions.dismiss || !functions.isActive || !functions.currentTime)
        return false;

    double position = currentTime().toDouble();
    if (position > 1000000.0 || position < 0)
        position = 0;
    double mediaDuration = duration().toDouble();
    double start = position;
    if (mediaDuration > 0 && start >= mediaDuration - 0.5)
        start = 0;
    if (mediaDuration <= 0)
        start = position;

    m_nativePosition = start;
    if (functions.memoryFullscreenBegin)
        functions.memoryFullscreenBegin();

    RefPtr<NativeMovieToken> token = adoptRef(*new NativeMovieToken(this));
    m_nativeMovieToken = token;
    m_nativeMovieActive = true;

    CString utf8 = m_url.utf8();
    int started = functions.present(utf8.data(), start, nativeMovieExitCallback, token.get());
    if (!started) {
        m_nativeMovieActive = false;
        token->engine = nullptr;
        m_nativeMovieToken = nullptr;
        return false;
    }
    return true;
}

void MediaPlayerPrivateVLC::nativeMovieDidExit(double position, bool ended)
{
    if (!m_nativeMovieActive)
        return;
    m_nativeMovieActive = false;
    m_playing = false;
    m_nativePosition = position;

    if (m_nativeMovieToken) {
        m_nativeMovieToken->engine = nullptr;
        m_nativeMovieToken = nullptr;
    }

    auto& functions = nativeMovieFunctions();
    bool failed = functions.lastError && functions.lastError() != 0;
    if (failed) {
        m_networkState = MediaPlayer::NetworkState::FormatError;
        if (m_state)
            m_state->error = true;
        if (RefPtr player = lockPlayer()) {
            player->networkStateChanged();
            player->readyStateChanged();
        }
        return;
    }

    if (!m_nativeFastPath) {
        if (ended) {
            if (m_state)
                m_state->ended = true;
        } else if (m_mp) {
            if (m_state) {
                m_state->ended = false;
                Locker locker { m_state->audioLock };
                m_state->audioSamples.clear();
                m_state->audioReadOffset = 0;
            }
            libvlc_media_player_set_time(m_mp, static_cast<int64_t>(position * 1000.0), true);
        }
    }

    if (RefPtr player = lockPlayer()) {
        player->timeChanged();
        player->playbackStateChanged();
    }
}

void MediaPlayerPrivateVLC::play()
{
    if (m_nativeFastPath) {
        if (m_muted) {
            m_playing = false;
            if (RefPtr player = lockPlayer())
                player->playbackStateChanged();
            return;
        }
        m_playing = true;
        if (presentNativeFullscreen()) {
            if (RefPtr player = lockPlayer())
                player->playbackStateChanged();
        } else {
            m_networkState = MediaPlayer::NetworkState::FormatError;
            m_playing = false;
            if (RefPtr player = lockPlayer())
                player->networkStateChanged();
        }
        return;
    }

    if (!m_mp)
        return;

    if (m_muted && nativeWillPlay()) {
        m_playing = false;
        if (RefPtr player = lockPlayer())
            player->playbackStateChanged();
        maybeRequestFirstFrame(nullptr, true);
        return;
    }

    m_playRequested = false;
    m_playing = true;
    FirstFrameCapture::singleton().forget(*this);
    if (m_state)
        m_state->ended = false;

    if (presentNativeFullscreen()) {
        stopAudioQueue(false);
        if (nativeWillPlay())
            libvlc_media_player_stop_async(m_mp);
        else
            libvlc_media_player_set_pause(m_mp, 1);
        if (RefPtr player = lockPlayer())
            player->playbackStateChanged();
        return;
    }

    startAudioQueueIfNeeded();
    int state = libvlc_media_player_get_state(m_mp);
    if (state == 4)
        libvlc_media_player_set_pause(m_mp, 0);
    else if (state != 3)
        libvlc_media_player_play(m_mp);
    if (RefPtr player = lockPlayer())
        player->playbackStateChanged();
}

void MediaPlayerPrivateVLC::pause()
{
    if (m_nativeFastPath) {
        m_playing = false;
        auto& functions = nativeMovieFunctions();
        if (m_nativeMovieActive && functions.dismiss) {
            functions.dismiss();
            return;
        }
        if (RefPtr player = lockPlayer())
            player->playbackStateChanged();
        return;
    }

    if (!m_mp)
        return;
    m_playing = false;
    if (m_nativeMovieActive) {
        auto& functions = nativeMovieFunctions();
        if (functions.dismiss)
            functions.dismiss();
        return;
    }
    libvlc_media_player_set_pause(m_mp, 1);
    stopAudioQueue(false);
    if (RefPtr player = lockPlayer())
        player->playbackStateChanged();
}


MediaTime MediaPlayerPrivateVLC::currentTime() const
{
    if (m_nativeFastPath) {
        auto& functions = nativeMovieFunctions();
        if (m_nativeMovieActive && functions.currentTime) {
            double native = functions.currentTime();
            if (native >= 0)
                const_cast<MediaPlayerPrivateVLC*>(this)->m_nativePosition = native;
        }
        return MediaTime::createWithDouble(m_nativePosition);
    }
    if (!m_mp)
        return MediaTime::zeroTime();
    if (m_state && m_state->ended)
        return duration();
    auto& functions = nativeMovieFunctions();
    if (m_nativeMovieActive && functions.currentTime) {
        double native = functions.currentTime();
        if (native >= 0) {
            const_cast<MediaPlayerPrivateVLC*>(this)->m_nativePosition = native;
            return MediaTime::createWithDouble(native);
        }
    }
    int64_t milliseconds = libvlc_media_player_get_time(m_mp);
    if (milliseconds < 0)
        milliseconds = 0;
    return MediaTime::createWithDouble(static_cast<double>(milliseconds) / 1000.0);
}

MediaTime MediaPlayerPrivateVLC::duration() const
{
    int64_t length = m_state ? m_state->lengthMicroseconds.load() : 0;
    if (length > 0)
        return MediaTime::createWithDouble(static_cast<double>(length) / 1000.0);
    return MediaTime::positiveInfiniteTime();
}

void MediaPlayerPrivateVLC::seekToTarget(const SeekTarget& target)
{
    double seconds = target.time.toDouble();
    if (seconds < 0)
        seconds = 0;

    if (m_nativeFastPath) {
        m_nativePosition = seconds;
        auto& functions = nativeMovieFunctions();
        if (m_nativeMovieActive && functions.seek)
            functions.seek(seconds);
        m_seeking = false;
        if (RefPtr player = lockPlayer())
            player->timeChanged();
        return;
    }
    if (!m_mp)
        return;

    m_seeking = true;
    if (m_nativeMovieActive) {
        m_nativePosition = seconds;
        auto& functions = nativeMovieFunctions();
        if (functions.seek)
            functions.seek(seconds);
        m_seeking = false;
        if (RefPtr player = lockPlayer())
            player->timeChanged();
        return;
    }

    if (m_state)
        m_state->ended = false;
    libvlc_media_player_set_time(m_mp, static_cast<int64_t>(seconds * 1000.0), true);
    m_seeking = false;
    if (RefPtr player = lockPlayer())
        player->timeChanged();
}

bool MediaPlayerPrivateVLC::seeking() const
{
    return m_seeking;
}

void MediaPlayerPrivateVLC::setRateDouble(double rate)
{
    m_rate = rate;
    if (m_mp)
        libvlc_media_player_set_rate(m_mp, static_cast<float>(rate));
}

double MediaPlayerPrivateVLC::rate() const
{
    return m_playing ? m_rate : 0;
}

void MediaPlayerPrivateVLC::setVolumeDouble(double volume)
{
    m_volume = volume;
    if (m_audioOutput && m_audioOutput->queue) {
        float value = m_muted ? 0.0f : static_cast<float>(volume);
        AudioQueueSetParameter(m_audioOutput->queue, kAudioQueueParam_Volume, value);
    }
}

void MediaPlayerPrivateVLC::setMuted(bool muted)
{
    m_muted = muted;
    if (m_audioOutput && m_audioOutput->queue) {
        float value = muted ? 0.0f : static_cast<float>(m_volume);
        AudioQueueSetParameter(m_audioOutput->queue, kAudioQueueParam_Volume, value);
    }
}

void MediaPlayerPrivateVLC::setPreload(MediaPlayer::Preload preload)
{
    if (preload == MediaPlayer::Preload::None || !m_mp || m_playing || m_playRequested)
        return;
    if (!m_state || m_state->hasPicture)
        return;
    m_playRequested = true;
    libvlc_media_player_play(m_mp);
}

void MediaPlayerPrivateVLC::setPageIsVisible(bool visible)
{
    m_pageVisible = visible;
    if (visible)
        maybeRequestFirstFrame(nullptr, false);
}

void MediaPlayerPrivateVLC::setVisibleInViewport(bool visible)
{
    m_visibleInViewport = visible;
    if (visible)
        maybeRequestFirstFrame(nullptr, false);
}

void MediaPlayerPrivateVLC::setPresentationSize(const IntSize& size)
{
    m_presentationSize = size;
    maybeRequestFirstFrame(nullptr, false);
}

bool MediaPlayerPrivateVLC::paused() const
{
    if (m_nativeFastPath)
        return !(m_nativeMovieActive || m_playing);
    if (!m_mp)
        return true;
    if (m_state && m_state->ended)
        return true;
    if (m_nativeMovieActive)
        return false;
    return !m_playing;
}

MediaPlayer::NetworkState MediaPlayerPrivateVLC::networkState() const
{
    if (m_state && m_state->error)
        return MediaPlayer::NetworkState::DecodeError;
    if (m_state && m_state->ended)
        return MediaPlayer::NetworkState::Loaded;
    return m_networkState;
}

MediaPlayer::ReadyState MediaPlayerPrivateVLC::readyState() const
{
    if (m_nativeFastPath)
        return MediaPlayer::ReadyState::HaveEnoughData;
    if (!m_state || m_state->error)
        return MediaPlayer::ReadyState::HaveNothing;

    if (m_state->lengthMicroseconds > 0) {
        if (!m_state->hasPicture && !m_state->audioTrackSeen)
            return m_state->videoTrackSeen ? MediaPlayer::ReadyState::HaveMetadata : MediaPlayer::ReadyState::HaveNothing;
        if (!m_state->hasPicture && m_state->videoTrackSeen)
            return MediaPlayer::ReadyState::HaveMetadata;
        return MediaPlayer::ReadyState::HaveEnoughData;
    }
    if (m_state->hasPicture || m_state->audioTrackSeen || m_state->videoTrackSeen)
        return MediaPlayer::ReadyState::HaveMetadata;
    return MediaPlayer::ReadyState::HaveNothing;
}

const PlatformTimeRanges& MediaPlayerPrivateVLC::seekable() const
{
    MediaTime maximum = maxTimeSeekable();
    bool canSeek = m_nativeFastPath || (m_mp && libvlc_media_player_is_seekable(m_mp));
    if (canSeek && maximum > MediaTime::zeroTime())
        m_seekable = PlatformTimeRanges(MediaTime::zeroTime(), maximum);
    else
        m_seekable = PlatformTimeRanges();
    return m_seekable;
}

MediaTime MediaPlayerPrivateVLC::maxTimeSeekable() const
{
    if (m_nativeFastPath) {
        double nativeDuration = m_nativeDuration;
        auto& functions = nativeMovieFunctions();
        if (m_nativeMovieActive && functions.duration) {
            double reported = functions.duration();
            if (reported > 0)
                const_cast<MediaPlayerPrivateVLC*>(this)->m_nativeDuration = reported;
            nativeDuration = m_nativeDuration;
        }
        if (nativeDuration > 0)
            return MediaTime::createWithDouble(nativeDuration);
        return MediaTime::zeroTime();
    }
    int64_t length = m_state ? m_state->lengthMicroseconds.load() : 0;
    if (length > 0)
        return MediaTime::createWithDouble(static_cast<double>(length) / 1000.0);
    return MediaTime::zeroTime();
}

const PlatformTimeRanges& MediaPlayerPrivateVLC::buffered() const
{
    MediaTime maximum = maxTimeSeekable();
    if (maximum > MediaTime::zeroTime()) {
        MediaTime end = maximum;
        if (!m_nativeFastPath && m_state && !m_state->ended) {
            MediaTime current = currentTime();
            if (current < maximum)
                end = current;
        }
        if (end > MediaTime::zeroTime()) {
            m_buffered = PlatformTimeRanges(MediaTime::zeroTime(), end);
            return m_buffered;
        }
    }
    m_buffered = PlatformTimeRanges();
    return m_buffered;
}

bool MediaPlayerPrivateVLC::didLoadingProgress() const
{
    if (m_nativeFastPath)
        return m_nativeMovieActive;
    return false;
}

FloatSize MediaPlayerPrivateVLC::naturalSize() const
{
    unsigned width = 0;
    unsigned height = 0;
    if (m_mp && libvlc_video_get_size(m_mp, 0, &width, &height) == 0 && width && height)
        return FloatSize(static_cast<float>(width), static_cast<float>(height));
    if (m_state) {
        width = m_state->width.load();
        height = m_state->height.load();
    }
    if (width && height)
        return FloatSize(static_cast<float>(width), static_cast<float>(height));
    return FloatSize(0, 0);
}

bool MediaPlayerPrivateVLC::hasVideo() const
{
    return demuxerHasVideoTrack();
}

bool MediaPlayerPrivateVLC::hasAudio() const
{
    return m_state && m_state->audioTrackSeen;
}

bool MediaPlayerPrivateVLC::demuxerHasVideoTrack() const
{
    if (m_state && m_state->videoTrackSeen)
        return true;
    if (!m_media)
        return false;
    libvlc_media_tracklist_t* tracklist = libvlc_media_get_tracklist(m_media, 1);
    if (!tracklist)
        return false;
    size_t count = libvlc_media_tracklist_count(tracklist);
    libvlc_media_tracklist_delete(tracklist);
    return count != 0;
}

bool MediaPlayerPrivateVLC::hasAvailableVideoFrame() const
{
    return m_hasImage || (m_state && m_state->hasPicture);
}

std::optional<VideoPlaybackQualityMetrics> MediaPlayerPrivateVLC::videoPlaybackQualityMetrics()
{
    return std::nullopt;
}

RefPtr<NativeImage> MediaPlayerPrivateVLC::nativeImageForCurrentTime()
{
    if (!m_state)
        return nullptr;

    void* data = nullptr;
    unsigned width = 0;
    unsigned height = 0;
    unsigned bytesPerRow = 0;
    {
        Locker locker { m_state->frameLock };
        if (!m_state->publishedFrame)
            return nullptr;
        data = m_state->publishedFrame;
        m_state->publishedFrame = nullptr;
        width = m_state->frameWidth;
        height = m_state->frameHeight;
        bytesPerRow = m_state->frameBytesPerRow;
    }
    if (!data || !width || !height || !bytesPerRow) {
        if (data)
            fastFree(data);
        return nullptr;
    }

    auto* context = new FrameReleaseContext { RefPtr<VLCPlayerState>(m_state), data };
    RetainPtr<CGDataProviderRef> provider = adoptCF(CGDataProviderCreateWithData(context, data, static_cast<size_t>(bytesPerRow) * height, releaseRecycledFrame));
    if (!provider) {
        if (context->state) {
            Locker locker { context->state->frameLock };
            returnFrameLocked(*context->state, data);
        }
        delete context;
        return nullptr;
    }
    RetainPtr<CGColorSpaceRef> colorSpace = adoptCF(CGColorSpaceCreateDeviceRGB());
    RetainPtr<CGImageRef> image = adoptCF(CGImageCreate(width, height, 8, 32, bytesPerRow, colorSpace.get(), 0x2006, provider.get(), nullptr, false, kCGRenderingIntentDefault));
    if (!image)
        return nullptr;

    if (m_mp) {
        unsigned reportedWidth = 0;
        unsigned reportedHeight = 0;
        if (libvlc_video_get_size(m_mp, 0, &reportedWidth, &reportedHeight) == 0 && reportedWidth && reportedHeight) {
            if (m_state) {
                m_state->width = reportedWidth;
                m_state->height = reportedHeight;
            }
            if (reportedWidth < width || reportedHeight < height) {
                CGRect crop = CGRectMake(0, 0, reportedWidth, reportedHeight);
                RetainPtr<CGImageRef> cropped = adoptCF(CGImageCreateWithImageInRect(image.get(), crop));
                if (cropped)
                    image = WTF::move(cropped);
            }
        }
    }

    return NativeImage::createTransient(WTF::move(image));
}

void MediaPlayerPrivateVLC::paint(GraphicsContext& context, const FloatRect& destination)
{
    RefPtr<NativeImage> image = nativeImageForCurrentTime();
    if (image)
        m_image = WTF::move(image);
    if (!m_image)
        return;

    FloatRect source(FloatPoint(0, 0), FloatSize(m_image->size()));
    context.drawNativeImage(*m_image, destination, source, ImagePaintingOptions());
}

DestinationColorSpace MediaPlayerPrivateVLC::colorSpace()
{
    return DestinationColorSpace::SRGB();
}

void MediaPlayerPrivateVLC::firstFrameCaptured(RefPtr<NativeImage>&& image, unsigned width, unsigned height)
{
    if (!image || !width || !height) {
        m_firstFrameState = 4;
        return;
    }

    m_firstFrameState = 3;
    m_hasImage = true;
    m_image = WTF::move(image);
    if (m_state) {
        m_state->width = width;
        m_state->height = height;
    }

    if (RefPtr player = lockPlayer()) {
        player->sizeChanged();
        player->characteristicChanged();
        player->firstVideoFrameAvailable();
        player->repaint();
    }
}

void MediaPlayerPrivateVLC::maybeRequestFirstFrame(const char*, bool fromPlay)
{
    if (m_firstFrameState >= 1 && m_firstFrameState <= 3)
        return;
    if (m_firstFrameState == 4) {
        if (!fromPlay || m_firstFrameRequestCount >= 2)
            return;
    } else if (m_firstFrameRequestCount > 1)
        return;

    if (!m_mp || m_nativeFastPath || !nativeWillPlay() || m_playing || m_nativeMovieActive || m_hasImage)
        return;
    if (!m_state || m_state->hasPicture || m_state->error)
        return;
    if (m_state->lengthMicroseconds <= 0 && !m_state->videoTrackSeen)
        return;
    if (!demuxerHasVideoTrack())
        return;
    if (!m_pageVisible || !m_visibleInViewport)
        return;

    RefPtr player = lockPlayer();
    if (!player)
        return;

    IntSize presentation = player->presentationSize();
    if (presentation.width() < 1 || presentation.height() < 1)
        presentation = m_presentationSize;
    if (presentation.width() < 32 || presentation.height() < 32)
        return;

    m_presentationSize = presentation;
    if (player->doesHaveAttribute("poster"_s))
        return;

    FirstFrameCapture::singleton().request(*this);
}

void MediaPlayerPrivateVLC::startAudioQueueIfNeeded()
{
    if (!m_state)
        return;

    unsigned channels = 0;
    unsigned sampleRate = 0;
    {
        Locker locker { m_state->audioLock };
        channels = m_state->audioChannels;
        sampleRate = m_state->audioSampleRate;
    }
    if (!channels || !sampleRate)
        return;

    if (m_audioOutput && m_audioOutput->queue) {
        if (m_audioOutput->channels == channels && m_audioOutput->sampleRate == sampleRate) {
            if (!m_audioOutput->running)
                m_audioOutput->running = AudioQueueStart(m_audioOutput->queue, nullptr) == 0;
            return;
        }
        stopAudioQueue(true);
    }

    if (!m_audioOutput)
        m_audioOutput = std::make_unique<VLCAudioOutput>();
    m_audioOutput->channels = channels;
    m_audioOutput->sampleRate = sampleRate;
    m_audioOutput->state = m_state;

    @autoreleasepool {
        AVAudioSession* session = [AVAudioSession sharedInstance];
        NSError* error = nil;
        [session setCategory:AVAudioSessionCategoryPlayback error:&error];
        [session setActive:YES error:&error];
    }

    AudioStreamBasicDescription format;
    memset(&format, 0, sizeof(format));
    format.mSampleRate = sampleRate;
    format.mFormatID = kAudioFormatLinearPCM;
    format.mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked;
    format.mBytesPerPacket = 2 * channels;
    format.mFramesPerPacket = 1;
    format.mBytesPerFrame = 2 * channels;
    format.mChannelsPerFrame = channels;
    format.mBitsPerChannel = 16;

    OSStatus status = AudioQueueNewOutput(&format, audioQueueOutputCallback, m_audioOutput.get(), nullptr, nullptr, 0, &m_audioOutput->queue);
    if (status != noErr || !m_audioOutput->queue) {
        m_audioOutput->queue = nullptr;
        return;
    }

    UInt32 bufferBytes = format.mBytesPerFrame << 11;
    m_audioOutput->bufferBytes = bufferBytes;
    for (unsigned i = 0; i < 3; ++i) {
        if (AudioQueueAllocateBuffer(m_audioOutput->queue, bufferBytes, &m_audioOutput->buffers[i]) != noErr)
            continue;
        memset(m_audioOutput->buffers[i]->mAudioData, 0, bufferBytes);
        m_audioOutput->buffers[i]->mAudioDataByteSize = bufferBytes;
        AudioQueueEnqueueBuffer(m_audioOutput->queue, m_audioOutput->buffers[i], 0, nullptr);
    }

    float volume = m_muted ? 0.0f : static_cast<float>(m_volume);
    AudioQueueSetParameter(m_audioOutput->queue, kAudioQueueParam_Volume, volume);
    m_audioOutput->running = AudioQueueStart(m_audioOutput->queue, nullptr) == 0;
}

void MediaPlayerPrivateVLC::stopAudioQueue(bool dispose)
{
    if (!m_audioOutput || !m_audioOutput->queue)
        return;

    if (dispose) {
        if (m_audioOutput->running)
            AudioQueueStop(m_audioOutput->queue, true);
        AudioQueueDispose(m_audioOutput->queue, true);
        m_audioOutput->queue = nullptr;
        m_audioOutput->running = false;
        for (unsigned i = 0; i < 3; ++i)
            m_audioOutput->buffers[i] = nullptr;
        m_audioOutput->state = nullptr;
    } else {
        if (m_audioOutput->running)
            AudioQueuePause(m_audioOutput->queue);
        m_audioOutput->running = false;
    }
}


namespace {

void nativeMovieExitCallback(void* context, double position, BOOL ended)
{
    auto* token = static_cast<NativeMovieToken*>(context);
    if (!token)
        return;
    if (token->engine)
        token->engine->nativeMovieDidExit(position, ended != NO);
}

} // namespace

FirstFrameJob::FirstFrameJob(MediaPlayerPrivateVLC& engine)
    : m_engine(&engine)
    , m_url(engine.m_url)
    , m_timeoutTimer([this] { finish("timeout"); })
    , m_stopTimer([this] { pollStopped(); })
{
}

FirstFrameJob::~FirstFrameJob()
{
    m_timeoutTimer.stop();
    m_stopTimer.stop();
    releasePipeline(false);
    Locker locker { m_frameLock };
    if (m_currentFrame) {
        fastFree(m_currentFrame);
        m_currentFrame = nullptr;
    }
    if (m_publishedFrame) {
        fastFree(m_publishedFrame);
        m_publishedFrame = nullptr;
    }
    for (void* frame : m_spareFrames)
        fastFree(frame);
    m_spareFrames.clear();
}

bool FirstFrameJob::start()
{
    if (!m_engine)
        return false;

    m_instance = createVLCInstance();
    if (!m_instance)
        return false;

    RefPtr<MediaPlayer> player = m_engine ? m_engine->lockPlayer() : nullptr;
    m_stream = VLCMediaStream::create(player.get(), m_url);
    m_stream->start();
    m_media = mediaForStream(m_instance, m_stream.get());
    if (!m_media) {
        releasePipeline(false);
        return false;
    }
    libvlc_media_add_option(m_media, ":no-audio");

    m_mp = libvlc_media_player_new_from_media(m_instance, m_media);
    if (!m_mp) {
        releasePipeline(false);
        return false;
    }

    libvlc_video_set_format_callbacks(m_mp, videoFormat, nullptr);
    libvlc_video_set_callbacks(m_mp, videoLock, videoUnlock, videoDisplay, this);
    libvlc_media_player_play(m_mp);
    m_timeoutTimer.startOneShot(Seconds(4));
    return true;
}

void FirstFrameJob::handleFrameFormat(char* chroma, unsigned& width, unsigned& height)
{
    chroma[0] = 'B';
    chroma[1] = 'G';
    chroma[2] = 'R';
    chroma[3] = 'X';

    Locker locker { m_frameLock };
    if (m_currentFrame) {
        fastFree(m_currentFrame);
        m_currentFrame = nullptr;
    }
    if (m_publishedFrame) {
        fastFree(m_publishedFrame);
        m_publishedFrame = nullptr;
    }
    for (void* frame : m_spareFrames)
        fastFree(frame);
    m_spareFrames.clear();
    m_frameWidth = width;
    m_frameHeight = height;
    m_frameStride = width * 4;
    m_frameSize = m_frameStride * height;
}

unsigned FirstFrameJob::videoFormat(void** opaque, char* chroma, unsigned* width, unsigned* height, unsigned* pitches, unsigned* lines)
{
    auto* job = static_cast<FirstFrameJob*>(*opaque);
    if (!job || !chroma || !width || !height)
        return 0;
    job->handleFrameFormat(chroma, *width, *height);
    if (pitches)
        pitches[0] = job->m_frameStride;
    if (lines)
        lines[0] = job->m_frameHeight;
    return 1;
}

void* FirstFrameJob::videoLock(void* opaque, void** planes)
{
    auto* job = static_cast<FirstFrameJob*>(opaque);
    if (!job || !planes)
        return nullptr;
    Locker locker { job->m_frameLock };
    if (!job->m_frameSize)
        return nullptr;
    if (!job->m_currentFrame) {
        if (!job->m_spareFrames.isEmpty()) {
            job->m_currentFrame = job->m_spareFrames.last();
            job->m_spareFrames.removeLast();
        } else {
            job->m_currentFrame = fastMalloc(job->m_frameSize);
            if (!job->m_currentFrame)
                return nullptr;
        }
    }
    planes[0] = job->m_currentFrame;
    return job->m_currentFrame;
}

void FirstFrameJob::videoUnlock(void*, void*, void**)
{
}

void FirstFrameJob::videoDisplay(void* opaque, void*)
{
    auto* job = static_cast<FirstFrameJob*>(opaque);
    if (!job)
        return;
    job->publishFrame();
}

void FirstFrameJob::publishFrame()
{
    bool published = false;
    {
        Locker locker { m_frameLock };
        if (m_currentFrame && m_frameSize) {
            if (m_publishedFrame) {
                if (m_spareFrames.size() < 6)
                    m_spareFrames.append(m_publishedFrame);
                else
                    fastFree(m_publishedFrame);
            }
            m_publishedFrame = m_currentFrame;
            m_currentFrame = nullptr;
            published = true;
        }
    }
    if (!published || m_finished)
        return;

    RefPtr<FirstFrameJob> protectedThis(this);
    WTF::callOnMainThread([protectedThis] {
        protectedThis->frameArrived();
    });
}

void FirstFrameJob::frameArrived()
{
    Ref<FirstFrameJob> protectedThis(*this);
    if (m_finished)
        return;

    void* source = nullptr;
    unsigned width = 0;
    unsigned height = 0;
    unsigned stride = 0;
    {
        Locker locker { m_frameLock };
        if (!m_publishedFrame)
            return;
        source = m_publishedFrame;
        m_publishedFrame = nullptr;
        width = m_frameWidth;
        height = m_frameHeight;
        stride = m_frameStride;
    }
    if (!source || !width || !height || !stride) {
        if (source)
            fastFree(source);
        return;
    }

    unsigned useWidth = width;
    unsigned useHeight = height;
    if (m_mp) {
        unsigned reportedWidth = 0;
        unsigned reportedHeight = 0;
        if (libvlc_video_get_size(m_mp, 0, &reportedWidth, &reportedHeight) == 0
            && reportedWidth && reportedHeight
            && reportedWidth <= width && reportedHeight <= height) {
            useWidth = reportedWidth;
            useHeight = reportedHeight;
        }
    }

    unsigned packedStride = useWidth * 4;
    void* packed = fastMalloc(static_cast<size_t>(packedStride) * useHeight);
    if (!packed) {
        Locker locker { m_frameLock };
        if (m_spareFrames.size() < 6)
            m_spareFrames.append(source);
        else
            fastFree(source);
        finish("out of memory");
        return;
    }
    for (unsigned row = 0; row < useHeight; ++row)
        memcpy(static_cast<char*>(packed) + row * packedStride, static_cast<char*>(source) + row * stride, packedStride);
    {
        Locker locker { m_frameLock };
        if (m_spareFrames.size() < 6)
            m_spareFrames.append(source);
        else
            fastFree(source);
    }

    RetainPtr<CGDataProviderRef> provider = adoptCF(CGDataProviderCreateWithData(nullptr, packed, static_cast<size_t>(packedStride) * useHeight, releaseFrameData));
    RetainPtr<CGColorSpaceRef> colorSpace = adoptCF(CGColorSpaceCreateDeviceRGB());
    RetainPtr<CGImageRef> image = adoptCF(CGImageCreate(useWidth, useHeight, 8, 32, packedStride, colorSpace.get(), 0x2006, provider.get(), nullptr, false, kCGRenderingIntentDefault));
    if (!image) {
        finish("frame decode failed");
        return;
    }

    m_image = NativeImage::createTransient(WTF::move(image));
    if (!m_image) {
        finish("native image failed");
        return;
    }
    m_imageWidth = useWidth;
    m_imageHeight = useHeight;
    finish("frame arrived");
}

bool FirstFrameJob::pollStopped()
{
    Ref<FirstFrameJob> protectedThis(*this);
    ++m_stopPollCount;
    if (!m_mp) {
        m_stopTimer.stop();
        releasePipeline(true);
        return true;
    }
    int state = libvlc_media_player_get_state(m_mp);
    if (isStoppedVLCState(state) || m_stopPollCount >= 60) {
        m_stopTimer.stop();
        releasePipeline(true);
        return true;
    }
    return false;
}

void FirstFrameJob::finish(const char*)
{
    Ref<FirstFrameJob> protectedThis(*this);
    bool expected = false;
    if (!m_finished.compare_exchange_strong(expected, true))
        return;

    m_timeoutTimer.stop();
    if (m_engine) {
        RefPtr<MediaPlayerPrivateVLC> engine = WTF::move(m_engine);
        engine->firstFrameCaptured(WTF::move(m_image), m_imageWidth, m_imageHeight);
    }
    m_image = nullptr;

    if (m_mp) {
        libvlc_media_player_stop_async(m_mp);
        m_stopPollCount = 0;
        m_stopTimer.startRepeating(Seconds(0.05));
    } else {
        releasePipeline(true);
    }
}

void FirstFrameJob::releasePipeline(bool notify)
{
    m_stopTimer.stop();
    m_timeoutTimer.stop();
    if (m_mp) {
        libvlc_media_player_release(m_mp);
        m_mp = nullptr;
    }
    if (m_media) {
        libvlc_media_release(m_media);
        m_media = nullptr;
    }
    if (m_stream) {
        m_stream->close();
        m_stream = nullptr;
    }
    if (m_instance) {
        libvlc_release(m_instance);
        m_instance = nullptr;
    }
    if (notify)
        FirstFrameCapture::singleton().jobFinished(*this);
}

void FirstFrameCapture::request(MediaPlayerPrivateVLC& engine)
{
    if (m_pending.size() > 5)
        return;

    engine.m_firstFrameState = 1;
    ++engine.m_firstFrameRequestCount;
    m_pending.append(&engine);
    startNext();
}

void FirstFrameCapture::startNext()
{
    while (!m_job && !m_pending.isEmpty()) {
        MediaPlayerPrivateVLC* engine = m_pending[0];
        m_pending.removeAt(0);
        if (!engine || engine->m_firstFrameState != 1)
            continue;

        engine->m_firstFrameState = 2;
        RefPtr<FirstFrameJob> job = adoptRef(new FirstFrameJob(*engine));
        if (!job->start()) {
            engine->m_firstFrameState = 4;
            continue;
        }
        if (!job->m_finished)
            m_job = WTF::move(job);
    }
}

void FirstFrameCapture::forget(MediaPlayerPrivateVLC& engine)
{
    for (size_t i = m_pending.size(); i > 0; --i) {
        if (m_pending[i - 1] == &engine)
            m_pending.removeAt(i - 1);
    }

    if (m_job && m_job->m_engine.get() == &engine) {
        m_job->m_engine = nullptr;
        if (!m_job->m_finished)
            m_job->finish(nullptr);
    }

    if (engine.m_firstFrameState == 1 || engine.m_firstFrameState == 2)
        engine.m_firstFrameState = 0;
}

void FirstFrameCapture::jobFinished(FirstFrameJob& job)
{
    if (m_job.get() != &job)
        return;
    m_job = nullptr;
    startNext();
}

void MediaPlayerPrivateVLC::registerMediaEngine(MediaEngineRegistrar registrar)
{
    if (!registrar)
        return;
    registrar(makeUnique<MediaPlayerFactoryVLC>());
}

} // namespace WebCore

extern "C" int WK26RegisterVLCMediaEngine()
{
    static bool registered = false;
    if (!registered) {
        registered = true;
        WebCore::MediaPlayerFactorySupport::callRegisterMediaEngine(WebCore::MediaPlayerPrivateVLC::registerMediaEngine);
    }
    return 0;
}

extern "C" void* wk26_vlc_ensure_loaded_from()
{
    if (!WebCore::s_vlcLoadAttempted) {
        WebCore::s_vlcLoadAttempted = true;
        WebCore::s_vlcHandle = dlopen("/usr/lib/libvlc.dylib", RTLD_LAZY | RTLD_GLOBAL);
        return WebCore::s_vlcHandle;
    }
    return reinterpret_cast<void*>(1);
}

[[maybe_unused]] static const WebCore::Headroom* volatile s_headroomNoneAddress = &WebCore::Headroom::None;
[[maybe_unused]] static const WebCore::Headroom* volatile s_headroomFromImageAddress = &WebCore::Headroom::FromImage;

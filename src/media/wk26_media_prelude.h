/*
 * force include for the media source. the ios 11.4 sdk is older than the
 * libdispatch and task token types the matching webkit headers name, and the
 * media player vtable of the reference build disables these features
 */

#pragma once

#define ENABLE_UNFAIR_LOCK 0
#define ENABLE_MEDIA_STREAM 0
#define ENABLE_VIDEO_PRESENTATION_MODE 0
#define ENABLE_WIRELESS_PLAYBACK_TARGET 0
#define ENABLE_LEGACY_ENCRYPTED_MEDIA 0
#define ENABLE_ENCRYPTED_MEDIA 0

#include <WebCore/config.h>
#include <stdint.h>
#include <CoreGraphics/CoreGraphics.h>
#include <Foundation/Foundation.h>
#include <dispatch/dispatch.h>

#ifndef task_id_token_t
typedef mach_port_t task_id_token_t;
#endif

/* ios 11.4 names the global queues dispatch_queue_t, webkit names a class for them */
typedef id dispatch_queue_global_t;

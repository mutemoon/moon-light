#pragma once
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct MoonHandle MoonHandle;
typedef void (*MoonTextInputFn)(void *ctx, bool active);
typedef size_t (*MoonClipboardGetFn)(void *ctx, char *buf, size_t cap);
typedef void (*MoonClipboardSetFn)(void *ctx, const char *utf8);

MoonHandle *moon_init(void *metal_layer, uint32_t fb_w, uint32_t fb_h, const char *bundle_path, const char *cache_path);
void moon_set_text_callback(MoonHandle *h, void *ctx, MoonTextInputFn cb);
void moon_set_clipboard_callbacks(MoonHandle *h, void *ctx, MoonClipboardGetFn get_fn, MoonClipboardSetFn set_fn);
void moon_frame(MoonHandle *h, float dt);
void moon_resize(MoonHandle *h, uint32_t fb_w, uint32_t fb_h, float top, float left, float bottom, float right);
void moon_touch(MoonHandle *h, uint64_t id, uint8_t phase, float px, float py);
void moon_text_char(MoonHandle *h, uint32_t codepoint);
void moon_text_backspace(MoonHandle *h);
void moon_set_lifecycle(MoonHandle *h, bool active);
void moon_set_thermal(MoonHandle *h, uint8_t level);
void moon_deinit(MoonHandle *h);

#ifdef __cplusplus
}
#endif

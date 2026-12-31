#ifndef HEME_MAC_H
#define HEME_MAC_H

#include <stddef.h>
#include <stdint.h>

typedef struct HemeBundleMeta {
    uint32_t name_off;
    uint32_t name_len;
    uint32_t bundle_id_off;
    uint32_t bundle_id_len;
    uint32_t resolved_off;
    uint32_t resolved_len;
    uint32_t flags; // bit 0: LSUIElement, bit 1: LSBackgroundOnly, bit 2: valid
    int64_t  mtime_ns;
} HemeBundleMeta;

// Login item status codes returned by heme_mac_login_item_status / heme_mac_set_login_item.
#define HEME_LOGIN_ERROR             (-1)
#define HEME_LOGIN_DISABLED            0
#define HEME_LOGIN_ENABLED             1
#define HEME_LOGIN_REQUIRES_APPROVAL   2
#define HEME_LOGIN_REQUIRES_APP_BUNDLE 3

// Menu bar status item action codes returned by heme_mac_menubar_poll_action.
#define HEME_MENU_ACT_NONE          0
#define HEME_MENU_ACT_OPEN          1
#define HEME_MENU_ACT_SETTINGS      2
#define HEME_MENU_ACT_QUIT          3
#define HEME_MENU_ACT_CHECK_UPDATES 4

#define HEME_ICON_PX 64u
#define HEME_ICON_MAX_FILE_BYTES (4u * 1024u * 1024u)
#define HEME_ICON_MAX_SOURCE_PX 4096u

int32_t  heme_mac_ping(void);
int32_t  heme_mac_frontmost_pid(void);
int32_t  heme_mac_system_is_dark(void);
uint32_t heme_mac_bundle_meta(const uint8_t *path, size_t path_len,
                              uint8_t *out_buf, size_t out_cap,
                              HemeBundleMeta *meta);
int32_t  heme_mac_launch_or_focus(const uint8_t *path, size_t path_len,
                                  const uint8_t *bundle_id, size_t bundle_id_len);
int32_t  heme_mac_reveal_in_finder(const uint8_t *path, size_t path_len);
int32_t  heme_mac_open_target(const uint8_t *target, size_t target_len);
int32_t  heme_mac_open_with(const uint8_t *app_path, size_t app_path_len, const uint8_t *file, size_t file_len, int32_t as_document);
int32_t  heme_mac_is_running(const uint8_t *bundle_id, size_t bundle_id_len);
size_t   heme_mac_running_bundle_ids(uint8_t *out_buf, size_t out_cap);
int32_t  heme_mac_login_item_status(void);
int32_t  heme_mac_set_login_item(int32_t enabled);
uint64_t heme_mac_watch_start(const uint8_t *paths_nul, size_t len, int32_t *out_pipe_fd);
void     heme_mac_watch_drain(int32_t pipe_fd);
void     heme_mac_watch_stop(uint64_t handle);
uint64_t heme_mac_menubar_create(int32_t visible, int32_t *out_pipe_fd);
void     heme_mac_menubar_set_visible(uint64_t handle, int32_t visible);
int32_t  heme_mac_menubar_poll_action(int32_t pipe_fd);
void     heme_mac_menubar_destroy(uint64_t handle);
size_t   heme_mac_app_version(uint8_t *out_buf, size_t out_cap);
size_t   heme_mac_info_string(const uint8_t *key, size_t key_len,
                              uint8_t *out_buf, size_t out_cap);
// Decodes an image file into a 64x64 straight RGBA icon (aspect fit, transparent background).
// Returns (width << 32) | height on success, 0 on failure, missing file, or files above 4 MiB.
uint64_t heme_mac_decode_icon(const uint8_t *path, size_t path_len,
                              uint8_t *out_rgba, size_t out_cap);
void     heme_mac_secure_input(int32_t on);

// Self-pipe wakeup helpers: both ends are non-blocking and close-on-exec.
int32_t  heme_mac_pipe_create(int32_t *out_rd, int32_t *out_wr);
void     heme_mac_pipe_notify(int32_t wr_fd);
void     heme_mac_pipe_drain(int32_t rd_fd);
void     heme_mac_pipe_close(int32_t fd);

size_t   heme_mac_decode_image(const uint8_t *path, size_t path_len,
                               uint8_t *out_buf, size_t out_cap,
                               int32_t *out_dims);
size_t   heme_mac_resource_dir(uint8_t *out_buf, size_t out_cap);

// Clipboard history capture/read codes.
#define HEME_CLIP_KIND_NONE   0
#define HEME_CLIP_KIND_TEXT   1
#define HEME_CLIP_KIND_IMAGE  2
#define HEME_CLIP_KIND_FILES  3

#define HEME_CLIP_SKIP_NONE       0
#define HEME_CLIP_SKIP_PRIVATE    1
#define HEME_CLIP_SKIP_SECURE     2
#define HEME_CLIP_SKIP_DENIED     3
#define HEME_CLIP_SKIP_TOO_LARGE  4
#define HEME_CLIP_SKIP_EMPTY      5
#define HEME_CLIP_SKIP_ERROR      6

// All pasteboard functions accept a pasteboard name; empty/NULL means NSPasteboard.generalPasteboard.
// Probe never reads item data (only accessBehavior, types and changeCount-safe queries).
uint64_t heme_mac_clipboard_probe(const uint8_t *name, size_t name_len);
uint32_t heme_mac_clipboard_behavior(const uint8_t *name, size_t name_len);
// Capture functions return (HEME_CLIP_SKIP_* << 32) | byte_count.
uint64_t heme_mac_clipboard_capture_text(const uint8_t *name, size_t name_len,
                                         uint8_t *out_buf, size_t out_cap);
uint64_t heme_mac_clipboard_capture_image(const uint8_t *name, size_t name_len,
                                          uint8_t *out_buf, size_t out_cap,
                                          uint32_t *out_w, uint32_t *out_h);
uint64_t heme_mac_clipboard_capture_files(const uint8_t *name, size_t name_len,
                                          uint8_t *out_buf, size_t out_cap);
int32_t  heme_mac_clipboard_write_text(const uint8_t *name, size_t name_len,
                                       const uint8_t *text, size_t len);
int32_t  heme_mac_clipboard_write_image(const uint8_t *name, size_t name_len,
                                        const uint8_t *png, size_t len);
int32_t  heme_mac_clipboard_write_files(const uint8_t *name, size_t name_len,
                                        const uint8_t *paths_nul, size_t len);
uint64_t heme_mac_clipboard_watch_start(const uint8_t *name, size_t name_len,
                                        uint32_t interval_ms, uint32_t leeway_ms,
                                        int32_t wr_fd);
void     heme_mac_clipboard_watch_stop(uint64_t handle);
// The app the watcher's last reported copy came from.
int32_t  heme_mac_clipboard_source_id(uint8_t *out_buf, size_t out_cap);
int32_t  heme_mac_clipboard_source_name(uint8_t *out_buf, size_t out_cap);
int32_t  heme_mac_accessibility_trusted(void);
// Returns 1 once scheduled. Command-V is posted later, and only if the target app is in front by then.
int32_t  heme_mac_paste_if_frontmost(int32_t target_pid, uint32_t timeout_ms);
void     heme_mac_paste_cancel(void);
int32_t  heme_mac_exclude_from_backup(const uint8_t *path, size_t path_len);
#define HEME_CALENDAR_WAITING   (-1)
#define HEME_CALENDAR_DENIED    (-2)
#define HEME_CALENDAR_TOO_LARGE (-3)
#define HEME_CALENDAR_FAILED    (-4)
// Writes the events from today through `days` days as a JSON array and returns its length, or a code above.
// The first call makes macOS ask the person, and waits up to wait_ms for the answer.
int64_t  heme_mac_calendar_events(uint32_t days, uint32_t wait_ms, uint8_t *out_buf, size_t out_cap);
#ifdef HEME_CLIPBOARD_TESTS
void     heme_mac_clipboard_test_override_secure(int32_t value);
#endif

#endif

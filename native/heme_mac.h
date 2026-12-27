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

// Auto-updater status codes returned by heme_mac_updater_init / heme_mac_updater_status.
#define HEME_UPDATE_ERROR               (-1)
#define HEME_UPDATE_READY                 0
#define HEME_UPDATE_REQUIRES_APP_BUNDLE   1
#define HEME_UPDATE_FRAMEWORK_MISSING     2
#define HEME_UPDATE_NOT_CONFIGURED        3

int32_t  heme_mac_ping(void);
int32_t  heme_mac_frontmost_pid(void);
int32_t  heme_mac_system_is_dark(void);
uint32_t heme_mac_bundle_meta(const uint8_t *path, size_t path_len,
                              uint8_t *out_buf, size_t out_cap,
                              HemeBundleMeta *meta);
int32_t  heme_mac_launch_or_focus(const uint8_t *path, size_t path_len,
                                  const uint8_t *bundle_id, size_t bundle_id_len);
int32_t  heme_mac_reveal_in_finder(const uint8_t *path, size_t path_len);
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
int32_t  heme_mac_updater_init(int32_t auto_check);
int32_t  heme_mac_updater_status(void);
int32_t  heme_mac_updater_check(void);
int32_t  heme_mac_updater_set_auto_check(int32_t enabled);
int32_t  heme_mac_updater_get_auto_check(void);
size_t   heme_mac_app_version(uint8_t *out_buf, size_t out_cap);

#endif

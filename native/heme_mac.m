#include "heme_mac.h"

#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <Carbon/Carbon.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreServices/CoreServices.h>
#import <EventKit/EventKit.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <ServiceManagement/ServiceManagement.h>

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define HEME_META_FLAG_UI_ELEMENT      (1u << 0)
#define HEME_META_FLAG_BACKGROUND_ONLY (1u << 1)
#define HEME_META_FLAG_VALID           (1u << 2)

static NSString *ns_string_from_bytes(const uint8_t *bytes, size_t len) {
    if (!bytes || len == 0) {
        return nil;
    }
    return [[NSString alloc] initWithBytes:bytes length:len encoding:NSUTF8StringEncoding];
}

static bool plist_bool_value(id obj) {
    if ([obj isKindOfClass:[NSNumber class]]) {
        return [(NSNumber *)obj boolValue];
    }
    if ([obj isKindOfClass:[NSString class]]) {
        NSString *s = [(NSString *)obj lowercaseString];
        return [s isEqualToString:@"1"] || [s isEqualToString:@"true"] || [s isEqualToString:@"yes"];
    }
    return false;
}

static bool append_utf8(NSString *str, uint8_t *out_buf, size_t out_cap,
                        size_t *cursor, uint32_t *out_off, uint32_t *out_len) {
    *out_off = (uint32_t)*cursor;
    *out_len = 0u;
    if (!str || str.length == 0) {
        return true;
    }
    const char *utf8 = [str UTF8String];
    if (!utf8) {
        return true;
    }
    size_t len = strlen(utf8);
    if (*cursor > out_cap || len > out_cap - *cursor) {
        return false;
    }
    memcpy(out_buf + *cursor, utf8, len);
    *out_off = (uint32_t)*cursor;
    *out_len = (uint32_t)len;
    *cursor += len;
    return true;
}

int32_t heme_mac_ping(void) {
    return 1;
}

int32_t heme_mac_frontmost_pid(void) {
    @autoreleasepool {
        NSRunningApplication *front = [[NSWorkspace sharedWorkspace] frontmostApplication];
        if (!front) {
            return 0;
        }
        pid_t pid = front.processIdentifier;
        if (pid <= 0 || pid == getpid()) {
            return 0;
        }
        return (int32_t)pid;
    }
}

int32_t heme_mac_system_is_dark(void) {
    @autoreleasepool {
        if (NSApp != nil) {
            NSAppearance *eff = [NSApp effectiveAppearance];
            if (eff != nil) {
                NSAppearanceName best = [eff bestMatchFromAppearancesWithNames:@[
                    NSAppearanceNameAqua,
                    NSAppearanceNameDarkAqua,
                ]];
                if (best != nil) {
                    return [best isEqualToString:NSAppearanceNameDarkAqua] ? 1 : 0;
                }
            }
        }
        NSString *style = [[NSUserDefaults standardUserDefaults] stringForKey:@"AppleInterfaceStyle"];
        return [style isEqualToString:@"Dark"] ? 1 : 0;
    }
}

uint32_t heme_mac_bundle_meta(const uint8_t *path, size_t path_len,
                              uint8_t *out_buf, size_t out_cap,
                              HemeBundleMeta *meta) {
    if (!path || path_len == 0 || !out_buf || !meta) {
        return 0u;
    }
    memset(meta, 0, sizeof(*meta));

    @autoreleasepool {
        NSString *nsPath = ns_string_from_bytes(path, path_len);
        if (!nsPath) {
            return 0u;
        }

        NSString *resolved = [[NSURL fileURLWithPath:nsPath] URLByResolvingSymlinksInPath].path;
        if (!resolved || resolved.length == 0) {
            resolved = nsPath;
        }

        NSFileManager *fm = [NSFileManager defaultManager];
        BOOL isDir = NO;
        if (![fm fileExistsAtPath:resolved isDirectory:&isDir] || !isDir) {
            return 0u;
        }

        NSString *plistPath = [resolved stringByAppendingPathComponent:@"Contents/Info.plist"];
        NSDictionary *plist = [NSDictionary dictionaryWithContentsOfFile:plistPath];

        NSString *displayName = nil;
        NSString *bundleId = nil;
        uint32_t flags = HEME_META_FLAG_VALID;

        if (plist) {
            id rawDisplay = plist[@"CFBundleDisplayName"];
            if ([rawDisplay isKindOfClass:[NSString class]] && [(NSString *)rawDisplay length] > 0) {
                displayName = (NSString *)rawDisplay;
            } else {
                id rawName = plist[@"CFBundleName"];
                if ([rawName isKindOfClass:[NSString class]] && [(NSString *)rawName length] > 0) {
                    displayName = (NSString *)rawName;
                }
            }
            id rawBid = plist[@"CFBundleIdentifier"];
            if ([rawBid isKindOfClass:[NSString class]]) {
                bundleId = (NSString *)rawBid;
            }
            if (plist_bool_value(plist[@"LSUIElement"])) {
                flags |= HEME_META_FLAG_UI_ELEMENT;
            }
            if (plist_bool_value(plist[@"LSBackgroundOnly"])) {
                flags |= HEME_META_FLAG_BACKGROUND_ONLY;
            }
        }

        if (!displayName || displayName.length == 0) {
            NSString *fmName = [fm displayNameAtPath:nsPath];
            if (fmName && fmName.length > 0) {
                if ([[fmName lowercaseString] hasSuffix:@".app"] && fmName.length > 4) {
                    displayName = [fmName substringToIndex:fmName.length - 4];
                } else {
                    displayName = fmName;
                }
            } else {
                displayName = [[nsPath lastPathComponent] stringByDeletingPathExtension];
            }
        }

        int64_t mtime_ns = 0;
        const char *resolvedC = [resolved fileSystemRepresentation];
        struct stat st;
        if (resolvedC && stat(resolvedC, &st) == 0) {
            mtime_ns = (int64_t)st.st_mtimespec.tv_sec * 1000000000LL + (int64_t)st.st_mtimespec.tv_nsec;
        }

        size_t cursor = 0;
        if (!append_utf8(displayName, out_buf, out_cap, &cursor, &meta->name_off, &meta->name_len)) {
            return 0u;
        }
        if (!append_utf8(bundleId, out_buf, out_cap, &cursor, &meta->bundle_id_off, &meta->bundle_id_len)) {
            return 0u;
        }
        if (!append_utf8(resolved, out_buf, out_cap, &cursor, &meta->resolved_off, &meta->resolved_len)) {
            return 0u;
        }

        meta->flags = flags;
        meta->mtime_ns = mtime_ns;
        return 1u;
    }
}

int32_t heme_mac_launch_or_focus(const uint8_t *path, size_t path_len,
                                 const uint8_t *bundle_id, size_t bundle_id_len) {
    @autoreleasepool {
        NSString *nsPath = ns_string_from_bytes(path, path_len);
        if (!nsPath) {
            return -1;
        }
        NSURL *url = [NSURL fileURLWithPath:nsPath];
        if (!url) {
            return -1;
        }

        NSWorkspace *ws = [NSWorkspace sharedWorkspace];
        NSWorkspaceOpenConfiguration *cfg = [NSWorkspaceOpenConfiguration configuration];
        cfg.activates = YES;
        cfg.createsNewApplicationInstance = NO;

        NSString *nsBid = ns_string_from_bytes(bundle_id, bundle_id_len);
        if (nsBid && nsBid.length > 0) {
            NSArray<NSRunningApplication *> *apps =
                [NSRunningApplication runningApplicationsWithBundleIdentifier:nsBid];
            for (NSRunningApplication *app in apps) {
                if (!app.terminated && app.activationPolicy == NSApplicationActivationPolicyRegular) {
                    [app unhide];
                    if (@available(macOS 14.0, *)) {
                        (void)[app activateWithOptions:0];
                    } else {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
                        (void)[app activateWithOptions:NSApplicationActivateIgnoringOtherApps];
#pragma clang diagnostic pop
                    }
                    // Also trigger openApplicationAtURL so apps with zero open windows (e.g. Finder/Safari) reopen one.
                    [ws openApplicationAtURL:url
                               configuration:cfg
                           completionHandler:^(NSRunningApplication *opened, NSError *err) {
                        (void)opened;
                        (void)err;
                    }];
                    return (int32_t)app.processIdentifier;
                }
            }
        }

        [ws openApplicationAtURL:url
                   configuration:cfg
               completionHandler:^(NSRunningApplication *opened, NSError *err) {
            (void)opened;
            (void)err;
        }];
        return 0;
    }
}

int32_t heme_mac_reveal_in_finder(const uint8_t *path, size_t path_len) {
    @autoreleasepool {
        NSString *nsPath = ns_string_from_bytes(path, path_len);
        if (!nsPath) {
            return 0;
        }
        NSURL *url = [NSURL fileURLWithPath:nsPath];
        if (!url) {
            return 0;
        }
        [[NSWorkspace sharedWorkspace] activateFileViewerSelectingURLs:@[url]];
        return 1;
    }
}

int32_t heme_mac_open_target(const uint8_t *target, size_t target_len) {
    @autoreleasepool {
        NSString *nsTarget = ns_string_from_bytes(target, target_len);
        if (!nsTarget || nsTarget.length == 0) {
            return 0;
        }
        NSURL *url = nil;
        if ([nsTarget hasPrefix:@"/"] || [nsTarget isEqualToString:@"~"] || [nsTarget hasPrefix:@"~/"]) {
            url = [NSURL fileURLWithPath:[nsTarget stringByExpandingTildeInPath]];
        } else {
            url = [NSURL URLWithString:nsTarget];
            if (url.scheme.length == 0) {
                return 0;
            }
        }
        if (!url) {
            return 0;
        }
        NSWorkspace *ws = [NSWorkspace sharedWorkspace];
        NSWorkspaceOpenConfiguration *cfg = [NSWorkspaceOpenConfiguration configuration];
        cfg.activates = YES;
        [ws openURL:url
            configuration:cfg
        completionHandler:^(NSRunningApplication *opened, NSError *err) {
            (void)opened;
            (void)err;
        }];
        return 1;
    }
}

int32_t heme_mac_open_with(const uint8_t *app_path, size_t app_path_len, const uint8_t *file, size_t file_len, int32_t as_document) {
    @autoreleasepool {
        NSString *nsApp = ns_string_from_bytes(app_path, app_path_len);
        NSString *nsFile = ns_string_from_bytes(file, file_len);
        if (nsApp.length == 0 || nsFile.length == 0) {
            return 0;
        }
        NSURL *appURL = [NSURL fileURLWithPath:nsApp];
        NSWorkspace *ws = [NSWorkspace sharedWorkspace];
        NSWorkspaceOpenConfiguration *cfg = [NSWorkspaceOpenConfiguration configuration];
        cfg.activates = YES;
        void (^ignore)(NSRunningApplication *, NSError *) = ^(NSRunningApplication *opened, NSError *err) {
            (void)opened;
            (void)err;
        };
        if (as_document) {
            [ws openURLs:@[[NSURL fileURLWithPath:nsFile]] withApplicationAtURL:appURL configuration:cfg completionHandler:ignore];
        } else {
            // A running app never sees new arguments, so this needs its own instance.
            cfg.createsNewApplicationInstance = YES;
            cfg.arguments = @[@"-e", nsFile];
            [ws openApplicationAtURL:appURL configuration:cfg completionHandler:ignore];
        }
        return 1;
    }
}

int32_t heme_mac_is_running(const uint8_t *bundle_id, size_t bundle_id_len) {
    @autoreleasepool {
        NSString *nsBid = ns_string_from_bytes(bundle_id, bundle_id_len);
        if (!nsBid || nsBid.length == 0) {
            return 0;
        }
        NSArray<NSRunningApplication *> *apps =
            [NSRunningApplication runningApplicationsWithBundleIdentifier:nsBid];
        for (NSRunningApplication *app in apps) {
            if (!app.terminated && app.activationPolicy == NSApplicationActivationPolicyRegular) {
                return 1;
            }
        }
        return 0;
    }
}

size_t heme_mac_running_bundle_ids(uint8_t *out_buf, size_t out_cap) {
    if (!out_buf || out_cap == 0) {
        return 0;
    }
    @autoreleasepool {
        size_t cursor = 0;
        NSArray<NSRunningApplication *> *apps = [[NSWorkspace sharedWorkspace] runningApplications];
        for (NSRunningApplication *app in apps) {
            if (app.terminated || app.activationPolicy != NSApplicationActivationPolicyRegular) {
                continue;
            }
            NSString *bid = app.bundleIdentifier;
            if (!bid || bid.length == 0) {
                continue;
            }
            const char *utf8 = [bid UTF8String];
            if (!utf8) {
                continue;
            }
            size_t len = strlen(utf8);
            if (cursor > out_cap || len + 1 > out_cap - cursor) {
                break;
            }
            memcpy(out_buf + cursor, utf8, len);
            out_buf[cursor + len] = 0;
            cursor += len + 1;
        }
        return cursor;
    }
}

static bool running_in_app_bundle(void) {
    NSString *bp = [[NSBundle mainBundle] bundlePath];
    return bp != nil && [bp hasSuffix:@".app"];
}

static int32_t map_sm_status(SMAppServiceStatus st) {
    switch (st) {
        case SMAppServiceStatusNotRegistered:    return HEME_LOGIN_DISABLED;
        case SMAppServiceStatusEnabled:          return HEME_LOGIN_ENABLED;
        case SMAppServiceStatusRequiresApproval: return HEME_LOGIN_REQUIRES_APPROVAL;
        case SMAppServiceStatusNotFound:         return HEME_LOGIN_DISABLED;
        default:                                 return HEME_LOGIN_ERROR;
    }
}

int32_t heme_mac_login_item_status(void) {
    @autoreleasepool {
        if (!running_in_app_bundle()) {
            return HEME_LOGIN_REQUIRES_APP_BUNDLE;
        }
        return map_sm_status([SMAppService mainAppService].status);
    }
}

int32_t heme_mac_set_login_item(int32_t enabled) {
    @autoreleasepool {
        if (!running_in_app_bundle()) {
            return HEME_LOGIN_REQUIRES_APP_BUNDLE;
        }
        SMAppService *svc = [SMAppService mainAppService];
        NSError *err = nil;
        BOOL ok = enabled ? [svc registerAndReturnError:&err]
                          : [svc unregisterAndReturnError:&err];
        if (!ok) {
            SMAppServiceStatus st = svc.status;
            if (st == SMAppServiceStatusRequiresApproval) {
                return HEME_LOGIN_REQUIRES_APPROVAL;
            }
            return HEME_LOGIN_ERROR;
        }
        return map_sm_status(svc.status);
    }
}

typedef struct HemeWatchCtx {
    FSEventStreamRef stream;
    dispatch_queue_t queue;
    int              pipe_rd;
    int              pipe_wr;
} HemeWatchCtx;

static void heme_watch_cb(ConstFSEventStreamRef streamRef,
                          void *clientCallBackInfo,
                          size_t numEvents,
                          void *eventPaths,
                          const FSEventStreamEventFlags eventFlags[],
                          const FSEventStreamEventId eventIds[]) {
    (void)streamRef;
    (void)eventPaths;
    (void)eventFlags;
    (void)eventIds;
    if (numEvents == 0 || !clientCallBackInfo) {
        return;
    }
    HemeWatchCtx *ctx = (HemeWatchCtx *)clientCallBackInfo;
    uint8_t byte = 1u;
    ssize_t rc = write(ctx->pipe_wr, &byte, 1u);
    (void)rc;
}

static bool set_nonblock_cloexec(int fd) {
    int fl = fcntl(fd, F_GETFL, 0);
    if (fl < 0 || fcntl(fd, F_SETFL, fl | O_NONBLOCK) < 0) {
        return false;
    }
    int fdfl = fcntl(fd, F_GETFD, 0);
    if (fdfl < 0 || fcntl(fd, F_SETFD, fdfl | FD_CLOEXEC) < 0) {
        return false;
    }
    return true;
}

int32_t heme_mac_pipe_create(int32_t *out_rd, int32_t *out_wr) {
    if (out_rd) {
        *out_rd = -1;
    }
    if (out_wr) {
        *out_wr = -1;
    }
    if (!out_rd || !out_wr) {
        return -1;
    }
    int fds[2] = { -1, -1 };
    if (pipe(fds) != 0) {
        return -1;
    }
    if (!set_nonblock_cloexec(fds[0]) || !set_nonblock_cloexec(fds[1])) {
        close(fds[0]);
        close(fds[1]);
        return -1;
    }
    *out_rd = fds[0];
    *out_wr = fds[1];
    return 0;
}

void heme_mac_pipe_notify(int32_t wr_fd) {
    if (wr_fd < 0) {
        return;
    }
    uint8_t byte = 1u;
    for (;;) {
        ssize_t rc = write(wr_fd, &byte, 1u);
        if (rc >= 0) {
            return;
        }
        if (errno == EINTR) {
            continue;
        }
        // EAGAIN means the pipe is already readable; one pending wake is enough.
        return;
    }
}

void heme_mac_pipe_drain(int32_t rd_fd) {
    if (rd_fd < 0) {
        return;
    }
    uint8_t buf[256];
    for (;;) {
        ssize_t n = read(rd_fd, buf, sizeof(buf));
        if (n <= 0) {
            if (n < 0 && errno == EINTR) {
                continue;
            }
            break;
        }
    }
}

void heme_mac_pipe_close(int32_t fd) {
    if (fd >= 0) {
        close(fd);
    }
}

uint64_t heme_mac_watch_start(const uint8_t *paths_nul, size_t len, int32_t *out_pipe_fd) {
    if (out_pipe_fd) {
        *out_pipe_fd = -1;
    }
    if (!paths_nul || len == 0 || !out_pipe_fd) {
        return 0u;
    }

    @autoreleasepool {
        NSMutableArray<NSString *> *dirs = [NSMutableArray array];
        NSFileManager *fm = [NSFileManager defaultManager];
        size_t i = 0;
        while (i < len) {
            size_t start = i;
            while (i < len && paths_nul[i] != 0) {
                i++;
            }
            if (i > start) {
                NSString *p = ns_string_from_bytes(paths_nul + start, i - start);
                BOOL isDir = NO;
                if (p && [fm fileExistsAtPath:p isDirectory:&isDir] && isDir) {
                    [dirs addObject:p];
                }
            }
            if (i < len && paths_nul[i] == 0) {
                i++;
            }
        }
        if (dirs.count == 0) {
            return 0u;
        }

        int fds[2] = { -1, -1 };
        if (pipe(fds) != 0) {
            return 0u;
        }
        if (!set_nonblock_cloexec(fds[0]) || !set_nonblock_cloexec(fds[1])) {
            close(fds[0]);
            close(fds[1]);
            return 0u;
        }

        HemeWatchCtx *ctx = (HemeWatchCtx *)calloc(1u, sizeof(HemeWatchCtx));
        if (!ctx) {
            close(fds[0]);
            close(fds[1]);
            return 0u;
        }
        ctx->pipe_rd = fds[0];
        ctx->pipe_wr = fds[1];

        dispatch_queue_attr_t attr = dispatch_queue_attr_make_with_qos_class(
            DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0
        );
        ctx->queue = dispatch_queue_create("com.xchrisbailey.heme.fsevents", attr);

        FSEventStreamContext sctx = {
            .version = 0,
            .info = ctx,
            .retain = NULL,
            .release = NULL,
            .copyDescription = NULL,
        };
        FSEventStreamCreateFlags flags =
            kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer;
        ctx->stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            heme_watch_cb,
            &sctx,
            (__bridge CFArrayRef)dirs,
            kFSEventStreamEventIdSinceNow,
            0.25,
            flags
        );
        if (!ctx->stream) {
            ctx->queue = nil;
            close(ctx->pipe_rd);
            close(ctx->pipe_wr);
            free(ctx);
            return 0u;
        }

        FSEventStreamSetDispatchQueue(ctx->stream, ctx->queue);
        if (!FSEventStreamStart(ctx->stream)) {
            FSEventStreamInvalidate(ctx->stream);
            FSEventStreamRelease(ctx->stream);
            ctx->stream = NULL;
            ctx->queue = nil;
            close(ctx->pipe_rd);
            close(ctx->pipe_wr);
            free(ctx);
            return 0u;
        }

        *out_pipe_fd = ctx->pipe_rd;
        return (uint64_t)(uintptr_t)ctx;
    }
}

void heme_mac_watch_drain(int32_t pipe_fd) {
    if (pipe_fd < 0) {
        return;
    }
    uint8_t buf[256];
    for (;;) {
        ssize_t n = read(pipe_fd, buf, sizeof(buf));
        if (n <= 0) {
            if (n < 0 && errno == EINTR) {
                continue;
            }
            break;
        }
    }
}

void heme_mac_watch_stop(uint64_t handle) {
    if (handle == 0u) {
        return;
    }
    HemeWatchCtx *ctx = (HemeWatchCtx *)(uintptr_t)handle;
    if (ctx->stream) {
        FSEventStreamStop(ctx->stream);
        FSEventStreamInvalidate(ctx->stream);
        FSEventStreamRelease(ctx->stream);
        ctx->stream = NULL;
    }
    if (ctx->queue) {
        dispatch_sync(ctx->queue, ^{});
        ctx->queue = nil;
    }
    if (ctx->pipe_rd >= 0) {
        close(ctx->pipe_rd);
        ctx->pipe_rd = -1;
    }
    if (ctx->pipe_wr >= 0) {
        close(ctx->pipe_wr);
        ctx->pipe_wr = -1;
    }
    free(ctx);
}

@interface HemeMenuBarController : NSObject
@property (nonatomic, strong) NSStatusItem *statusItem;
@property (nonatomic, assign) int pipeRd;
@property (nonatomic, assign) int pipeWr;
- (void)emitAction:(uint8_t)code;
- (void)onOpen:(id)sender;
- (void)onSettings:(id)sender;
- (void)onCheckUpdates:(id)sender;
- (void)onQuit:(id)sender;
@end

@implementation HemeMenuBarController
- (void)emitAction:(uint8_t)code {
    if (self.pipeWr < 0) {
        return;
    }
    ssize_t rc = write(self.pipeWr, &code, 1u);
    (void)rc;
}

- (void)onOpen:(id)sender {
    (void)sender;
    [self emitAction:(uint8_t)HEME_MENU_ACT_OPEN];
}

- (void)onSettings:(id)sender {
    (void)sender;
    [self emitAction:(uint8_t)HEME_MENU_ACT_SETTINGS];
}

- (void)onCheckUpdates:(id)sender {
    (void)sender;
    [self emitAction:(uint8_t)HEME_MENU_ACT_CHECK_UPDATES];
}

- (void)onQuit:(id)sender {
    (void)sender;
    [self emitAction:(uint8_t)HEME_MENU_ACT_QUIT];
}
@end

uint64_t heme_mac_menubar_create(int32_t visible, int32_t *out_pipe_fd) {
    if (out_pipe_fd) {
        *out_pipe_fd = -1;
    }
    if (!out_pipe_fd || NSApp == nil) {
        return 0u;
    }

    int fds[2] = { -1, -1 };
    if (pipe(fds) != 0) {
        return 0u;
    }
    if (!set_nonblock_cloexec(fds[0]) || !set_nonblock_cloexec(fds[1])) {
        close(fds[0]);
        close(fds[1]);
        return 0u;
    }

    @autoreleasepool {
        HemeMenuBarController *ctrl = [[HemeMenuBarController alloc] init];
        if (!ctrl) {
            close(fds[0]);
            close(fds[1]);
            return 0u;
        }
        ctrl.pipeRd = fds[0];
        ctrl.pipeWr = fds[1];

        NSStatusItem *item = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
        if (!item) {
            close(fds[0]);
            close(fds[1]);
            return 0u;
        }

        NSStatusBarButton *btn = item.button;
        if (btn) {
            NSImage *img = [[NSBundle mainBundle] imageForResource:@"MenuBarIconTemplate"];
            if (img) {
                [img setSize:NSMakeSize(18.0, 18.0)];
                [img setTemplate:YES];
                btn.image = img;
                btn.imagePosition = NSImageOnly;
            } else {
                img = [NSImage imageWithSystemSymbolName:@"bolt.fill"
                                accessibilityDescription:@"Heme"];
                if (img) {
                    NSImageSymbolConfiguration *symCfg =
                        [NSImageSymbolConfiguration configurationWithPointSize:14.0
                                                                      weight:NSFontWeightMedium];
                    NSImage *configured = [img imageWithSymbolConfiguration:symCfg];
                    if (configured) {
                        img = configured;
                    }
                    [img setTemplate:YES];
                    btn.image = img;
                    btn.imagePosition = NSImageOnly;
                } else {
                    btn.title = @"H";
                }
            }
            btn.toolTip = @"Heme";
        }

        NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Heme"];
        NSMenuItem *openItem = [[NSMenuItem alloc] initWithTitle:@"Open Heme"
                                                          action:@selector(onOpen:)
                                                   keyEquivalent:@""];
        openItem.target = ctrl;
        [menu addItem:openItem];

        NSMenuItem *settingsItem = [[NSMenuItem alloc] initWithTitle:@"Settings…"
                                                              action:@selector(onSettings:)
                                                       keyEquivalent:@""];
        settingsItem.target = ctrl;
        [menu addItem:settingsItem];

        NSMenuItem *updatesItem = [[NSMenuItem alloc] initWithTitle:@"Check for Updates…"
                                                             action:@selector(onCheckUpdates:)
                                                      keyEquivalent:@""];
        updatesItem.target = ctrl;
        [menu addItem:updatesItem];

        [menu addItem:[NSMenuItem separatorItem]];

        NSMenuItem *quitItem = [[NSMenuItem alloc] initWithTitle:@"Quit Heme"
                                                          action:@selector(onQuit:)
                                                   keyEquivalent:@""];
        quitItem.target = ctrl;
        [menu addItem:quitItem];

        item.menu = menu;
        item.visible = (visible != 0);
        ctrl.statusItem = item;
        *out_pipe_fd = ctrl.pipeRd;
        return (uint64_t)(uintptr_t)(__bridge_retained void *)ctrl;
    }
}

void heme_mac_menubar_set_visible(uint64_t handle, int32_t visible) {
    if (handle == 0u) {
        return;
    }
    @autoreleasepool {
        HemeMenuBarController *ctrl = (__bridge HemeMenuBarController *)(void *)(uintptr_t)handle;
        if (ctrl && ctrl.statusItem) {
            ctrl.statusItem.visible = (visible != 0);
        }
    }
}

int32_t heme_mac_menubar_poll_action(int32_t pipe_fd) {
    if (pipe_fd < 0) {
        return HEME_MENU_ACT_NONE;
    }
    uint8_t byte = 0u;
    for (;;) {
        ssize_t n = read(pipe_fd, &byte, 1u);
        if (n == 1) {
            return (int32_t)byte;
        }
        if (n < 0 && errno == EINTR) {
            continue;
        }
        return HEME_MENU_ACT_NONE;
    }
}

void heme_mac_menubar_destroy(uint64_t handle) {
    if (handle == 0u) {
        return;
    }
    @autoreleasepool {
        HemeMenuBarController *ctrl =
            (__bridge_transfer HemeMenuBarController *)(void *)(uintptr_t)handle;
        if (ctrl.statusItem) {
            [[NSStatusBar systemStatusBar] removeStatusItem:ctrl.statusItem];
            ctrl.statusItem = nil;
        }
        if (ctrl.pipeRd >= 0) {
            close(ctrl.pipeRd);
            ctrl.pipeRd = -1;
        }
        if (ctrl.pipeWr >= 0) {
            close(ctrl.pipeWr);
            ctrl.pipeWr = -1;
        }
    }
}

size_t heme_mac_info_string(const uint8_t *key, size_t key_len,
                            uint8_t *out_buf, size_t out_cap) {
    if (!key || key_len == 0 || !out_buf || out_cap == 0) {
        return 0;
    }
    @autoreleasepool {
        if (!running_in_app_bundle()) {
            return 0;
        }
        NSString *nsKey = ns_string_from_bytes(key, key_len);
        if (!nsKey) {
            return 0;
        }
        id raw = [[NSBundle mainBundle] objectForInfoDictionaryKey:nsKey];
        if (![raw isKindOfClass:[NSString class]]) {
            return 0;
        }
        NSString *trimmed = [(NSString *)raw stringByTrimmingCharactersInSet:
                             [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmed.length == 0 || [trimmed hasPrefix:@"@"]) {
            return 0;
        }
        const char *utf8 = [trimmed UTF8String];
        if (!utf8) {
            return 0;
        }
        size_t len = strlen(utf8);
        if (len == 0 || len > out_cap) {
            return 0;
        }
        memcpy(out_buf, utf8, len);
        return len;
    }
}

size_t heme_mac_app_version(uint8_t *out_buf, size_t out_cap) {
    static const uint8_t key[] = "CFBundleShortVersionString";
    return heme_mac_info_string(key, sizeof(key) - 1u, out_buf, out_cap);
}

// CoreGraphics only renders premultiplied alpha; ui.Window.upload_image expects straight RGBA.
static void unpremultiply_rgba(uint8_t *px, size_t count) {
    for (size_t i = 0; i < count; i++) {
        uint8_t *p = px + i * 4u;
        uint32_t a = p[3];
        if (a == 0u) {
            p[0] = 0u;
            p[1] = 0u;
            p[2] = 0u;
        } else if (a < 255u) {
            for (size_t c = 0; c < 3u; c++) {
                uint32_t v = ((uint32_t)p[c] * 255u + a / 2u) / a;
                p[c] = (uint8_t)(v > 255u ? 255u : v);
            }
        }
    }
}

uint64_t heme_mac_decode_icon(const uint8_t *path, size_t path_len,
                              uint8_t *out_rgba, size_t out_cap) {
    const size_t need = (size_t)HEME_ICON_PX * (size_t)HEME_ICON_PX * 4u;
    if (!path || path_len == 0 || !out_rgba || out_cap < need) {
        return 0u;
    }
    @autoreleasepool {
        NSString *nsPath = ns_string_from_bytes(path, path_len);
        if (!nsPath) {
            return 0u;
        }
        if ([nsPath hasPrefix:@"~/"]) {
            nsPath = [nsPath stringByExpandingTildeInPath];
        }
        struct stat st;
        const char *cPath = [nsPath fileSystemRepresentation];
        if (!cPath || stat(cPath, &st) != 0 || !S_ISREG(st.st_mode)) {
            return 0u;
        }
        if (st.st_size <= 0 || (uint64_t)st.st_size > (uint64_t)HEME_ICON_MAX_FILE_BYTES) {
            return 0u;
        }

        NSURL *url = [NSURL fileURLWithPath:nsPath];
        CGImageSourceRef src = url ? CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL) : NULL;
        CGImageRef cg = NULL;
        if (src) {
            CFDictionaryRef props = CGImageSourceCopyPropertiesAtIndex(src, 0, NULL);
            if (props) {
                CFNumberRef wnum = (CFNumberRef)CFDictionaryGetValue(props, kCGImagePropertyPixelWidth);
                CFNumberRef hnum = (CFNumberRef)CFDictionaryGetValue(props, kCGImagePropertyPixelHeight);
                long long pw = 0, ph = 0;
                if (wnum && CFNumberGetValue(wnum, kCFNumberLongLongType, &pw) &&
                    hnum && CFNumberGetValue(hnum, kCFNumberLongLongType, &ph)) {
                    CFRelease(props);
                    if (pw <= 0 || ph <= 0 ||
                        (unsigned long long)pw > (unsigned long long)HEME_ICON_MAX_SOURCE_PX ||
                        (unsigned long long)ph > (unsigned long long)HEME_ICON_MAX_SOURCE_PX) {
                        CFRelease(src);
                        return 0u;
                    }
                } else {
                    CFRelease(props);
                }
            }
            CFStringRef type = CGImageSourceGetType(src);
            bool is_svg = type && [(__bridge NSString *)type rangeOfString:@"svg" options:NSCaseInsensitiveSearch].location != NSNotFound;
            if (!is_svg) {
                NSDictionary *opts = @{
                    (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                    (id)kCGImageSourceThumbnailMaxPixelSize: @(HEME_ICON_PX),
                    (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
                };
                cg = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)opts);
            }
        }
        if (!cg) {
            // ImageIO cannot rasterize SVG (and a few other vector formats); NSImage may.
            NSImage *img = [[NSImage alloc] initWithContentsOfFile:nsPath];
            if (img && img.isValid) {
                NSSize sz = img.size;
                if (sz.width <= 0.0 || sz.height <= 0.0 ||
                    sz.width > (CGFloat)HEME_ICON_MAX_SOURCE_PX ||
                    sz.height > (CGFloat)HEME_ICON_MAX_SOURCE_PX) {
                    if (src) CFRelease(src);
                    return 0u;
                }
                cg = [img CGImageForProposedRect:NULL context:nil hints:nil];
                if (cg) {
                    CFRetain(cg);
                }
            }
        }
        if (src) {
            CFRelease(src);
        }
        if (!cg) {
            return 0u;
        }
        size_t iw = CGImageGetWidth(cg);
        size_t ih = CGImageGetHeight(cg);
        if (iw == 0u || ih == 0u ||
            iw > (size_t)HEME_ICON_MAX_SOURCE_PX || ih > (size_t)HEME_ICON_MAX_SOURCE_PX) {
            CGImageRelease(cg);
            return 0u;
        }
        CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        if (!cs) {
            CGImageRelease(cg);
            return 0u;
        }
        CGContextRef ctx = CGBitmapContextCreate(out_rgba, HEME_ICON_PX, HEME_ICON_PX, 8u,
                                                 HEME_ICON_PX * 4u, cs,
                                                 (CGBitmapInfo)(kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big));
        CGColorSpaceRelease(cs);
        if (!ctx) {
            CGImageRelease(cg);
            return 0u;
        }
        CGContextClearRect(ctx, CGRectMake(0.0, 0.0, HEME_ICON_PX, HEME_ICON_PX));
        const CGFloat side = (CGFloat)HEME_ICON_PX;
        CGFloat fw = (CGFloat)iw;
        CGFloat fh = (CGFloat)ih;
        CGFloat scale = side / (fw > fh ? fw : fh);
        CGFloat dw = fw * scale;
        CGFloat dh = fh * scale;
        CGFloat dx = (side - dw) * 0.5;
        CGFloat dy = (side - dh) * 0.5;
        CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
        CGContextDrawImage(ctx, CGRectMake(dx, dy, dw, dh), cg);
        CGContextRelease(ctx);
        CGImageRelease(cg);
        unpremultiply_rgba(out_rgba, (size_t)HEME_ICON_PX * (size_t)HEME_ICON_PX);
        return ((uint64_t)HEME_ICON_PX << 32) | (uint64_t)HEME_ICON_PX;
    }
}

static bool heme_secure_input_enabled = false;

void heme_mac_secure_input(int32_t on) {
    if (on) {
        if (!heme_secure_input_enabled) {
            (void)EnableSecureEventInput();
            heme_secure_input_enabled = true;
        }
    } else if (heme_secure_input_enabled) {
        (void)DisableSecureEventInput();
        heme_secure_input_enabled = false;
    }
}

size_t heme_mac_decode_image(const uint8_t *path, size_t path_len,
                             uint8_t *out_buf, size_t out_cap,
                             int32_t *out_dims) {
    if (!path || path_len == 0 || !out_dims) {
        return 0;
    }
    @autoreleasepool {
        NSString *nsPath = ns_string_from_bytes(path, path_len);
        if (!nsPath) {
            return 0;
        }
        NSURL *url = [NSURL fileURLWithPath:nsPath];
        if (!url) {
            return 0;
        }
        CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
        if (!src) {
            return 0;
        }
        CGImageRef image = CGImageSourceCreateImageAtIndex(src, 0, NULL);
        CFRelease(src);
        if (!image) {
            return 0;
        }
        size_t w = CGImageGetWidth(image);
        size_t h = CGImageGetHeight(image);
        if (w == 0 || h == 0 || w > 4096u || h > 4096u) {
            CGImageRelease(image);
            return 0;
        }
        out_dims[0] = (int32_t)w;
        out_dims[1] = (int32_t)h;
        size_t needed = w * h * 4u;
        if (!out_buf || out_cap < needed) {
            CGImageRelease(image);
            return needed;
        }

        CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        if (!cs) {
            CGImageRelease(image);
            return 0;
        }
        uint8_t *px = (uint8_t *)calloc(1u, needed);
        if (!px) {
            CGColorSpaceRelease(cs);
            CGImageRelease(image);
            return 0;
        }
        CGContextRef ctx = CGBitmapContextCreate(
            px, w, h, 8u, w * 4u, cs,
            (uint32_t)kCGImageAlphaPremultipliedLast | (uint32_t)kCGBitmapByteOrder32Big
        );
        CGColorSpaceRelease(cs);
        if (!ctx) {
            free(px);
            CGImageRelease(image);
            return 0;
        }
        CGContextDrawImage(ctx, CGRectMake(0.0, 0.0, (CGFloat)w, (CGFloat)h), image);
        CGContextRelease(ctx);
        CGImageRelease(image);

        unpremultiply_rgba(px, w * h);
        memcpy(out_buf, px, needed);
        free(px);
        return needed;
    }
}

size_t heme_mac_resource_dir(uint8_t *out_buf, size_t out_cap) {
    if (!out_buf || out_cap == 0) {
        return 0;
    }
    @autoreleasepool {
        if (!running_in_app_bundle()) {
            return 0;
        }
        NSString *res = [[NSBundle mainBundle] resourcePath];
        if (!res || res.length == 0) {
            return 0;
        }
        const char *utf8 = [res UTF8String];
        if (!utf8) {
            return 0;
        }
        size_t len = strlen(utf8);
        if (len == 0 || len > out_cap) {
            return 0;
        }
        memcpy(out_buf, utf8, len);
        return len;
    }
}

// ---- Clipboard history ----

static NSPasteboard *heme_clipboard_for_name(const uint8_t *name, size_t name_len) {
    if (!name || name_len == 0) {
        return [NSPasteboard generalPasteboard];
    }
    NSString *nsName = ns_string_from_bytes(name, name_len);
    if (!nsName) {
        return nil;
    }
    return [NSPasteboard pasteboardWithName:nsName];
}

static uint32_t heme_clipboard_behavior_of(NSPasteboard *pb) {
    if (@available(macOS 15.4, *)) {
        return (uint32_t)pb.accessBehavior;
    }
    return 0u;
}

uint32_t heme_mac_clipboard_behavior(const uint8_t *name, size_t name_len) {
    @autoreleasepool {
        NSPasteboard *pb = heme_clipboard_for_name(name, name_len);
        if (!pb) {
            return 0u;
        }
        return heme_clipboard_behavior_of(pb);
    }
}

static bool heme_clipboard_has_private_type(NSPasteboard *pb) {
    NSArray<NSPasteboardType> *types = pb.types;
    if (!types) {
        return false;
    }
    for (NSString *type in types) {
        if ([type isEqualToString:@"org.nspasteboard.ConcealedType"] ||
            [type isEqualToString:@"org.nspasteboard.TransientType"] ||
            [type isEqualToString:@"org.nspasteboard.AutoGeneratedType"] ||
            [type isEqualToString:@"com.agilebits.onepassword"]) {
            return true;
        }
    }
    return false;
}

static bool heme_clipboard_has_type(NSPasteboard *pb, NSString *wanted) {
    NSArray<NSPasteboardType> *types = pb.types;
    if (!types) {
        return false;
    }
    for (NSString *type in types) {
        if ([type isEqualToString:wanted]) {
            return true;
        }
    }
    return false;
}

#ifdef HEME_CLIPBOARD_TESTS
static int heme_clipboard_test_secure_override = -1;
void heme_mac_clipboard_test_override_secure(int32_t value) {
    heme_clipboard_test_secure_override = value;
}
#endif

static bool heme_clipboard_other_secure_input(void) {
#ifdef HEME_CLIPBOARD_TESTS
    if (heme_clipboard_test_secure_override >= 0) {
        return heme_clipboard_test_secure_override != 0;
    }
#endif
    if (!IsSecureEventInputEnabled()) {
        return false;
    }
    // Heme turns on secure input itself for password fields in its own forms.
    return !heme_secure_input_enabled;
}

static uint64_t heme_clipboard_probe_pb(NSPasteboard *pb) {
    uint32_t behavior = heme_clipboard_behavior_of(pb);
    uint32_t skip = (uint32_t)HEME_CLIP_SKIP_NONE;
    uint32_t kind = (uint32_t)HEME_CLIP_KIND_NONE;
    if (behavior == 3u) {
        skip = (uint32_t)HEME_CLIP_SKIP_DENIED;
    } else if (heme_clipboard_has_private_type(pb)) {
        skip = (uint32_t)HEME_CLIP_SKIP_PRIVATE;
    } else if (heme_clipboard_other_secure_input()) {
        skip = (uint32_t)HEME_CLIP_SKIP_SECURE;
    } else if (heme_clipboard_has_type(pb, NSPasteboardTypeFileURL) ||
               heme_clipboard_has_type(pb, @"NSFilenamesPboardType")) {
        kind = (uint32_t)HEME_CLIP_KIND_FILES;
    } else if ((heme_clipboard_has_type(pb, NSPasteboardTypePNG) ||
                heme_clipboard_has_type(pb, NSPasteboardTypeTIFF)) &&
               // Spreadsheets and slides add a picture of the copied text, so text wins. Browsers add an
               // image's address as text, but mark it as a URL.
               (!heme_clipboard_has_type(pb, NSPasteboardTypeString) ||
                heme_clipboard_has_type(pb, NSPasteboardTypeURL))) {
        kind = (uint32_t)HEME_CLIP_KIND_IMAGE;
    } else if (heme_clipboard_has_type(pb, NSPasteboardTypeString) ||
               heme_clipboard_has_type(pb, @"public.utf8-plain-text") ||
               heme_clipboard_has_type(pb, @"public.utf16-plain-text") ||
               heme_clipboard_has_type(pb, @"NSStringPboardType") ||
               heme_clipboard_has_type(pb, @"public.rtf")) {
        kind = (uint32_t)HEME_CLIP_KIND_TEXT;
    } else {
        skip = (uint32_t)HEME_CLIP_SKIP_EMPTY;
    }
    uint64_t secure = heme_clipboard_other_secure_input() ? 1u : 0u;
    return (uint64_t)skip | ((uint64_t)kind << 8) | ((uint64_t)behavior << 16) | (secure << 24);
}

uint64_t heme_mac_clipboard_probe(const uint8_t *name, size_t name_len) {
    @autoreleasepool {
        NSPasteboard *pb = heme_clipboard_for_name(name, name_len);
        if (!pb) {
            return (uint64_t)HEME_CLIP_SKIP_ERROR;
        }
        return heme_clipboard_probe_pb(pb);
    }
}

// If something else was copied since the types were checked, what was read may be private. The watcher
// reports the newer copy separately.
static bool heme_clip_replaced(NSPasteboard *pb, NSInteger before) {
    return pb.changeCount != before;
}

static uint64_t heme_clip_pack(uint32_t status, size_t len) {
    return ((uint64_t)status << 32) | (uint64_t)(uint32_t)len;
}

uint64_t heme_mac_clipboard_capture_text(const uint8_t *name, size_t name_len,
                                         uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        NSPasteboard *pb = heme_clipboard_for_name(name, name_len);
        if (!pb) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_ERROR, 0u);
        }
        NSInteger before = pb.changeCount;
        uint64_t probe = heme_clipboard_probe_pb(pb);
        uint32_t skip = (uint32_t)(probe & 0xffu);
        uint32_t kind = (uint32_t)((probe >> 8) & 0xffu);
        if (skip != (uint32_t)HEME_CLIP_SKIP_NONE) {
            return heme_clip_pack(skip, 0u);
        }
        if (kind != (uint32_t)HEME_CLIP_KIND_TEXT) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_EMPTY, 0u);
        }
        NSString *str = [pb stringForType:NSPasteboardTypeString];
        if (!str) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_EMPTY, 0u);
        }
        NSData *utf8 = [str dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:NO];
        if (!utf8) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_ERROR, 0u);
        }
        if (utf8.length == 0u) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_EMPTY, 0u);
        }
        if (utf8.length > (NSUInteger)(1024u * 1024u)) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_TOO_LARGE, 0u);
        }
        if (!out_buf || out_cap < utf8.length) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_TOO_LARGE, 0u);
        }
        if (heme_clip_replaced(pb, before)) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_ERROR, 0u);
        }
        memcpy(out_buf, utf8.bytes, utf8.length);
        return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_NONE, utf8.length);
    }
}

static void heme_clip_png_dims(NSData *data, uint32_t *out_w, uint32_t *out_h) {
    if (out_w) *out_w = 0u;
    if (out_h) *out_h = 0u;
    if (!data || data.length == 0u) {
        return;
    }
    CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!src) {
        return;
    }
    CFDictionaryRef props = CGImageSourceCopyPropertiesAtIndex(src, 0, NULL);
    if (props) {
        CFNumberRef pw = (CFNumberRef)CFDictionaryGetValue(props, kCGImagePropertyPixelWidth);
        CFNumberRef ph = (CFNumberRef)CFDictionaryGetValue(props, kCGImagePropertyPixelHeight);
        int32_t w = 0;
        int32_t h = 0;
        if (pw && CFNumberGetValue(pw, kCFNumberSInt32Type, &w) && w > 0 && out_w) {
            *out_w = (uint32_t)w;
        }
        if (ph && CFNumberGetValue(ph, kCFNumberSInt32Type, &h) && h > 0 && out_h) {
            *out_h = (uint32_t)h;
        }
        CFRelease(props);
    }
    CFRelease(src);
}

uint64_t heme_mac_clipboard_capture_image(const uint8_t *name, size_t name_len,
                                          uint8_t *out_buf, size_t out_cap,
                                          uint32_t *out_dims) {
    if (out_dims) {
        out_dims[0] = 0u;
        out_dims[1] = 0u;
    }
    @autoreleasepool {
        NSPasteboard *pb = heme_clipboard_for_name(name, name_len);
        if (!pb) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_ERROR, 0u);
        }
        NSInteger before = pb.changeCount;
        uint64_t probe = heme_clipboard_probe_pb(pb);
        uint32_t skip = (uint32_t)(probe & 0xffu);
        uint32_t kind = (uint32_t)((probe >> 8) & 0xffu);
        if (skip != (uint32_t)HEME_CLIP_SKIP_NONE) {
            return heme_clip_pack(skip, 0u);
        }
        if (kind != (uint32_t)HEME_CLIP_KIND_IMAGE) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_EMPTY, 0u);
        }
        NSData *png = [pb dataForType:NSPasteboardTypePNG];
        NSData *chosen = nil;
        uint32_t w = 0u;
        uint32_t h = 0u;
        if (png && png.length > 0u) {
            chosen = png;
            heme_clip_png_dims(png, &w, &h);
        } else {
            NSData *tiff = [pb dataForType:NSPasteboardTypeTIFF];
            // TIFF is usually uncompressed, so it may be far larger than the PNG that gets stored.
            if (tiff && tiff.length > (NSUInteger)(64u * 1024u * 1024u)) {
                return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_TOO_LARGE, 0u);
            }
            if (tiff && tiff.length > 0u) {
                NSBitmapImageRep *rep = [NSBitmapImageRep imageRepWithData:tiff];
                if (rep) {
                    NSData *converted = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
                    if (converted && converted.length > 0u) {
                        chosen = converted;
                        w = (uint32_t)(rep.pixelsWide > 0 ? rep.pixelsWide : 0);
                        h = (uint32_t)(rep.pixelsHigh > 0 ? rep.pixelsHigh : 0);
                        if (w == 0u || h == 0u) {
                            heme_clip_png_dims(converted, &w, &h);
                        }
                    }
                }
            }
        }
        if (!chosen || chosen.length == 0u) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_EMPTY, 0u);
        }
        if (chosen.length > (NSUInteger)(20u * 1024u * 1024u)) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_TOO_LARGE, 0u);
        }
        if (!out_buf || out_cap < chosen.length) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_TOO_LARGE, 0u);
        }
        if (heme_clip_replaced(pb, before)) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_ERROR, 0u);
        }
        memcpy(out_buf, chosen.bytes, chosen.length);
        if (out_dims) {
            out_dims[0] = w;
            out_dims[1] = h;
        }
        return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_NONE, chosen.length);
    }
}

uint64_t heme_mac_clipboard_capture_files(const uint8_t *name, size_t name_len,
                                          uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        NSPasteboard *pb = heme_clipboard_for_name(name, name_len);
        if (!pb) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_ERROR, 0u);
        }
        NSInteger before = pb.changeCount;
        uint64_t probe = heme_clipboard_probe_pb(pb);
        uint32_t skip = (uint32_t)(probe & 0xffu);
        uint32_t kind = (uint32_t)((probe >> 8) & 0xffu);
        if (skip != (uint32_t)HEME_CLIP_SKIP_NONE) {
            return heme_clip_pack(skip, 0u);
        }
        if (kind != (uint32_t)HEME_CLIP_KIND_FILES) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_EMPTY, 0u);
        }
        NSMutableArray<NSString *> *paths = [NSMutableArray array];
        if (heme_clipboard_has_type(pb, NSPasteboardTypeFileURL)) {
            NSArray *urls = [pb readObjectsForClasses:@[[NSURL class]]
                                              options:@{ NSPasteboardURLReadingFileURLsOnlyKey: @YES }];
            for (id obj in urls) {
                if ([obj isKindOfClass:[NSURL class]]) {
                    NSString *path = [(NSURL *)obj path];
                    if (path && path.length > 0u) {
                        [paths addObject:path];
                    }
                }
            }
        }
        if (paths.count == 0u) {
            id plist = [pb propertyListForType:@"NSFilenamesPboardType"];
            if ([plist isKindOfClass:[NSArray class]]) {
                for (id obj in (NSArray *)plist) {
                    if ([obj isKindOfClass:[NSString class]] && [(NSString *)obj length] > 0u) {
                        [paths addObject:(NSString *)obj];
                    }
                }
            }
        }
        if (paths.count == 0u) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_EMPTY, 0u);
        }
        size_t total = 0u;
        for (NSString *path in paths) {
            const char *utf8 = [path UTF8String];
            if (!utf8) {
                continue;
            }
            size_t len = strlen(utf8);
            if (len == 0u) {
                continue;
            }
            total += len + 1u;
            if (total > (size_t)(256u * 1024u)) {
                return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_TOO_LARGE, 0u);
            }
        }
        if (total == 0u) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_EMPTY, 0u);
        }
        if (!out_buf || out_cap < total) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_TOO_LARGE, 0u);
        }
        if (heme_clip_replaced(pb, before)) {
            return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_ERROR, 0u);
        }
        size_t cursor = 0u;
        for (NSString *path in paths) {
            const char *utf8 = [path UTF8String];
            if (!utf8) continue;
            size_t len = strlen(utf8);
            if (len == 0u) continue;
            memcpy(out_buf + cursor, utf8, len);
            cursor += len;
            out_buf[cursor] = 0u;
            cursor += 1u;
        }
        return heme_clip_pack((uint32_t)HEME_CLIP_SKIP_NONE, cursor);
    }
}

int32_t heme_mac_clipboard_write_text(const uint8_t *name, size_t name_len,
                                      const uint8_t *text, size_t len) {
    if (!text || len == 0u) {
        return 0;
    }
    @autoreleasepool {
        NSPasteboard *pb = heme_clipboard_for_name(name, name_len);
        if (!pb) {
            return 0;
        }
        NSString *str = [[NSString alloc] initWithBytes:text length:len encoding:NSUTF8StringEncoding];
        if (!str) {
            return 0;
        }
        [pb clearContents];
        return [pb setString:str forType:NSPasteboardTypeString] ? 1 : 0;
    }
}

int32_t heme_mac_clipboard_write_image(const uint8_t *name, size_t name_len,
                                       const uint8_t *png, size_t len) {
    if (!png || len == 0u) {
        return 0;
    }
    @autoreleasepool {
        NSPasteboard *pb = heme_clipboard_for_name(name, name_len);
        if (!pb) {
            return 0;
        }
        NSData *data = [NSData dataWithBytes:png length:len];
        if (!data) {
            return 0;
        }
        [pb clearContents];
        return [pb setData:data forType:NSPasteboardTypePNG] ? 1 : 0;
    }
}

int32_t heme_mac_clipboard_write_files(const uint8_t *name, size_t name_len,
                                       const uint8_t *paths_nul, size_t len) {
    if (!paths_nul || len == 0u) {
        return 0;
    }
    @autoreleasepool {
        NSPasteboard *pb = heme_clipboard_for_name(name, name_len);
        if (!pb) {
            return 0;
        }
        NSMutableArray<NSURL *> *urls = [NSMutableArray array];
        size_t i = 0u;
        while (i < len) {
            size_t start = i;
            while (i < len && paths_nul[i] != 0u) {
                i++;
            }
            if (i > start) {
                NSString *p = ns_string_from_bytes(paths_nul + start, i - start);
                if (p && p.length > 0u) {
                    [urls addObject:[NSURL fileURLWithPath:p]];
                }
            }
            if (i < len && paths_nul[i] == 0u) {
                i++;
            }
        }
        if (urls.count == 0u) {
            return 0;
        }
        [pb clearContents];
        return [pb writeObjects:urls] ? 1 : 0;
    }
}

// The app the last detected copy came from. Main thread only.
static NSString *heme_clip_source_id = nil;
static NSString *heme_clip_source_name = nil;

// Runs on the main thread only, so nothing here needs a lock.
@interface HemeClipWatchCtx : NSObject
@property (nonatomic, strong) NSPasteboard *pasteboard;
@property (nonatomic, strong) dispatch_source_t timer;
@property (nonatomic, strong) id observer;
@property (nonatomic, strong) NSRunningApplication *front;
@property (nonatomic, assign) NSInteger lastCount;
@property (nonatomic, assign) bool wasSecure;
@property (nonatomic, assign) int wrFd;
- (void)check;
@end

@implementation HemeClipWatchCtx
- (void)check {
    // Secure entry may have ended just after the copy, so the previous check counts too.
    bool secure = heme_clipboard_other_secure_input();
    bool skip = secure || self.wasSecure;
    self.wasSecure = secure;
    NSInteger count = self.pasteboard.changeCount;
    if (count == self.lastCount) {
        return;
    }
    self.lastCount = count;
    if (skip || self.wrFd < 0) {
        return;
    }
    heme_clip_source_id = self.front.bundleIdentifier;
    heme_clip_source_name = self.front.localizedName;
    uint8_t byte = 1u;
    ssize_t rc = write(self.wrFd, &byte, 1u);
    (void)rc;
}
@end

uint64_t heme_mac_clipboard_watch_start(const uint8_t *name, size_t name_len,
                                        uint32_t interval_ms, uint32_t leeway_ms,
                                        int32_t wr_fd) {
    @autoreleasepool {
        NSPasteboard *pb = heme_clipboard_for_name(name, name_len);
        if (!pb) {
            return 0u;
        }
        uint32_t interval = interval_ms == 0u ? 500u : interval_ms;
        if (interval < 100u) interval = 100u;
        HemeClipWatchCtx *ctx = [[HemeClipWatchCtx alloc] init];
        ctx.pasteboard = pb;
        ctx.lastCount = pb.changeCount;
        ctx.wasSecure = heme_clipboard_other_secure_input();
        ctx.front = [[NSWorkspace sharedWorkspace] frontmostApplication];
        ctx.wrFd = wr_fd;
        dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        if (!timer) {
            return 0u;
        }
        ctx.timer = timer;
        uint64_t interval_ns = (uint64_t)interval * NSEC_PER_MSEC;
        dispatch_source_set_timer(timer,
                                  dispatch_time(DISPATCH_TIME_NOW, (int64_t)interval_ns),
                                  interval_ns,
                                  (uint64_t)leeway_ms * NSEC_PER_MSEC);
        __weak HemeClipWatchCtx *weak = ctx;
        dispatch_source_set_event_handler(timer, ^{
            @autoreleasepool {
                [weak check];
            }
        });
        // People copy and then switch apps at once. Checking at the switch, before noting the new app, credits
        // the copy to the app it was made in, which the list of ignored apps depends on.
        ctx.observer = [[[NSWorkspace sharedWorkspace] notificationCenter]
            addObserverForName:NSWorkspaceDidActivateApplicationNotification
                        object:nil
                         queue:nil
                    usingBlock:^(NSNotification *note) {
            HemeClipWatchCtx *strong = weak;
            [strong check];
            strong.front = note.userInfo[NSWorkspaceApplicationKey];
        }];
        dispatch_resume(timer);
        return (uint64_t)(uintptr_t)(__bridge_retained void *)ctx;
    }
}

void heme_mac_clipboard_watch_stop(uint64_t handle) {
    if (handle == 0u) {
        return;
    }
    @autoreleasepool {
        HemeClipWatchCtx *ctx =
            (__bridge_transfer HemeClipWatchCtx *)(void *)(uintptr_t)handle;
        [[[NSWorkspace sharedWorkspace] notificationCenter] removeObserver:ctx.observer];
        ctx.observer = nil;
        dispatch_source_cancel(ctx.timer);
        ctx.timer = nil;
        // A handler already queued must not write to a closed pipe.
        ctx.wrFd = -1;
        heme_clip_source_id = nil;
        heme_clip_source_name = nil;
    }
}

static int32_t heme_copy_ns_utf8(NSString *str, uint8_t *out_buf, size_t out_cap) {
    if (!str || str.length == 0u || !out_buf || out_cap == 0u) {
        return 0;
    }
    const char *utf8 = [str UTF8String];
    if (!utf8) {
        return 0;
    }
    size_t len = strlen(utf8);
    if (len == 0u || len > out_cap) {
        return 0;
    }
    memcpy(out_buf, utf8, len);
    return (int32_t)len;
}

int32_t heme_mac_clipboard_source_id(uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        return heme_copy_ns_utf8(heme_clip_source_id, out_buf, out_cap);
    }
}

int32_t heme_mac_clipboard_source_name(uint8_t *out_buf, size_t out_cap) {
    @autoreleasepool {
        return heme_copy_ns_utf8(heme_clip_source_name, out_buf, out_cap);
    }
}

int32_t heme_mac_accessibility_trusted(void) {
    return AXIsProcessTrusted() ? 1 : 0;
}

// The key that types "v" while Command is held. It moves with the layout, for example on Dvorak.
static CGKeyCode heme_paste_keycode(void) {
    CGKeyCode found = (CGKeyCode)kVK_ANSI_V;
    TISInputSourceRef source = TISCopyCurrentKeyboardLayoutInputSource();
    if (!source) {
        return found;
    }
    CFDataRef data = (CFDataRef)TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData);
    if (data) {
        const UCKeyboardLayout *layout = (const UCKeyboardLayout *)CFDataGetBytePtr(data);
        for (UInt16 key = 0; key < 128; key++) {
            UInt32 dead = 0;
            UniCharCount len = 0;
            UniChar chars[4] = {0};
            OSStatus status = UCKeyTranslate(layout, key, kUCKeyActionDown, (cmdKey >> 8) & 0xFF, LMGetKbdType(),
                                             kUCKeyTranslateNoDeadKeysMask, &dead, 4, &len, chars);
            if (status == noErr && len == 1 && chars[0] == 'v') {
                found = (CGKeyCode)key;
                break;
            }
        }
    }
    CFRelease(source);
    return found;
}

static void heme_post_paste(void) {
    CGEventSourceRef src = CGEventSourceCreate(kCGEventSourceStateHIDSystemState);
    if (!src) {
        return;
    }
    CGKeyCode key = heme_paste_keycode();
    CGEventRef down = CGEventCreateKeyboardEvent(src, key, true);
    CGEventRef up = CGEventCreateKeyboardEvent(src, key, false);
    if (down && up) {
        CGEventSetFlags(down, kCGEventFlagMaskCommand);
        CGEventSetFlags(up, kCGEventFlagMaskCommand);
        CGEventPost(kCGHIDEventTap, down);
        CGEventPost(kCGHIDEventTap, up);
    }
    if (down) CFRelease(down);
    if (up) CFRelease(up);
    CFRelease(src);
}

// frontmostApplication only updates while the main run loop runs, so this checks between turns of the loop
// instead of sleeping. The first check also comes a moment later, once the panel has given up the keyboard.
static uint64_t heme_paste_generation = 0;

static void heme_paste_when_frontmost(pid_t target, uint32_t left_ms, uint64_t generation) {
    const uint32_t step_ms = 20u;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)step_ms * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (generation != heme_paste_generation) {
            return;
        }
        NSRunningApplication *front = [[NSWorkspace sharedWorkspace] frontmostApplication];
        if (front && front.processIdentifier == target && !NSApp.keyWindow.visible) {
            heme_post_paste();
        } else if (left_ms > step_ms) {
            heme_paste_when_frontmost(target, left_ms - step_ms, generation);
        }
    });
}

void heme_mac_paste_cancel(void) {
    heme_paste_generation++;
}

int32_t heme_mac_paste_if_frontmost(int32_t target_pid, uint32_t timeout_ms) {
    heme_mac_paste_cancel();
    if (target_pid <= 0) {
        return 0;
    }
    if (!AXIsProcessTrusted()) {
        return -1;
    }
    heme_paste_when_frontmost((pid_t)target_pid, timeout_ms, heme_paste_generation);
    return 1;
}

int32_t heme_mac_exclude_from_backup(const uint8_t *path, size_t path_len) {
    if (!path || path_len == 0u) {
        return 0;
    }
    @autoreleasepool {
        NSString *nsPath = ns_string_from_bytes(path, path_len);
        if (!nsPath) {
            return 0;
        }
        NSURL *url = [NSURL fileURLWithPath:nsPath];
        if (!url) {
            return 0;
        }
        NSError *err = nil;
        BOOL ok = [url setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:&err];
        return ok ? 1 : 0;
    }
}

// Longest notes text returned for one event; invitations can carry whole email threads.
#define HEME_CALENDAR_NOTES_MAX 4000u

static NSString *calendar_text(NSString *text, NSUInteger max) {
    if (!text) {
        return @"";
    }
    if (max == 0u || text.length <= max) {
        return text;
    }
    // Cutting inside an emoji would leave text that cannot be written as UTF-8.
    NSRange edge = [text rangeOfComposedCharacterSequenceAtIndex:max];
    return [text substringToIndex:edge.location];
}

// Asks macOS once per process, then waits. The question stays on screen after the wait ends.
static int64_t calendar_access(uint32_t wait_ms) {
    static dispatch_group_t answered;
    static dispatch_once_t once;
    static EKEventStore *asking;
    if ([EKEventStore authorizationStatusForEntityType:EKEntityTypeEvent] == EKAuthorizationStatusNotDetermined) {
        dispatch_once(&once, ^{
            answered = dispatch_group_create();
            asking = [[EKEventStore alloc] init];
            dispatch_group_enter(answered);
            [asking requestFullAccessToEventsWithCompletion:^(BOOL granted, NSError *error) {
                (void)granted;
                (void)error;
                dispatch_group_leave(answered);
            }];
        });
        if (dispatch_group_wait(answered, dispatch_time(DISPATCH_TIME_NOW, (int64_t)wait_ms * (int64_t)NSEC_PER_MSEC)) != 0) {
            return HEME_CALENDAR_WAITING;
        }
    }
    return [EKEventStore authorizationStatusForEntityType:EKEntityTypeEvent] == EKAuthorizationStatusFullAccess
        ? 0 : HEME_CALENDAR_DENIED;
}

static BOOL calendar_declined(EKEvent *event) {
    for (EKParticipant *person in event.attendees) {
        if (person.isCurrentUser) {
            return person.participantStatus == EKParticipantStatusDeclined;
        }
    }
    return NO;
}

int64_t heme_mac_calendar_events(uint32_t days, uint32_t wait_ms, uint8_t *out_buf, size_t out_cap) {
    if (days == 0u || !out_buf || out_cap == 0u) {
        return HEME_CALENDAR_FAILED;
    }
    @autoreleasepool {
        int64_t access = calendar_access(wait_ms);
        if (access != 0) {
            return access;
        }
        // Gregorian whatever calendar the Mac shows, so the dates read the same for every extension.
        NSCalendar *gregorian = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
        gregorian.timeZone = [NSTimeZone localTimeZone];
        NSDateFormatter *local = [[NSDateFormatter alloc] init];
        local.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        local.calendar = gregorian;
        local.timeZone = gregorian.timeZone;
        local.dateFormat = @"yyyy-MM-dd'T'HH:mm";

        NSDate *today = [gregorian startOfDayForDate:[NSDate date]];
        NSDate *until = [gregorian dateByAddingUnit:NSCalendarUnitDay value:(NSInteger)days toDate:today options:0];
        // A store made before access was granted keeps returning nothing.
        EKEventStore *store = [[EKEventStore alloc] init];
        NSPredicate *range = [store predicateForEventsWithStartDate:today endDate:until calendars:nil];
        NSArray<EKEvent *> *events = [[store eventsMatchingPredicate:range]
            sortedArrayUsingSelector:@selector(compareStartDateWithEvent:)];

        NSMutableArray *rows = [NSMutableArray arrayWithCapacity:events.count];
        for (EKEvent *event in events) {
            NSDate *start = event.startDate;
            NSDate *end = event.endDate ?: start;
            // The search also returns what ended at midnight today or starts at the final midnight.
            if (!start || [start compare:until] != NSOrderedAscending
                || ([start compare:today] == NSOrderedAscending && [end compare:today] != NSOrderedDescending)) {
                continue;
            }
            NSInteger day = [gregorian components:NSCalendarUnitDay fromDate:today
                                           toDate:[gregorian startOfDayForDate:start] options:0].day;
            // Every occurrence of a repeating event has the same identifier.
            NSString *ident = [NSString stringWithFormat:@"%@@%.0f",
                               event.eventIdentifier ?: event.calendarItemIdentifier, start.timeIntervalSince1970];
            [rows addObject:@{
                @"id": ident,
                @"title": calendar_text(event.title, 0u),
                @"calendar": calendar_text(event.calendar.title, 0u),
                @"starts_at": @(floor(start.timeIntervalSince1970)),
                @"ends_at": @(floor(end.timeIntervalSince1970)),
                @"starts": [local stringFromDate:start],
                @"ends": [local stringFromDate:end],
                @"day": @(day),
                @"all_day": event.allDay ? @YES : @NO,
                @"repeats": event.hasRecurrenceRules ? @YES : @NO,
                @"declined": calendar_declined(event) ? @YES : @NO,
                @"canceled": event.status == EKEventStatusCanceled ? @YES : @NO,
                @"location": calendar_text(event.location, 0u),
                @"url": calendar_text(event.URL.absoluteString, 0u),
                @"notes": calendar_text(event.hasNotes ? event.notes : nil, HEME_CALENDAR_NOTES_MAX),
            }];
        }
        NSData *json = [NSJSONSerialization dataWithJSONObject:rows options:0 error:NULL];
        if (!json) {
            return HEME_CALENDAR_FAILED;
        }
        if (json.length > out_cap) {
            return HEME_CALENDAR_TOO_LARGE;
        }
        memcpy(out_buf, json.bytes, json.length);
        return (int64_t)json.length;
    }
}
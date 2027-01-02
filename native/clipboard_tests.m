#include "heme_mac.h"

#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>

#include <stdio.h>
#include <string.h>
#include <unistd.h>

static int failures = 0;

#define CHECK(cond) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); \
        failures++; \
    } \
} while (0)

static uint32_t packed_status(uint64_t ret) {
    return (uint32_t)(ret >> 32);
}

static uint64_t packed_len(uint64_t ret) {
    return ret & 0xffffffffull;
}

static uint64_t probe_name(NSString *name) {
    const char *utf8 = [name UTF8String];
    return heme_mac_clipboard_probe((const uint8_t *)utf8, strlen(utf8));
}

static uint64_t capture_text_name(NSString *name, uint8_t *buf, size_t cap) {
    const char *utf8 = [name UTF8String];
    return heme_mac_clipboard_capture_text((const uint8_t *)utf8, strlen(utf8), buf, cap);
}

static int32_t write_text_name(NSString *name, NSString *text) {
    const char *n = [name UTF8String];
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    return heme_mac_clipboard_write_text((const uint8_t *)n, strlen(n), (const uint8_t *)data.bytes, data.length);
}

static void test_text_round_trip(void) {
    @autoreleasepool {
        NSPasteboard *pb = [NSPasteboard pasteboardWithUniqueName];
        NSString *name = pb.name;
        NSString *text = @"clipboard native text ✓";
        CHECK(write_text_name(name, text) == 1);

        uint64_t probed = probe_name(name);
        CHECK((probed & 0xffu) == HEME_CLIP_SKIP_NONE);
        CHECK(((probed >> 8) & 0xffu) == HEME_CLIP_KIND_TEXT);

        uint8_t buf[1024];
        uint64_t ret = capture_text_name(name, buf, sizeof(buf));
        CHECK(packed_status(ret) == HEME_CLIP_SKIP_NONE);
        uint64_t len = packed_len(ret);
        NSData *expected = [text dataUsingEncoding:NSUTF8StringEncoding];
        CHECK(len == expected.length);
        CHECK(len == expected.length && memcmp(buf, expected.bytes, (size_t)len) == 0);

        // Over-limit text is reported without copying.
        NSMutableString *huge = [NSMutableString stringWithCapacity:(1024 * 1024 + 16)];
        for (NSUInteger i = 0; i < 1024 * 1024 + 16; i++) {
            [huge appendString:@"a"];
        }
        CHECK(write_text_name(name, huge) == 1);
        uint64_t huge_ret = capture_text_name(name, buf, sizeof(buf));
        CHECK(packed_status(huge_ret) == HEME_CLIP_SKIP_TOO_LARGE);
        [pb releaseGlobally];
    }
}

static NSData *tiny_png(void) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL
                      pixelsWide:2
                      pixelsHigh:1
                       bitsPerSample:8
                     samplesPerPixel:4
                            hasAlpha:YES
                            isPlanar:NO
                      colorSpaceName:NSCalibratedRGBColorSpace
                         bytesPerRow:0
                        bitsPerPixel:0];
    unsigned char *px = [rep bitmapData];
    px[0] = 255; px[1] = 0; px[2] = 0; px[3] = 255;
    px[4] = 0; px[5] = 255; px[6] = 0; px[7] = 255;
    return [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
}

static void test_image_round_trip(void) {
    @autoreleasepool {
        NSData *png = tiny_png();
        CHECK(png.length > 0);
        NSPasteboard *pb = [NSPasteboard pasteboardWithUniqueName];
        NSString *name = pb.name;
        const char *n = [name UTF8String];
        CHECK(heme_mac_clipboard_write_image((const uint8_t *)n, strlen(n),
                                             (const uint8_t *)png.bytes, png.length) == 1);
        uint64_t probed = probe_name(name);
        CHECK((probed & 0xffu) == HEME_CLIP_SKIP_NONE);
        CHECK(((probed >> 8) & 0xffu) == HEME_CLIP_KIND_IMAGE);

        uint8_t *buf = (uint8_t *)malloc(20u * 1024u * 1024u);
        CHECK(buf != NULL);
        uint32_t dims[2] = {0, 0};
        uint64_t ret = heme_mac_clipboard_capture_image((const uint8_t *)n, strlen(n),
                                                        buf, 20u * 1024u * 1024u,
                                                        dims);
        CHECK(packed_status(ret) == HEME_CLIP_SKIP_NONE);
        CHECK(dims[0] == 2 && dims[1] == 1);
        uint64_t len = packed_len(ret);
        CHECK(len > 0 && len <= png.length + 64);
        if (len > 0 && packed_status(ret) == HEME_CLIP_SKIP_NONE) {
            // PNG re-encoding may differ but begins with the PNG signature.
            const uint8_t sig[8] = {0x89, 'P', 'N', 'G', 0x0d, 0x0a, 0x1a, 0x0a};
            CHECK(memcmp(buf, sig, 8) == 0);
        }
        free(buf);
        [pb releaseGlobally];
    }
}

static uint32_t kind_with_types(NSArray<NSPasteboardType> *types) {
    NSPasteboard *pb = [NSPasteboard pasteboardWithUniqueName];
    [pb declareTypes:types owner:nil];
    for (NSPasteboardType type in types) {
        [pb setData:[@"https://example.com" dataUsingEncoding:NSUTF8StringEncoding] forType:type];
    }
    uint32_t kind = (uint32_t)((probe_name(pb.name) >> 8) & 0xffu);
    [pb releaseGlobally];
    return kind;
}

static void test_text_with_a_picture_of_itself_is_text(void) {
    @autoreleasepool {
        CHECK(kind_with_types(@[NSPasteboardTypeString, NSPasteboardTypeTIFF]) == HEME_CLIP_KIND_TEXT);
        CHECK(kind_with_types(@[NSPasteboardTypeURL, NSPasteboardTypeString, NSPasteboardTypeTIFF]) == HEME_CLIP_KIND_IMAGE);
        CHECK(kind_with_types(@[NSPasteboardTypeTIFF]) == HEME_CLIP_KIND_IMAGE);
    }
}

static void test_files_round_trip(void) {
    @autoreleasepool {
        NSPasteboard *pb = [NSPasteboard pasteboardWithUniqueName];
        NSString *name = pb.name;
        const char *n = [name UTF8String];
        const char *paths = "/etc/hosts\0/usr/bin/true\0";
        size_t paths_len = strlen("/etc/hosts") + 1 + strlen("/usr/bin/true") + 1;
        CHECK(heme_mac_clipboard_write_files((const uint8_t *)n, strlen(n),
                                             (const uint8_t *)paths, paths_len) == 1);
        uint64_t probed = probe_name(name);
        CHECK((probed & 0xffu) == HEME_CLIP_SKIP_NONE);
        CHECK(((probed >> 8) & 0xffu) == HEME_CLIP_KIND_FILES);
        uint8_t buf[4096];
        uint64_t ret = heme_mac_clipboard_capture_files((const uint8_t *)n, strlen(n), buf, sizeof(buf));
        CHECK(packed_status(ret) == HEME_CLIP_SKIP_NONE);
        uint64_t len = packed_len(ret);
        CHECK(len > 0);
        CHECK(len >= 10u && memcmp(buf, "/etc/hosts", 10) == 0);
        [pb releaseGlobally];
    }
}

@interface HemeLazyProvider : NSObject <NSPasteboardItemDataProvider>
@property (nonatomic, assign) BOOL textWasRequested;
@end

@implementation HemeLazyProvider
- (void)pasteboard:(NSPasteboard *)pasteboard
              item:(NSPasteboardItem *)item
 provideDataForType:(NSPasteboardType)type {
    (void)pasteboard;
    (void)item;
    if ([type isEqualToString:NSPasteboardTypeString]) {
        self.textWasRequested = YES;
    }
    NSData *d = [@"lazy secret" dataUsingEncoding:NSUTF8StringEncoding];
    [item setData:d forType:type];
}
@end

static void test_private_types_are_not_read(void) {
    NSArray<NSString *> *private_types = @[
        @"org.nspasteboard.ConcealedType",
        @"org.nspasteboard.TransientType",
        @"org.nspasteboard.AutoGeneratedType",
        @"com.agilebits.onepassword",
    ];
    for (NSString *private_type in private_types) {
        @autoreleasepool {
            NSPasteboard *pb = [NSPasteboard pasteboardWithUniqueName];
            NSString *name = pb.name;
            NSPasteboardItem *item = [[NSPasteboardItem alloc] init];
            HemeLazyProvider *provider = [[HemeLazyProvider alloc] init];
            BOOL set_ok = [item setDataProvider:provider forTypes:@[private_type, NSPasteboardTypeString]];
            CHECK(set_ok);
            [pb clearContents];
            CHECK([pb writeObjects:@[item]]);
            CHECK(!provider.textWasRequested);

            uint64_t probed = probe_name(name);
            CHECK((probed & 0xffu) == HEME_CLIP_SKIP_PRIVATE);
            uint8_t buf[1024];
            uint64_t ret = capture_text_name(name, buf, sizeof(buf));
            CHECK(packed_status(ret) == HEME_CLIP_SKIP_PRIVATE);
            CHECK(!provider.textWasRequested);
            [pb releaseGlobally];
        }
    }
}

static void run_main_loop(double seconds) {
    CFAbsoluteTime end = CFAbsoluteTimeGetCurrent() + seconds;
    while (CFAbsoluteTimeGetCurrent() < end) {
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, false);
    }
}

static bool readable(int fd) {
    fd_set set;
    FD_ZERO(&set);
    FD_SET(fd, &set);
    struct timeval none = {0};
    return select(fd + 1, &set, NULL, NULL, &none) > 0;
}

static bool take_byte(int fd) {
    uint8_t byte = 0;
    return readable(fd) && read(fd, &byte, 1) == 1;
}

static void test_watch_timer_and_paste_guards(void) {
    @autoreleasepool {
        int32_t rd = -1, wr = -1;
        CHECK(heme_mac_pipe_create(&rd, &wr) == 0);
        CHECK(rd >= 0 && wr >= 0);
        NSPasteboard *pb = [NSPasteboard pasteboardWithUniqueName];
        NSString *name = pb.name;
        const char *n = [name UTF8String];
        uint64_t watch = heme_mac_clipboard_watch_start((const uint8_t *)n, strlen(n), 100u, 10u, wr);
        CHECK(watch != 0u);
        run_main_loop(0.15);
        CHECK(!readable(rd));
        CHECK(write_text_name(name, @"watch me") == 1);
        run_main_loop(1.0);
        CHECK(take_byte(rd));

        // A copy followed at once by an app switch is reported at the switch and credited to the first app.
        uint8_t source[256];
        NSNotificationCenter *center = [[NSWorkspace sharedWorkspace] notificationCenter];
        NSRunningApplication *other = nil;
        NSString *frontName = [[NSWorkspace sharedWorkspace] frontmostApplication].localizedName;
        for (NSRunningApplication *app in [[NSWorkspace sharedWorkspace] runningApplications]) {
            if (app.localizedName.length > 0 && ![app.localizedName isEqualToString:frontName]) other = app;
        }
        CHECK(other != nil);
        void (^activate)(void) = ^{
            [center postNotificationName:NSWorkspaceDidActivateApplicationNotification
                                  object:[NSWorkspace sharedWorkspace]
                                userInfo:other ? @{ NSWorkspaceApplicationKey: other } : @{}];
        };
        int32_t before = heme_mac_clipboard_source_name(source, sizeof(source));
        NSString *first = before > 0 ? [[NSString alloc] initWithBytes:source length:(NSUInteger)before encoding:NSUTF8StringEncoding] : nil;
        CHECK(write_text_name(name, @"copied, then switched") == 1);
        activate();
        CHECK(take_byte(rd));
        int32_t after = heme_mac_clipboard_source_name(source, sizeof(source));
        NSString *second = after > 0 ? [[NSString alloc] initWithBytes:source length:(NSUInteger)after encoding:NSUTF8StringEncoding] : nil;
        CHECK(first == second || [first isEqualToString:second]);
        CHECK(write_text_name(name, @"copied in the second app") == 1);
        activate();
        CHECK(take_byte(rd));
        after = heme_mac_clipboard_source_name(source, sizeof(source));
        CHECK(after > 0 && [other.localizedName isEqualToString:[[NSString alloc] initWithBytes:source length:(NSUInteger)after encoding:NSUTF8StringEncoding]]);

        // A copy made during secure entry is dropped even when secure entry ends before the next check.
        heme_mac_clipboard_test_override_secure(1);
        activate();
        CHECK(write_text_name(name, @"secret") == 1);
        heme_mac_clipboard_test_override_secure(0);
        activate();
        CHECK(!readable(rd));
        heme_mac_clipboard_watch_stop(watch);
        CHECK(write_text_name(name, @"after stopping") == 1);
        activate();
        run_main_loop(0.3);
        CHECK(!readable(rd));
        heme_mac_pipe_close(rd);
        heme_mac_pipe_close(wr);
        [pb releaseGlobally];

        // Pasting must not post for an invalid or non-frontmost target.
        CHECK(heme_mac_paste_if_frontmost(0, 0u) == 0);
        CHECK(heme_mac_paste_if_frontmost(-5, 10u) == 0);
        int32_t trusted = heme_mac_accessibility_trusted();
        CHECK(trusted == 0 || trusted == 1);
    }
}

static void test_exclude_from_backup(void) {
    @autoreleasepool {
        NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [NSString stringWithFormat:@"heme-clip-test-%d", (int)getpid()]];
        NSFileManager *fm = [NSFileManager defaultManager];
        [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        const char *p = [dir UTF8String];
        CHECK(heme_mac_exclude_from_backup((const uint8_t *)p, strlen(p)) == 1);
        NSURL *url = [NSURL fileURLWithPath:dir];
        NSNumber *excluded = nil;
        [url getResourceValue:&excluded forKey:NSURLIsExcludedFromBackupKey error:nil];
        CHECK([excluded boolValue]);
        [fm removeItemAtPath:dir error:nil];
    }
}

static void test_secure_input_is_skipped(void) {
    @autoreleasepool {
        heme_mac_clipboard_test_override_secure(0);
        NSPasteboard *pb = [NSPasteboard pasteboardWithUniqueName];
        NSString *name = pb.name;
        CHECK(write_text_name(name, @"while secure") == 1);
        uint64_t probed = probe_name(name);
        CHECK((probed & 0xffu) == HEME_CLIP_SKIP_NONE);
        heme_mac_clipboard_test_override_secure(1);
        uint64_t secure_probe = probe_name(name);
        CHECK((secure_probe & 0xffu) == HEME_CLIP_SKIP_SECURE);
        uint8_t buf[256];
        uint64_t ret = capture_text_name(name, buf, sizeof(buf));
        CHECK(packed_status(ret) == HEME_CLIP_SKIP_SECURE);
        heme_mac_clipboard_test_override_secure(0);
        [pb releaseGlobally];
    }
}

int main(void) {
    @autoreleasepool {
        heme_mac_clipboard_test_override_secure(0);
        test_text_round_trip();
        test_image_round_trip();
        test_files_round_trip();
        test_text_with_a_picture_of_itself_is_text();
        test_private_types_are_not_read();
        test_secure_input_is_skipped();
        test_watch_timer_and_paste_guards();
        test_exclude_from_backup();
    }
    if (failures != 0) {
        fprintf(stderr, "native clipboard tests failed: %d\n", failures);
        return 1;
    }
    printf("native clipboard tests passed\n");
    return 0;
}

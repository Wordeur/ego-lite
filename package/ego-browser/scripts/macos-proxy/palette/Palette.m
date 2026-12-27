#import <Carbon/Carbon.h>
#import <WebKit/WebKit.h>
#import "Browser.h"
#import "Thumbnail.h"

static NSString *const previewPref = @"ShowPreview";
static NSString *const capturePref = @"RememberWindowThumbnails";
static NSUserDefaults *settings(void) { return NSUserDefaults.standardUserDefaults; }

@interface PalettePanel : NSPanel
@end

@implementation PalettePanel
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)performKeyEquivalent:(NSEvent *)event {
    // A nonactivating panel has no application menu to route editing commands.
    if ((event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask) == NSEventModifierFlagCommand) {
        NSString *action = @{@"v":@"paste:", @"c":@"copy:", @"a":@"selectAll:", @"x":@"cut:"}
                            [event.charactersIgnoringModifiers];
        if (action) return [self.firstResponder tryToPerform:NSSelectorFromString(action) with:self];
    }
    return [super performKeyEquivalent:event];
}
@end

@interface Palette : NSObject <NSApplicationDelegate,NSWindowDelegate,WKScriptMessageHandler,WKNavigationDelegate>
- (void)toggle;
@end

static OSStatus hotkey(EventHandlerCallRef handler, EventRef event, void *target) {
    (void)handler;
    EventHotKeyID pressed;
    if (GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, NULL,
                          sizeof(pressed), NULL, &pressed) != noErr || pressed.signature != 'EgPl')
        return eventNotHandledErr;
    [(__bridge Palette *)target toggle];
    return noErr;
}

@implementation Palette {
    NSRunningApplication *_target;
    Browser *_browser;
    EventHotKeyRef _shortcut;
    PalettePanel *_panel;
    WKWebView *_web;
    NSRect _anchor;
    CGWindowID _windowID;
    NSArray *_tabs;
    NSCache *_images;
    BOOL _loaded, _warned;
}

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    pid_t pid = [NSProcessInfo.processInfo.arguments.lastObject intValue];
    _target = pid > 0 ? [NSRunningApplication runningApplicationWithProcessIdentifier:pid] : nil;
    if (![_target.bundleIdentifier isEqual:@"com.citrolabs.ego.lite"]) {
        [NSApp terminate:nil];
        return;
    }
    _browser = [[Browser alloc] initWithPID:pid];
    _images = [NSCache new];
    _images.countLimit = 24;
    _panel = [[PalettePanel alloc] initWithContentRect:NSMakeRect(0,0,610,320)
        styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
        backing:NSBackingStoreBuffered defer:NO];
    _panel.delegate = self;
    _panel.opaque = NO;
    _panel.backgroundColor = NSColor.clearColor;
    _panel.hasShadow = YES;
    _panel.level = NSFloatingWindowLevel;
    _panel.hidesOnDeactivate = NO;
    _panel.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace | NSWindowCollectionBehaviorFullScreenAuxiliary;
    _panel.releasedWhenClosed = NO;
    WKWebViewConfiguration *config = [WKWebViewConfiguration new];
    config.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
    [config.userContentController addScriptMessageHandler:self name:@"palette"];
    _web = [[WKWebView alloc] initWithFrame:_panel.contentView.bounds configuration:config];
    _web.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _web.navigationDelegate = self;
    _panel.contentView.wantsLayer = YES;
    _panel.contentView.layer.cornerRadius = 21;
    _panel.contentView.layer.masksToBounds = YES;
    _panel.contentView.layer.borderWidth = 1;
    _panel.contentView.layer.borderColor = [NSColor colorWithWhite:0.6 alpha:0.3].CGColor;
    [_panel.contentView addSubview:_web];
    NSURL *file = [NSBundle.mainBundle URLForResource:@"index" withExtension:@"html"];
    [_web loadFileURL:file allowingReadAccessToURL:file.URLByDeletingLastPathComponent];
    EventTypeSpec event = {kEventClassKeyboard,kEventHotKeyPressed};
    InstallApplicationEventHandler(hotkey, 1, &event, (__bridge void *)self, NULL);
    NSNotificationCenter *center = NSWorkspace.sharedWorkspace.notificationCenter;
    for (NSString *name in @[NSWorkspaceDidActivateApplicationNotification, NSWorkspaceDidTerminateApplicationNotification])
        [center addObserver:self selector:@selector(updateShortcut:) name:name object:nil];
    [NSDistributedNotificationCenter.defaultCenter addObserver:self selector:@selector(stop:)
        name:@"fr.wordeur.ego-palette.stop" object:nil];
}

- (void)stop:(NSNotification *)note {
    if (_shortcut) UnregisterEventHotKey(_shortcut);
    _shortcut = NULL;
    [NSApp terminate:nil];
}

- (BOOL)isTargetActive {
    return !_target.terminated && NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier == _target.processIdentifier;
}

// No keyboard event monitor. Register just Command-T, only while the named instance has focus.
- (void)updateShortcut:(NSNotification *)note {
    if (_target.terminated) { [self stop:nil]; return; }
    if (!_loaded || !self.isTargetActive) {
        if (_shortcut) UnregisterEventHotKey(_shortcut);
        _shortcut = NULL;
        [self dismiss];
    } else if (!_shortcut) {
        EventHotKeyID key = {'EgPl',1};
        if (RegisterEventHotKey(kVK_ANSI_T, cmdKey, key, GetApplicationEventTarget(), 0, &_shortcut) != noErr && !_warned) {
            _warned = YES;
            NSAlert *alert = [NSAlert new];
            alert.messageText = @"Le raccourci ⌘T est déjà utilisé par une autre application.";
            [alert runModal];
        }
    }
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    _loaded = YES;
    [self updateShortcut:nil];
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
    _loaded = NO;
    [self updateShortcut:nil];
    [webView reload];
}

- (void)send:(NSString *)script arguments:(NSDictionary *)arguments {
    [_web callAsyncJavaScript:script arguments:arguments inFrame:nil inContentWorld:WKContentWorld.pageWorld
        completionHandler:nil];
}

- (void)fail:(NSString *)message {
    [self send:@"window.palette.error(message)" arguments:@{@"message":message}];
}

- (void)windowDidResignKey:(NSNotification *)note { [self dismiss]; }

- (void)dismiss {
    if (!_tabs) return;
    _tabs = nil;
    if (!_panel.visible) return;
    [_panel orderOut:nil];
    [self send:@"window.palette.clear()" arguments:@{}];
}

- (void)locateWindow {
    _anchor = NSScreen.mainScreen.visibleFrame;
    _windowID = 0;
    NSArray *windows = CFBridgingRelease(CGWindowListCopyWindowInfo(
        kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
    for (NSDictionary *window in windows) {
        if ([window[(id)kCGWindowOwnerPID] intValue] != _target.processIdentifier ||
            [window[(id)kCGWindowLayer] intValue] != 0) continue;
        CGRect frame;
        if (!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)window[(id)kCGWindowBounds], &frame)
            || frame.size.width < 250 || frame.size.height < 160) continue;
        frame.origin.y = NSMaxY(NSScreen.screens.firstObject.frame) - NSMaxY(frame);
        _anchor = frame;
        _windowID = [window[(id)kCGWindowNumber] unsignedIntValue];
        break;
    }
}

- (void)resize:(NSSize)size {
    NSRect screen = NSScreen.mainScreen.visibleFrame;
    for (NSScreen *s in NSScreen.screens) {
        if (NSPointInRect(NSMakePoint(NSMidX(_anchor), NSMidY(_anchor)), s.frame)) screen = s.visibleFrame;
    }
    CGFloat width = MIN(size.width, NSWidth(screen)-16);
    CGFloat height = MIN(size.height, NSHeight(screen)-16);
    CGFloat x = MAX(NSMinX(screen)+8, MIN(NSMaxX(screen)-width-8, NSMidX(_anchor)-width/2));
    CGFloat y = MAX(NSMinY(screen)+8, MIN(NSMaxY(screen)-height-8, NSMidY(_anchor)-height/2));
    [_panel setFrame:NSMakeRect(round(x), round(y), width, height) display:YES];
}

static NSArray *cacheKey(NSDictionary *tab) {
    return @[tab[@"window"],tab[@"tab"],tab[@"url"]];
}

- (void)rememberFrontTab {
    NSDictionary *front = _browser.frontTab;
    if (!front || ![settings() boolForKey:capturePref] || ![settings() boolForKey:previewPref]) return;
    CaptureWindow(_target.processIdentifier, _windowID, ^(NSString *image) {
        if (![settings() boolForKey:capturePref] || self->_browser.frontTab != front || !self->_tabs) return;
        [self->_images setObject:image forKey:cacheKey(front)];
        [self send:@"window.palette.image(key,image)" arguments:@{@"key":front[@"key"],@"image":image}];
    });
}

- (void)toggle {
    if (_panel.visible) { [self dismiss]; return; }
    if (!self.isTargetActive || !_loaded) return;
    [self locateWindow];
    _tabs = [_browser readTabs] ?: @[];
    if (!self.isTargetActive) return;
    BOOL preview = [settings() boolForKey:previewPref];
    BOOL capture = preview && [settings() boolForKey:capturePref];
    BOOL available = NO;
    if (@available(macOS 14.0, *)) available = YES;
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *tab in _tabs) {
        NSString *image = capture ? [_images objectForKey:cacheKey(tab)] : nil;
        NSMutableDictionary *row = [tab mutableCopy];
        if (image) row[@"image"] = image;
        [rows addObject:row];
    }
    [self resize:NSMakeSize(preview ? 720 : 610, 320)];
    [_panel makeKeyAndOrderFront:nil];
    [_panel makeFirstResponder:_web];
    NSDictionary *state = @{@"tabs":rows, @"preview":@(preview), @"capture":@(capture),
        @"canCapture":@(available), @"error":_browser.failure ?: @""};
    [self send:@"window.palette.open(state)" arguments:@{@"state":state}];
    if (capture) [self rememberFrontTab];
}

- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
    if (!_panel.visible || !message.frameInfo.mainFrame || ![message.body isKindOfClass:NSDictionary.class]) return;
    NSDictionary *body = message.body;
    NSString *action = body[@"action"];
    if ([action isEqual:@"resize"]) {
        [self resize:NSMakeSize([body[@"width"] doubleValue], [body[@"height"] doubleValue])];
    } else if ([action isEqual:@"cancel"]) {
        [self dismiss];
    } else if ([action isEqual:@"settings"]) {
        BOOL preview = [body[@"preview"] boolValue];
        BOOL capture = preview && [body[@"capture"] boolValue];
        [settings() setBool:preview forKey:previewPref];
        if (capture && !CGPreflightScreenCaptureAccess()) {
            capture = CGRequestScreenCaptureAccess();
            if (!capture) [self send:@"window.palette.captureDenied()" arguments:@{}];
        }
        [settings() setBool:capture forKey:capturePref];
        if (capture) [self rememberFrontTab];
        else [_images removeAllObjects];
    } else if (self.isTargetActive && _tabs) {
        BOOL ok = NO;
        if ([action isEqual:@"activate"] && [body[@"key"] isKindOfClass:NSNumber.class]) {
            NSUInteger index = [body[@"key"] unsignedIntegerValue];
            if (index < _tabs.count) ok = [_browser activate:_tabs[index]];
        } else if ([action isEqual:@"search"] && [body[@"query"] isKindOfClass:NSString.class]) {
            ok = [_browser openSearch:body[@"query"]];
        }
        if (ok) [self dismiss];
        else [self fail:@"Onglet ou fenêtre inaccessible. Rouvre la palette pour actualiser les résultats."];
    }
}
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc == 2 && !strcmp(argv[1], "--stop")) {
            [NSDistributedNotificationCenter.defaultCenter postNotificationName:@"fr.wordeur.ego-palette.stop"
                object:nil userInfo:nil deliverImmediately:YES];
            return 0;
        }
        NSApplication *app = NSApplication.sharedApplication;
        Palette *palette = [Palette new];
        app.delegate = palette;
        [app run];
    }
    return 0;
}

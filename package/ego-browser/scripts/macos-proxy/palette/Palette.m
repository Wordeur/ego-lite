#import <Carbon/Carbon.h>
#import <WebKit/WebKit.h>
#import "Browser.h"
#import "SpaceSwitch.h"
#import "Thumbnail.h"

static NSString *const visionPref = @"FindSpaceVisually";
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
    NSArray *_tabs, *_lastObservation;
    NSTimer *_historyTimer;
    NSTask *_inventory;
    NSArray *_spaces;
    NSNumber *_spaceRequest;
    NSUInteger _switchID;
    BOOL _switching;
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
    [self cancelSwitch];
    [self cancelInventory];
    [_historyTimer invalidate];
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
        [self cancelSwitch];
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
    _lastObservation = nil;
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
    [self cancelInventory];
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

// The scripting dictionary has no tab-closed notification. Only sample
// while this browser is frontmost, after the first successful palette use.
// Never refresh the original window or action keys under a visible panel.
- (void)observeChanges:(NSTimer *)timer {
    if (_switching || !_loaded || _panel.visible || _tabs || !self.isTargetActive || _browser.failure) return;
    NSArray *tabs = [_browser readTabsForHistory:YES];
    if (!_browser.trackable || !tabs.count || [_lastObservation isEqual:tabs]) return;
    _lastObservation = tabs;
    [self send:@"window.palette.observe(tabs)" arguments:@{@"tabs":tabs}];
}

- (void)toggle {
    [self cancelSwitch];
    if (_panel.visible) { [self dismiss]; return; }
    if (!self.isTargetActive || !_loaded) return;
    [self locateWindow];
    _tabs = [_browser readTabsForHistory:NO] ?: @[];
    if (!self.isTargetActive) return;
    if (_browser.trackable) {
        _lastObservation = _tabs;
        if (!_historyTimer) {
            _historyTimer = [NSTimer scheduledTimerWithTimeInterval:4.0 target:self
                selector:@selector(observeChanges:) userInfo:nil repeats:YES];
            _historyTimer.tolerance = 0.5;
        }
    }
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
        @"visual":@([settings() boolForKey:visionPref]), @"canCapture":@(available), @"trackable":@(_browser.trackable),
        @"canListSpaces":@(_browser.canListSpaces), @"error":_browser.failure ?: @"",
        @"accessIssue":SpaceAccessIssue() ?: @""};
    [self send:@"window.palette.open(state)" arguments:@{@"state":state}];
    if (capture) [self rememberFrontTab];
}

// AppleScript enumerates windows, not the Spaces hosted inside one window.
// Query only the named browser, on demand, and discard late replies.
- (void)cancelInventory {
    _spaces = nil;
    _spaceRequest = nil;
    NSTask *task = _inventory;
    _inventory = nil;
    if (task.running) [task terminate];
}

- (void)completeInventory:(NSNumber *)request spaces:(NSArray *)spaces {
    _spaces = spaces;
    _spaceRequest = request;
    [self send:@"window.palette.spaces(request,spaces)"
      arguments:@{@"request":request, @"spaces":spaces ?: NSNull.null}];
}

- (void)loadSpaces:(NSNumber *)request {
    [self cancelInventory];
    if (!_browser.canListSpaces || _target.terminated) {
        [self completeInventory:request spaces:nil];
        return;
    }
    NSString *path = [NSBundle.mainBundle pathForResource:@"spaces" ofType:@"mjs"];
    NSFileHandle *script = path ? [NSFileHandle fileHandleForReadingAtPath:path] : nil;
    NSURL *cli = [_target.bundleURL URLByAppendingPathComponent:
        @"Contents/Frameworks/ego Framework.framework/Versions/Current/Helpers/ego-browser"];
    if (!script || !cli) {
        [self completeInventory:request spaces:nil];
        return;
    }
    NSTask *task = [NSTask new];
    task.executableURL = cli;
    NSString *sdk = [NSHomeDirectory() stringByAppendingPathComponent:@".local/share/ego-proxy/sdk/index.js"];
    task.arguments = @[@"--ego-server-name=wordeur-proxy", @"nodejs", @"--sdk-path", sdk];
    NSPipe *pipe = [NSPipe pipe];
    task.standardInput = script;
    task.standardOutput = pipe;
    task.standardError = NSFileHandle.fileHandleWithNullDevice;
    if (![task launchAndReturnError:NULL]) {
        [self completeInventory:request spaces:nil];
        return;
    }
    _inventory = task;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSData *bytes = [pipe.fileHandleForReading readDataToEndOfFileAndReturnError:NULL];
        NSString *output = bytes ? [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding] : nil;
        NSString *prefix = @"EGO_PALETTE_SPACES=";
        NSArray *spaces = nil;
        for (NSString *line in [output componentsSeparatedByString:@"\n"]) {
            if (![line hasPrefix:prefix]) continue;
            NSData *json = [[line substringFromIndex:prefix.length] dataUsingEncoding:NSUTF8StringEncoding];
            id result = [NSJSONSerialization JSONObjectWithData:json options:0 error:NULL];
            if ([result isKindOfClass:NSArray.class]) spaces = result;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self->_inventory != task) return;
            self->_inventory = nil;
            [self completeInventory:request spaces:spaces];
        });
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 6 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (self->_inventory != task) return;
        [self cancelInventory];
        [self completeInventory:request spaces:nil];
    });
}

// Only store the outcome. Never persist URLs, names or tab identities.
static void switchStatus(NSString *status) {
    [settings() setObject:status forKey:@"LastSpaceSwitch"];
}

- (void)cancelSwitch {
    if (_switching) switchStatus(@"cancelled");
    _switching = NO;
    ++_switchID;
}

- (void)reveal:(NSDictionary *)body {
    if (!_browser.canListSpaces || ![_spaceRequest isEqual:body[@"request"]] ||
        ![body[@"item"] isKindOfClass:NSNumber.class]) {
        [self fail:@"Actualise la liste des Spaces."];
        return;
    }
    NSDictionary *space = nil;
    NSMutableSet *names = [NSMutableSet set];
    for (NSDictionary *entry in _spaces) {
        if ([entry[@"id"] isEqual:body[@"spaceID"]]) space = entry;
        if (![entry[@"manual"] boolValue]) [names addObject:entry[@"name"]];
    }
    NSArray *items = space[@"items"];
    NSUInteger index = [body[@"item"] unsignedIntegerValue];
    if (index >= items.count) { [self fail:@"Actualise la liste des Spaces."]; return; }
    NSDictionary *item = items[index];
    NSString *url = item[@"url"], *title = item[@"title"];
    NSString *name = space[@"name"];
    BOOL manual = [space[@"manual"] boolValue];
    // Title-only entries in a manual switch need corroboration. Duplicate
    // names or repeated targets must not silently resolve to another profile.
    NSUInteger occurrences = 0;
    for (NSDictionary *entry in _spaces) {
        for (NSDictionary *other in entry[@"items"]) {
            if ([other[@"title"] isEqual:title] &&
                (!url.length || ![other[@"url"] length] || [other[@"url"] isEqual:url])) ++occurrences;
        }
    }
    // Take a fresh baseline in case the agent changed tabs while the
    // palette was open. A new tab in the same Space isn't a Space switch.
    NSArray *previous = [_browser readTabsForHistory:NO];
    if (!_browser.trackable || !_browser.frontTab || !self.isTargetActive) {
        [self fail:@"La fenêtre a changé. Rouvre la palette."];
        return;
    }
    NSMutableSet *oldTabIDs = [NSMutableSet set];
    for (NSDictionary *tab in previous)
        if ([tab[@"group"] integerValue] == 0) [oldTabIDs addObject:tab[@"tab"]];
    NSString *issue = SpaceAccessIssue();
    if (issue) {
        switchStatus(issue);
        [self send:@"window.palette.accessBlocked(issue)" arguments:@{@"issue":issue}];
        return;
    }
    [self dismiss];
    NSUInteger token = ++_switchID;
    _switching = YES;
    switchStatus(@"opening-overview");
    NSTimeInterval start = NSProcessInfo.processInfo.systemUptime;
    BOOL (^current)(void) = ^BOOL{
        return self->_switchID == token && self->_switching && self.isTargetActive && !self->_panel.visible;
    };
    __block NSString *outcome = @"overview-timeout";
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 12 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (!current()) return;
        self->_switching = NO;
        switchStatus(outcome);
    });
    BOOL visual = [settings() boolForKey:visionPref];
    ShowSpaceOverview(_target.processIdentifier, _windowID, manual ? @"" : name, names, visual, current,
                      ^(NSString *status) {
        if (!current()) return;
        BOOL pressed = [status isEqual:@"card-pressed"] || [status isEqual:@"card-clicked"];
        outcome = pressed ? @"no-confirmed-switch" : status;
        switchStatus(status);
        [NSTimer scheduledTimerWithTimeInterval:0.35 repeats:YES block:^(NSTimer *timer) {
            if (!current() || NSProcessInfo.processInfo.systemUptime - start > 12) {
                [timer invalidate];
                return;
            }
            NSArray *snapshot = [self->_browser readTabsForHistory:NO];
            if (!self->_browser.trackable || !current()) return;
            NSDictionary *match = nil;
            BOOL changed = YES, ambiguous = NO;
            for (NSDictionary *tab in snapshot) {
                if ([tab[@"group"] integerValue] != 0) continue;
                if ([oldTabIDs containsObject:tab[@"tab"]]) { changed = NO; break; }
                if (![tab[@"title"] isEqual:title] || (url.length && ![tab[@"url"] isEqual:url])) continue;
                if (match) ambiguous = YES;
                match = tab;
            }
            if (!changed || !self->_browser.frontTab) return;
            // The browser may publish a transitional window before all its tabs.
            if (!match) { outcome = @"tab-not-found"; return; }
            [timer invalidate];
            self->_switching = NO;
            if (ambiguous || occurrences != 1) {
                switchStatus(@"ambiguous");
                return;
            }
            // Only choose a tab from the newly frontmost window. Resolve its
            // AppleScript ID again and verify the actual selection afterwards.
            if (!self.isTargetActive || ![self->_browser activate:match]) {
                switchStatus(@"activation-failed");
                return;
            }
            [self->_browser readTabsForHistory:NO];
            NSDictionary *front = self->_browser.frontTab;
            BOOL verified = [front[@"window"] isEqual:match[@"window"]] && [front[@"tab"] isEqual:match[@"tab"]];
            switchStatus(verified ? (pressed ? @"automatic" : @"assisted") : @"unconfirmed");
        }];
    });
}

- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
    if (!_panel.visible || !message.frameInfo.mainFrame || ![message.body isKindOfClass:NSDictionary.class]) return;
    NSDictionary *body = message.body;
    NSString *action = body[@"action"];
    if ([action isEqual:@"resize"]) {
        [self resize:NSMakeSize([body[@"width"] doubleValue], [body[@"height"] doubleValue])];
    } else if ([action isEqual:@"listSpaces"] && [body[@"request"] isKindOfClass:NSNumber.class]) {
        [self loadSpaces:body[@"request"]];
    } else if ([action isEqual:@"cancelSpaces"]) {
        [self cancelInventory];
    } else if ([action isEqual:@"cancel"]) {
        [self dismiss];
    } else if ([action isEqual:@"openAccessibility"]) {
        NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"];
        if (![NSWorkspace.sharedWorkspace openURL:url])
            [self fail:@"Ouvre Réglages Système → Confidentialité et sécurité → Accessibilité."];
    } else if ([action isEqual:@"showPalette"]) {
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[NSBundle.mainBundle.bundleURL]];
    } else if ([action isEqual:@"visual"]) {
        BOOL enabled = [body[@"enabled"] boolValue];
        if (enabled && !CGPreflightScreenCaptureAccess()) {
            enabled = CGRequestScreenCaptureAccess();
            if (!enabled) [self send:@"window.palette.visualDenied()" arguments:@{}];
        }
        [settings() setBool:enabled forKey:visionPref];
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
    } else if ([action isEqual:@"reveal"] && self.isTargetActive && _tabs) {
        [self reveal:body];
    } else if (self.isTargetActive && _tabs) {
        BOOL ok = NO;
        if ([action isEqual:@"activate"] && [body[@"key"] isKindOfClass:NSNumber.class]) {
            NSUInteger index = [body[@"key"] unsignedIntegerValue];
            if (index < _tabs.count) ok = [_browser activate:_tabs[index]];
        } else if ([action isEqual:@"navigate"] && [body[@"url"] isKindOfClass:NSString.class]) {
            ok = [_browser openAddress:body[@"url"] inWindow:nil];
        } else if ([action isEqual:@"reopen"] && [body[@"url"] isKindOfClass:NSString.class] &&
                   [body[@"window"] isKindOfClass:NSString.class]) {
            ok = [_browser openAddress:body[@"url"] inWindow:body[@"window"]];
        } else if ([action isEqual:@"search"] && [body[@"query"] isKindOfClass:NSString.class]) {
            ok = [_browser openSearch:body[@"query"]];
        }
        if (ok) {
            [self dismiss];
            if (![action isEqual:@"activate"]) [self observeChanges:nil];
        } else {
            [self fail:@"Onglet ou fenêtre inaccessible. Rouvre la palette pour actualiser les résultats."];
        }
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
        // NSApplication.delegate is weak. Keep it alive until the run loop exits.
        NS_VALID_UNTIL_END_OF_SCOPE Palette *palette = [Palette new];
        app.delegate = palette;
        [app run];
    }
    return 0;
}

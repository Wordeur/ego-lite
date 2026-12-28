#import "SpaceSwitch.h"
#import "SpaceVision.h"
#import <ApplicationServices/ApplicationServices.h>
#import <Carbon/Carbon.h>

NSString *SpaceAccessIssue(void) {
    // System Settings may still list a different, previously installed build.
    // Always check this process, without prompting or caching a grant.
    if (!AXIsProcessTrusted()) return @"accessibility-required";
    if (!CGPreflightPostEventAccess()) return @"event-access-required";
    return nil;
}

static id attribute(AXUIElementRef element, CFStringRef key) {
    CFTypeRef value = NULL;
    if (AXUIElementCopyAttributeValue(element, key, &value) != kAXErrorSuccess) return nil;
    return CFBridgingRelease(value);
}

static BOOL pressable(AXUIElementRef element) {
    CFArrayRef names = NULL;
    if (AXUIElementCopyActionNames(element, &names) != kAXErrorSuccess) return NO;
    return [CFBridgingRelease(names) containsObject:(__bridge NSString *)kAXPressAction];
}

// A card must have room for the preview. Exclude small buttons next to
// a Space (e.g. Close) even if their accessible text includes the name.
static BOOL isCard(AXUIElementRef node) {
    id raw = attribute(node, kAXSizeAttribute);
    CGSize size = CGSizeZero;
    return raw && CFGetTypeID((__bridge CFTypeRef)raw) == AXValueGetTypeID() &&
           AXValueGetValue((__bridge AXValueRef)raw, kAXValueTypeCGSize, &size) &&
           size.width >= 90 && size.height >= 54 && pressable(node);
}

// Temporary companion implementation until ego provides revealTab(spaceId, tabId).
// Only inspect the browser's own controls. In particular, page content cannot
// provide a matching control. Ignore tabs, text inputs, menus and modal sheets.
static NSDictionary *cards(pid_t pid, NSSet *names) {
    AXUIElementRef app = AXUIElementCreateApplication(pid);
    AXUIElementSetMessagingTimeout(app, 0.25);
    id window = attribute(app, kAXFocusedWindowAttribute);
    CFRelease(app);
    if (!window) return nil;
    NSMutableArray *queue = [NSMutableArray arrayWithObject:window];
    NSMutableDictionary *found = [NSMutableDictionary dictionary];
    NSSet *skip = [NSSet setWithArray:@[@"AXWebArea", @"AXTextField", @"AXTextArea", @"AXToolbar",
        @"AXTabGroup", @"AXRadioButton", @"AXSheet", @"AXMenu", @"AXMenuBar", @"AXLink"]];
    for (NSUInteger i = 0; i < queue.count; i++) {
        if (queue.count > 900) return nil;
        AXUIElementRef node = (__bridge AXUIElementRef)queue[i];
        NSString *role = attribute(node, kAXRoleAttribute);
        if (!role || [skip containsObject:role]) continue;
        BOOL label = [role isEqual:@"AXStaticText"];
        if (label || [role isEqual:@"AXButton"] || [role isEqual:@"AXGroup"] ||
            [role isEqual:@"AXRow"] || [role isEqual:@"AXCell"]) {
            for (NSString *key in @[@"AXTitle", @"AXDescription", @"AXValue"]) {
                id text = attribute(node, (__bridge CFStringRef)key);
                if (![text isKindOfClass:NSString.class] || ![names containsObject:text]) continue;
                id candidate = queue[i];
                for (int depth = 0; candidate && depth < 3; depth++) {
                    AXUIElementRef view = (__bridge AXUIElementRef)candidate;
                    if ((!label || depth > 0) && isCard(view)) break;
                    candidate = attribute(view, kAXParentAttribute);
                    if (!candidate) break;
                    id parentRole = attribute((__bridge AXUIElementRef)candidate, kAXRoleAttribute);
                    if (![@[@"AXButton", @"AXGroup", @"AXRow", @"AXCell"] containsObject:parentRole])
                        candidate = nil;
                }
                if (!candidate || !isCard((__bridge AXUIElementRef)candidate)) continue;
                if (!found[text]) found[text] = [NSMutableSet set];
                [found[text] addObject:candidate];
            }
        }
        NSArray *children = attribute(node, kAXChildrenAttribute);
        if (children.count) [queue addObjectsFromArray:children];
    }
    return found;
}

void ShowSpaceOverview(pid_t pid, CGWindowID windowID, NSString *name, NSSet<NSString *> *names,
                       BOOL visual, BOOL (^current)(void), void (^completion)(NSString *)) {
    // When the user explicitly opts in, use the rendered captions instead of
    // AXPress. The native overview may not expose actionable card controls.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary *before = visual ? nil : cards(pid, names);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!current()) return;
            CGEventRef down = CGEventCreateKeyboardEvent(NULL, kVK_ANSI_S, true);
            CGEventRef up = CGEventCreateKeyboardEvent(NULL, kVK_ANSI_S, false);
            BOOL sent = down && up;
            if (sent) {
                CGEventSetFlags(down, kCGEventFlagMaskAlternate);
                CGEventSetFlags(up, kCGEventFlagMaskAlternate);
                CGEventPostToPid(pid, down);
                CGEventPostToPid(pid, up);
            }
            if (down) CFRelease(down);
            if (up) CFRelease(up);
            if (!sent) { completion(@"shortcut-failed"); return; }
            if (!name.length) { completion(@"manual-name"); return; }
            NSTimeInterval opened = NSProcessInfo.processInfo.systemUptime;
            // Do not click after the user has already acted in the overview.
            BOOL (^pending)(void) = ^BOOL{
                if (!current()) return NO;
                NSTimeInterval age = NSProcessInfo.processInfo.systemUptime - opened;
                CGEventSourceStateID state = kCGEventSourceStateCombinedSessionState;
                if (age > 8 || CGEventSourceSecondsSinceLastEventType(state, kCGEventLeftMouseDown) < age ||
                    CGEventSourceSecondsSinceLastEventType(state, kCGEventRightMouseDown) < age ||
                    CGEventSourceSecondsSinceLastEventType(state, kCGEventScrollWheel) < age ||
                    CGEventSourceSecondsSinceLastEventType(state, kCGEventKeyDown) < age - 0.1) {
                    completion(@"choose-space");
                    return NO;
                }
                return YES;
            };
            if (visual) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 650 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                    if (pending()) FindSpacePreview(pid, windowID, name, pending, completion);
                });
                return;
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 650 * NSEC_PER_MSEC),
                           dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                NSDictionary *after = cards(pid, names);
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!pending()) return;
                    // Require two distinct known Space controls to identify the overview.
                    NSMutableSet *controls = [NSMutableSet set];
                    for (NSString *key in after) {
                        if (![before[key] count] && [after[key] count] == 1)
                            [controls unionSet:after[key]];
                    }
                    NSSet *matches = after[name];
                    BOOL unique = before && name.length && controls.count >= 2 &&
                                  ![before[name] count] && matches.count == 1;
                    for (NSString *key in after) {
                        if (![key isEqual:name] && [matches intersectsSet:after[key]]) unique = NO;
                    }
                    AXUIElementRef card = (__bridge AXUIElementRef)matches.anyObject;
                    BOOL pressed = unique && AXUIElementPerformAction(card, kAXPressAction) == kAXErrorSuccess;
                    completion(pressed ? @"card-pressed" : @"choose-space");
                });
            });
        });
    });
}

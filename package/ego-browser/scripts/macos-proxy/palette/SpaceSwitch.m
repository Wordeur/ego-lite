#import "SpaceSwitch.h"
#import <ApplicationServices/ApplicationServices.h>
#import <Carbon/Carbon.h>

BOOL SpaceAccessGranted(void) {
    NSDictionary *options = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt:@YES};
    return AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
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

void ShowSpaceOverview(pid_t pid, NSString *name, NSSet<NSString *> *names,
                       BOOL (^current)(void), void (^completion)(BOOL)) {
    // Limit discovery to the foreground instance and to newly visible controls.
    // Avoid clicking by position or blindly cycling through proxy profiles.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary *before = cards(pid, names);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!current()) return;
            CGEventRef down = CGEventCreateKeyboardEvent(NULL, kVK_ANSI_S, true);
            CGEventRef up = CGEventCreateKeyboardEvent(NULL, kVK_ANSI_S, false);
            if (down && up) {
                CGEventSetFlags(down, kCGEventFlagMaskAlternate);
                CGEventSetFlags(up, kCGEventFlagMaskAlternate);
                CGEventPostToPid(pid, down);
                CGEventPostToPid(pid, up);
            }
            if (down) CFRelease(down);
            if (up) CFRelease(up);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 450 * NSEC_PER_MSEC),
                           dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                NSDictionary *after = cards(pid, names);
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!current()) return;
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
                    completion(unique && AXUIElementPerformAction(card, kAXPressAction) == kAXErrorSuccess);
                });
            });
        });
    });
}

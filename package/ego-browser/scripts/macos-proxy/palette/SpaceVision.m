#import "SpaceVision.h"
#import "SpaceLayout.h"
#import <ApplicationServices/ApplicationServices.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <Vision/Vision.h>

// Only the original, frontmost regular window of the named instance.
static BOOL sameWindow(pid_t pid, CGWindowID windowID, CGRect frame) {
    NSArray *windows = CFBridgingRelease(CGWindowListCopyWindowInfo(
        kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
    for (NSDictionary *window in windows) {
        if ([window[(id)kCGWindowOwnerPID] intValue] != pid ||
            [window[(id)kCGWindowLayer] intValue] != 0) continue;
        CGRect bounds;
        if (!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)window[(id)kCGWindowBounds],
                                                    &bounds)) return NO;
        if (bounds.size.width < 250 || bounds.size.height < 160) continue;
        return [window[(id)kCGWindowNumber] unsignedIntValue] == windowID && CGRectEqualToRect(frame, bounds);
    }
    return NO;
}

// Reject web content, tabs, menus and modal UI even if they mimic the overview.
static BOOL browserSurface(pid_t pid, CGPoint point) {
    AXUIElementRef system = AXUIElementCreateSystemWide();
    AXUIElementRef hit = NULL;
    AXUIElementCopyElementAtPosition(system, point.x, point.y, &hit);
    CFRelease(system);
    id node = CFBridgingRelease(hit);
    for (int i = 0; node && i < 32; ++i) {
        AXUIElementRef view = (__bridge AXUIElementRef)node;
        pid_t owner = 0;
        if (AXUIElementGetPid(view, &owner) != kAXErrorSuccess || owner != pid) return NO;
        CFTypeRef value = NULL;
        if (AXUIElementCopyAttributeValue(view, kAXRoleAttribute, &value) != kAXErrorSuccess) return NO;
        NSString *role = CFBridgingRelease(value);
        if ([role isEqual:@"AXWindow"]) return YES;
        if (![@[@"AXGroup", @"AXUnknown", @"AXImage", @"AXButton", @"AXScrollArea",
                @"AXStaticText", @"AXList", @"AXCell", @"AXRow", @"AXLayoutArea",
                @"AXSplitGroup", @"AXTable", @"AXGrid"] containsObject:role]) return NO;
        if (AXUIElementCopyAttributeValue(view, kAXParentAttribute, &value) != kAXErrorSuccess) return NO;
        node = CFBridgingRelease(value);
    }
    return NO;
}

static NSString *locate(CGImageRef image, CGSize size, NSString *name, CardPoint *point) {
    VNRecognizeTextRequest *request = [VNRecognizeTextRequest new];
    request.recognitionLanguages = @[@"en-US", @"fr-FR"];
    request.usesLanguageCorrection = NO;
    request.minimumTextHeight = 5.0 / size.height;
    VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCGImage:image options:@{}];
    if (![handler performRequests:@[request] error:nil]) return @"vision-error";
    BOOL heading = NO;
    int matches = 0;
    Caption caption = {0};
    for (VNRecognizedTextObservation *line in request.results) {
        VNRecognizedText *candidate = [line topCandidates:1].firstObject;
        if (!candidate) continue;
        CGRect box = line.boundingBox;
        Caption c = fromVision(box.origin.x,box.origin.y,box.size.width,box.size.height,size.width,size.height);
        NSString *text = [candidate.string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (overviewHeading(c, size.width) &&
            [text rangeOfString:@"^[0-9]+ *(e?spaces?)\\b" options:NSRegularExpressionSearch|NSCaseInsensitiveSearch].location == 0) {
            heading = YES;
            continue;
        }
        // Some agent cards include a status badge on the same line.
        if (![text isEqual:name]) {
            NSRange badge = [text rangeOfString:@"^(Running|Done|Needs attention|En cours|Terminé) +"
                                        options:NSRegularExpressionSearch];
            if (badge.location != 0 || ![[text substringFromIndex:badge.length] isEqual:name]) continue;
        }
        if (++matches > 1) return @"vision-ambiguous";
        if (candidate.confidence >= 0.6) caption = c;
    }
    if (!heading) return @"vision-no-overview";
    if (!matches || !cardPoint(caption, size.width, size.height, point)) return @"vision-no-label";
    return nil;
}

typedef void (^ReadResult)(NSString *, CardPoint);
static void readOverview(SCContentFilter *filter, CGSize size, NSString *name,
                         ReadResult done) API_AVAILABLE(macos(14.0));
static void readOverview(SCContentFilter *filter, CGSize size, NSString *name, ReadResult done) {
    SCStreamConfiguration *config = [SCStreamConfiguration new];
    CGFloat scale = MIN(2.0, 4096.0 / MAX(size.width, size.height));
    config.width = round(size.width * scale);
    config.height = round(size.height * scale);
    config.ignoreShadowsSingleWindow = YES;
    config.showsCursor = NO;
    config.scalesToFit = YES;
    [SCScreenshotManager captureImageWithFilter:filter configuration:config
      completionHandler:^(CGImageRef image, NSError *error) {
        if (error || !image) {
            dispatch_async(dispatch_get_main_queue(), ^{ done(@"vision-capture-failed", (CardPoint){0}); });
            return;
        }
        CGImageRetain(image);
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            CardPoint result = {0};
            NSString *failure = locate(image, size, name, &result);
            CGImageRelease(image);
            dispatch_async(dispatch_get_main_queue(), ^{ done(failure, result); });
        });
    }];
}

static BOOL clickPreview(pid_t pid, CGWindowID windowID, CGPoint point) {
    CGEventRef down = CGEventCreateMouseEvent(NULL, kCGEventLeftMouseDown, point, kCGMouseButtonLeft);
    CGEventRef up = CGEventCreateMouseEvent(NULL, kCGEventLeftMouseUp, point, kCGMouseButtonLeft);
    BOOL ok = down && up;
    if (ok) {
        for (int i = 0; i < 2; ++i) {
            CGEventRef event = i ? up : down;
            CGEventSetFlags(event, 0);
            CGEventSetIntegerValueField(event, kCGMouseEventClickState, 1);
            CGEventSetIntegerValueField(event, kCGMouseEventWindowUnderMousePointer, windowID);
            CGEventSetIntegerValueField(event, kCGMouseEventWindowUnderMousePointerThatCanHandleThisEvent, windowID);
            CGEventPostToPid(pid, event);
        }
    }
    if (down) CFRelease(down);
    if (up) CFRelease(up);
    return ok;
}

void FindSpacePreview(pid_t pid, CGWindowID windowID, NSString *name,
                      BOOL (^current)(void), void (^completion)(NSString *)) {
    if (@available(macOS 14.0, *)) {
        if (!CGPreflightScreenCaptureAccess()) { completion(@"vision-permission"); return; }
        [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:YES
          completionHandler:^(SCShareableContent *content, NSError *error) {
            SCWindow *target = nil;
            for (SCWindow *window in content.windows) {
                if (window.windowID == windowID && window.owningApplication.processID == pid) target = window;
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!current()) return;
                if (error || !target) { completion(@"vision-window"); return; }
                CGRect frame = target.frame;
                if (!sameWindow(pid, windowID, frame)) { completion(@"vision-window"); return; }
                SCContentFilter *filter = [[SCContentFilter alloc] initWithDesktopIndependentWindow:target];
                readOverview(filter, frame.size, name, ^(NSString *failure, CardPoint first) {
                    if (!current()) return;
                    if (failure) { completion(failure); return; }
                    if (!sameWindow(pid, windowID, frame)) { completion(@"vision-window"); return; }
                    readOverview(filter, frame.size, name, ^(NSString *secondFailure, CardPoint second) {
                        if (!current()) return;
                        if (secondFailure) { completion(secondFailure); return; }
                        if (!sameCard(first, second)) { completion(@"vision-unstable"); return; }
                        CGPoint point = CGPointMake(frame.origin.x + second.x, frame.origin.y + second.y);
                        if (!browserSurface(pid, point) || !sameWindow(pid, windowID, frame)) {
                            completion(@"vision-surface");
                            return;
                        }
                        if (current()) completion(clickPreview(pid, windowID, point) ? @"card-clicked" : @"vision-error");
                    });
                });
            });
        }];
    } else completion(@"vision-unavailable");
}

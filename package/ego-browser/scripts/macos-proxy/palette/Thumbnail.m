#import "Thumbnail.h"
#import <ScreenCaptureKit/ScreenCaptureKit.h>

void CaptureWindow(pid_t pid, CGWindowID windowID, void (^complete)(NSString *image)) {
    if (@available(macOS 14.0, *)) {
        if (!windowID || !CGPreflightScreenCaptureAccess()) return;
        [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:YES
          completionHandler:^(SCShareableContent *content, NSError *error) {
            if (error) return;
            for (SCWindow *window in content.windows) {
                if (window.windowID != windowID || window.owningApplication.processID != pid) continue;
                SCContentFilter *filter = [[SCContentFilter alloc] initWithDesktopIndependentWindow:window];
                SCStreamConfiguration *config = [SCStreamConfiguration new];
                config.width = 520;
                config.height = 296;
                config.preservesAspectRatio = YES;
                config.showsCursor = NO;
                [SCScreenshotManager captureImageWithFilter:filter configuration:config
                  completionHandler:^(CGImageRef image, NSError *captureError) {
                    if (captureError || !image) return;
                    NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithCGImage:image];
                    NSData *jpg = [bitmap representationUsingType:NSBitmapImageFileTypeJPEG
                                                       properties:@{NSImageCompressionFactor:@0.72}];
                    if (!jpg) return;
                    NSString *src = [@"data:image/jpeg;base64," stringByAppendingString:
                                      [jpg base64EncodedStringWithOptions:0]];
                    dispatch_async(dispatch_get_main_queue(), ^{ complete(src); });
                }];
                return;
            }
        }];
    }
}

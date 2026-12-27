#import <Cocoa/Cocoa.h>

// Requires explicit opt-in and system permission. Never switch tabs to take a picture.
void CaptureWindow(pid_t pid, CGWindowID windowID, void (^complete)(NSString *image));

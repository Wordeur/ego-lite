#import <Cocoa/Cocoa.h>

BOOL SpaceAccessGranted(void);
/// Completion reports the attempted action or why manual selection is needed.
void ShowSpaceOverview(pid_t pid, CGWindowID windowID, NSString *name, NSSet<NSString *> *names,
                       BOOL visual, BOOL (^current)(void), void (^completion)(NSString *status));

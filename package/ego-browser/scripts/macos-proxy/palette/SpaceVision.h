#import <Cocoa/Cocoa.h>

/// Experimental local matching until ego provides revealTab(spaceId, tabId).
/// All callbacks run on the main queue.
void FindSpacePreview(pid_t pid, CGWindowID windowID, NSString *name,
                      BOOL (^current)(void), void (^completion)(NSString *status));

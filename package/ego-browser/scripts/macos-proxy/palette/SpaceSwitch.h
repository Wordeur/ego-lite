#import <Cocoa/Cocoa.h>

/// Request Accessibility only in response to an explicit cross-Space selection.
BOOL SpaceAccessGranted(void);
/// Open the dedicated browser's Space overview, then try its accessible cards.
/// Completion says whether a unique card accepted AXPress. The user can also
/// choose a card in the overview if the browser doesn't expose those controls.
void ShowSpaceOverview(pid_t pid, NSString *name, NSSet<NSString *> *names,
                       BOOL (^current)(void), void (^completion)(BOOL));

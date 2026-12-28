#import <Cocoa/Cocoa.h>

/// Silent checks in the running app. Never ask for permission on a tab click.
NSString * _Nullable SpaceAccessIssue(void);
/// Completion reports the attempted action or why manual selection is needed.
void ShowSpaceOverview(pid_t pid, CGWindowID windowID, NSString * _Nonnull name, NSSet<NSString *> * _Nonnull names,
                       BOOL visual, BOOL (^ _Nonnull current)(void), void (^ _Nonnull completion)(NSString * _Nonnull status));

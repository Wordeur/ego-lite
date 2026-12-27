#import <Cocoa/Cocoa.h>

/// macOS Automation addresses one running process. No Space is claimed or handed off.
@interface Browser : NSObject
- (instancetype)initWithPID:(pid_t)pid;
- (NSArray<NSDictionary *> *)readTabsForHistory:(BOOL)sampling;
- (BOOL)activate:(NSDictionary *)tab;
- (BOOL)openSearch:(NSString *)query;
- (BOOL)openAddress:(NSString *)address inWindow:(NSString *)windowID;
@property(readonly) BOOL canListSpaces;
@property(readonly) BOOL trackable;
@property(readonly) NSString *failure;
@property(readonly) NSDictionary *frontTab;
@end

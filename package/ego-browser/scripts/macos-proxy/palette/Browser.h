#import <Cocoa/Cocoa.h>

/// macOS Automation addresses one running process. No Space is claimed or handed off.
@interface Browser : NSObject
- (instancetype)initWithPID:(pid_t)pid;
- (NSArray<NSDictionary *> *)readTabs;
- (BOOL)activate:(NSDictionary *)tab;
- (BOOL)openSearch:(NSString *)query;
@property(readonly) NSString *failure;
@property(readonly) NSDictionary *frontTab;
@end

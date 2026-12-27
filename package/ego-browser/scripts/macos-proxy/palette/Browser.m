#import "Browser.h"
#import <ScriptingBridge/ScriptingBridge.h>

// Selectors from the signed app's Contents/Resources/scripting.sdef.
@interface SBApplication (Ego)
- (SBElementArray *)windows;
@end
@interface SBObject (Ego)
- (SBElementArray *)tabs;
- (NSString *)id;
- (NSString *)name;
- (NSString *)givenName;
- (NSString *)mode;
- (NSString *)URL;
@end

@implementation Browser {
    SBApplication *_app;
    NSString *_windowID;
    BOOL _privateWindow;
}

- (instancetype)initWithPID:(pid_t)pid {
    if ((self = [super init])) {
        _app = [SBApplication applicationWithProcessIdentifier:pid];
        if (!_app) return nil;
    }
    return self;
}

// The bridge uses 1-based indices. Resolve them afresh when accepting a
// selection, since the user or agent may have moved or closed a tab.
- (NSArray<NSDictionary *> *)readTabs {
    _failure = nil;
    _windowID = nil;
    _frontTab = nil;
    NSMutableArray *results = [NSMutableArray array];
    @try {
        NSArray *windows = [_app.windows get];
        NSUInteger group = 0;
        for (SBObject *window in windows) {
            NSString *wid = [window.id description];
            NSString *mode = window.mode;
            if (!wid.length || !mode.length) continue;
            BOOL incognito = [mode isEqualToString:@"incognito"];
            if (!_windowID) {
                _windowID = wid;
                _privateWindow = incognito;
            }
            if (_privateWindow != incognito) continue;
            NSString *label = window.givenName;
            if (!label.length) label = [NSString stringWithFormat:@"Fenêtre %lu", (unsigned long)group + 1];
            SBElementArray *tabs = window.tabs;
            NSArray *ids = [tabs arrayByApplyingSelector:@selector(id)];
            NSArray *names = [tabs arrayByApplyingSelector:@selector(name)];
            NSArray *urls = [tabs arrayByApplyingSelector:@selector(URL)];
            NSInteger active = [[window valueForKey:@"activeTabIndex"] integerValue] - 1;
            if (names.count != ids.count || urls.count != ids.count ||
                ![ids isEqual:[tabs arrayByApplyingSelector:@selector(id)]]) {
                _failure = @"Des onglets ont changé. Rouvre la palette pour actualiser la liste.";
                ++group;
                continue;
            }
            for (NSUInteger i = 0; i < ids.count; ++i) {
                if (ids[i] == NSNull.null) continue;
                NSString *url = [urls[i] isKindOfClass:NSString.class] ? urls[i] : @"";
                NSString *name = [names[i] isKindOfClass:NSString.class] ? names[i] : @"";
                NSDictionary *tab = @{@"window":wid, @"tab":[ids[i] description], @"key":@(results.count),
                                      @"space":label, @"group":@(group), @"title":name, @"url":url};
                [results addObject:tab];
                if (!incognito && group == 0 && active == (NSInteger)i) _frontTab = tab;
            }
            ++group;
        }
        if (!_windowID) _failure = @"Aucune fenêtre accessible. Vérifie l’autorisation Automatisation pour Ego Palette.";
    } @catch (NSException *exception) {
        _failure = @"Impossible de lire les onglets. Dans Réglages Système → Confidentialité et sécurité → Automatisation, autorise Ego Palette à contrôler ego lite.";
    }
    return results;
}

- (SBObject *)windowWithID:(NSString *)wid {
    for (SBObject *window in [_app.windows get]) {
        if ([[window.id description] isEqual:wid] && [window.mode isEqual:@"incognito"] == _privateWindow)
            return window;
    }
    return nil;
}

- (BOOL)activate:(NSDictionary *)tab {
    @try {
        SBObject *window = [self windowWithID:tab[@"window"]];
        if (!window) return NO;
        NSArray *ids = [window.tabs arrayByApplyingSelector:@selector(id)];
        for (NSUInteger i = 0; i < ids.count; ++i) {
            if (![[ids[i] description] isEqual:tab[@"tab"]]) continue;
            [window setValue:@(i+1) forKey:@"activeTabIndex"];
            [window setValue:@NO forKey:@"minimized"];
            [window setValue:@1 forKey:@"index"];
            return YES;
        }
    } @catch (NSException *exception) {
        return NO;
    }
    return NO;
}

- (BOOL)openSearch:(NSString *)query {
    @try {
        SBObject *origin = [self windowWithID:_windowID];
        if (!origin) return NO;
        // Submit only on confirmation. Never navigate to an arbitrary input URL.
        NSDictionary *properties = @{};
        if (query.length) {
            NSString *escaped = [query stringByAddingPercentEncodingWithAllowedCharacters:
                                  NSCharacterSet.alphanumericCharacterSet];
            properties = @{@"URL":[@"https://www.google.com/search?q=" stringByAppendingString:escaped]};
        }
        SBObject *tab = [[[_app classForScriptingClass:@"tab"] alloc] initWithProperties:properties];
        if (!tab) return NO;
        [origin.tabs addObject:tab];
        return YES;
    } @catch (NSException *exception) {
        return NO;
    }
}
@end

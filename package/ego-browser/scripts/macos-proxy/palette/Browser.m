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
- (NSArray<NSDictionary *> *)readTabsForHistory:(BOOL)sampling {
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
            if (!wid.length || !mode.length) {
                _failure = @"Fenêtre indisponible. Rouvre la palette pour actualiser la liste.";
                if (!_windowID) return @[];
                continue;
            }
            BOOL incognito = [mode isEqualToString:@"incognito"];
            if (!_windowID) {
                if (sampling && incognito) return @[];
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
            if (!ids || !names || !urls || [ids containsObject:NSNull.null] ||
                names.count != ids.count || urls.count != ids.count ||
                ![ids isEqual:[tabs arrayByApplyingSelector:@selector(id)]]) {
                _failure = @"Des onglets ont changé. Rouvre la palette pour actualiser la liste.";
                ++group;
                continue;
            }
            for (NSUInteger i = 0; i < ids.count; ++i) {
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

// A partial tab snapshot must not update history, but the service can
// still be queried when we know the front window is not private.
- (BOOL)canListSpaces {
    return _windowID && !_privateWindow;
}

- (BOOL)trackable {
    return self.canListSpaces && !_failure;
}

- (BOOL)openSearch:(NSString *)query {
    if (!query.length) return [self openAddress:@"" inWindow:nil];
    NSString *escaped = [query stringByAddingPercentEncodingWithAllowedCharacters:
                          NSCharacterSet.alphanumericCharacterSet];
    if (!escaped) return NO;
    return [self openAddress:[@"https://www.google.com/search?q=" stringByAppendingString:escaped]
                    inWindow:nil];
}

// nil targets the original Space. Reopening must never fall back to another
// window (which might have different accounts or a different proxy).
- (BOOL)openAddress:(NSString *)address inWindow:(NSString *)windowID {
    @try {
        if (windowID && (!self.trackable || !windowID.length)) return NO;
        SBObject *origin = [self windowWithID:windowID ?: _windowID];
        if (!origin) return NO;
        NSDictionary *properties = @{};
        if (address.length) {
            NSURLComponents *url = [NSURLComponents componentsWithString:address];
            NSString *scheme = url.scheme.lowercaseString;
            if (!([scheme isEqual:@"https"] || [scheme isEqual:@"http"]) ||
                !url.host.length || url.user || url.password || !url.URL) return NO;
            properties = @{@"URL":url.URL.absoluteString};
        }
        SBObject *tab = [[[_app classForScriptingClass:@"tab"] alloc] initWithProperties:properties];
        if (!tab) return NO;
        [origin.tabs addObject:tab];
        if (windowID && ![windowID isEqual:_windowID]) {
            [origin setValue:@NO forKey:@"minimized"];
            [origin setValue:@1 forKey:@"index"];
        }
        return YES;
    } @catch (NSException *exception) {
        return NO;
    }
}
@end

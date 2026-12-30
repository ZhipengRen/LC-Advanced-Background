// Swift routes startup to the host UI or guest services on the main queue.

#import <Foundation/Foundation.h>
#include <dlfcn.h>

extern void LCEdgeDockStart(void);

__attribute__((constructor))
static void LCEdgeDockConstructor(void) {
    LCEdgeDockStart();
}

// Path of this dylib as loaded, so Swift can tell the UIAddOns
// copy (host) from the mirrored Tweaks/global copy (guests).
const char *LCEdgeDockSelfPath(void) {
    Dl_info info;
    if (dladdr((void *)LCEdgeDockConstructor, &info)) {
        return info.dli_fname;
    }
    return NULL;
}

// LCUtils is provided by LiveContainer, not linked into the add-on.
@protocol LCABHostSigner
+ (NSProgress *)signFilesWithURLs:(NSArray<NSURL *> *)files
               completionHandler:(void (^)(BOOL success, NSError *error))completion;
@end

void LCABSignUpdate(NSURL *file, void (^completion)(BOOL)) {
    Class host = NSClassFromString(@"LCUtils");
    if (![host respondsToSelector:@selector(signFilesWithURLs:completionHandler:)]) {
        completion(NO);
        return;
    }
    [(Class<LCABHostSigner>)host signFilesWithURLs:@[file] completionHandler:^(BOOL success, NSError *error) {
        // Some LC builds also export the same signature check used by Add-ons.
        bool (*check)(const char *) = dlsym(RTLD_DEFAULT, "checkCodeSignature");
        completion(success && !error && (!check || check(file.fileSystemRepresentation)));
    }];
}

#import <QuartzCore/QuartzCore.h>

// CAPortalLayer is private. Require a non-destructive mirror and leave the
// source hierarchy untouched on systems that do not support it.
CALayer *LCABScenePortal(CALayer *source) {
    Class cls = NSClassFromString(@"CAPortalLayer");
    if (![cls isSubclassOfClass:CALayer.class] ||
        ![cls instancesRespondToSelector:NSSelectorFromString(@"setSourceLayer:")] ||
        ![cls instancesRespondToSelector:NSSelectorFromString(@"setHidesSourceLayer:")]) {
        return nil;
    }
    CALayer *portal = [cls layer];
    // UIKit interaction flags alone do not exclude a hosted remote
    // context from Core Animation hit testing. Never mirror an interactive
    // scene if the compositor cannot make the portal display-only.
    if (![portal respondsToSelector:NSSelectorFromString(@"setAllowsHitTesting:")]) {
        return nil;
    }
    [portal setValue:@NO forKey:@"allowsHitTesting"];
    [portal setValue:@NO forKey:@"hidesSourceLayer"];
    if ([portal respondsToSelector:NSSelectorFromString(@"setMatchesTransform:")]) {
        [portal setValue:@NO forKey:@"matchesTransform"];
    }
    if ([portal respondsToSelector:NSSelectorFromString(@"setMatchesPosition:")]) {
        [portal setValue:@NO forKey:@"matchesPosition"];
    }
    [portal setValue:source forKey:@"sourceLayer"];
    return portal;
}

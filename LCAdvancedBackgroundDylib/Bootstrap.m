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

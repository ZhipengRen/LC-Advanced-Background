// Modified 2026-12-30 for LCAdvancedBackground. See NOTICE.md.
#import "IMUpdateChecker.h"
#import "IMVersion.h"
#import "IMStrings.h"

// The injected dylib must use its own build version, not the host's Info.plist.
#ifndef LCAB_VERSION
#error Define LCAB_VERSION from MARKETING_VERSION
#endif
#define LCAB_STRINGIFY_IMPL(x) #x
#define LCAB_STRINGIFY(x) LCAB_STRINGIFY_IMPL(x)
NSString *const LCABVersionString = @LCAB_STRINGIFY(LCAB_VERSION);

NSNotificationName const IMUpdateDidChangeNotification = @"com.sergy.immortalizerjailed.updatechanged";
NSNotificationName const LCABUpdateAvailableNotification = @"com.john.lcadvancedbackground.updateAvailable";
// Preserve the host's opt-in, but isolate release tags and cooldowns by repository.
static NSString *const LCAutomaticKey = @"com.sergy.immortalizerjailed.updates.automatic";
static NSString *const IMPrefix = @"com.john.lcadvancedbackground.updates.";

@interface IMUpdateChecker ()
@property (nonatomic, readwrite) BOOL checking;
@property (nonatomic, copy, readwrite) NSData *releaseData;
@property (nonatomic, copy) NSString *latestTag;
@property (nonatomic, copy) NSString *statusKey;
@property (nonatomic, strong) NSURLSession *session;
@end
@implementation IMUpdateChecker
+ (instancetype)shared {
    static IMUpdateChecker *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}
- (instancetype)init {
    if ((self = [super init])) {
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        NSData *cached = [defaults dataForKey:[IMPrefix stringByAppendingString:@"release"]];
        id info = cached ? [NSJSONSerialization JSONObjectWithData:cached options:0 error:NULL] : nil;
        id tag = [info isKindOfClass:NSDictionary.class] ? info[@"tag_name"] : nil;
        NSComparisonResult comparison;
        if ([tag isKindOfClass:NSString.class] && IMCompareVersions(tag, LCABVersionString, &comparison)) {
            self.latestTag = tag;
            self.releaseData = cached;
        }
        self.statusKey = self.latestTag ? @"" : @"Not checked";
    }
    return self;
}
- (BOOL)automaticChecks {
    return [NSUserDefaults.standardUserDefaults boolForKey:LCAutomaticKey];
}
- (void)setAutomaticChecks:(BOOL)value {
    [NSUserDefaults.standardUserDefaults setBool:value forKey:LCAutomaticKey];
    [self changed];
    if (value) [self checkIfNeeded];
}
- (BOOL)updateAvailable {
    NSComparisonResult comparison;
    return self.latestTag && IMCompareVersions(self.latestTag, LCABVersionString, &comparison) && comparison == NSOrderedDescending;
}
- (NSURL *)releaseURL {
    // Fixed destination: never open an arbitrary URL supplied by a response.
    return [NSURL URLWithString:@"https://github.com/ZhipengRen/LC-Advanced-Background/releases/latest"];
}
- (NSString *)statusText {
    if (self.checking) return IMLocalized(@"Checking…");
    if (self.statusKey.length) return IMLocalized(self.statusKey);
    if (self.updateAvailable) return [NSString stringWithFormat:IMLocalized(@"%@ available"), self.latestTag];
    return IMLocalized(@"Up to date");
}
- (void)changed {
    [NSNotificationCenter.defaultCenter postNotificationName:IMUpdateDidChangeNotification object:self];
}
- (void)checkIfNeeded { if (self.automaticChecks) [self check:NO]; }
- (void)checkManually { [self check:YES]; }
- (void)check:(BOOL)manual {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self check:manual]; });
        return;
    }
    if (self.checking) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    NSTimeInterval retry = [defaults doubleForKey:[IMPrefix stringByAppendingString:@"retryAfter"]];
    NSTimeInterval last = [defaults doubleForKey:[IMPrefix stringByAppendingString:@"lastAttempt"]];
    if (retry > now) {
        self.statusKey = @"GitHub rate limit reached. Try again later.";
        [self changed];
        return;
    }
    if (last > 0 && now >= last && now - last < (manual ? 60 : 86400)) {
        if (manual && self.updateAvailable && self.releaseData) {
            [NSNotificationCenter.defaultCenter postNotificationName:LCABUpdateAvailableNotification object:self];
        } else if (manual) {
            self.statusKey = @"Please wait a minute before checking again.";
            [self changed];
        }
        return;
    }
    [defaults setDouble:now forKey:[IMPrefix stringByAppendingString:@"lastAttempt"]];
    self.checking = YES;
    [self changed];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://api.github.com/repos/ZhipengRen/LC-Advanced-Background/releases/latest"]];
    [request setValue:[@"LCAdvancedBackground/" stringByAppendingString:LCABVersionString] forHTTPHeaderField:@"User-Agent"];
    [request setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"];
    NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    configuration.timeoutIntervalForRequest = 15;
    configuration.timeoutIntervalForResource = 20;
    configuration.HTTPCookieStorage = nil;
    configuration.URLCache = nil;
    self.session = [NSURLSession sessionWithConfiguration:configuration];
    [[self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (id)response : nil;
        id body = (!error && http.statusCode == 200 && data.length <= 1024 * 1024) ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        id tag = [body isKindOfClass:NSDictionary.class] ? body[@"tag_name"] : nil;
        BOOL stable = [body isKindOfClass:NSDictionary.class] && [body[@"draft"] isKindOfClass:NSNumber.class] &&
            [body[@"prerelease"] isKindOfClass:NSNumber.class] && ![body[@"draft"] boolValue] && ![body[@"prerelease"] boolValue];
        NSComparisonResult comparison;
        BOOL valid = stable && [tag isKindOfClass:NSString.class] && IMCompareVersions(tag, LCABVersionString, &comparison);
        dispatch_async(dispatch_get_main_queue(), ^{
            self.checking = NO;
            if (valid) {
                self.latestTag = tag;
                self.releaseData = data;
                [defaults setObject:data forKey:[IMPrefix stringByAppendingString:@"release"]];
                self.statusKey = @"";
            } else if (http.statusCode == 403 || http.statusCode == 429) {
                NSTimeInterval retryAt = [http valueForHTTPHeaderField:@"X-RateLimit-Reset"].doubleValue;
                NSTimeInterval delay = [http valueForHTTPHeaderField:@"Retry-After"].doubleValue;
                [defaults setDouble:MAX(NSDate.date.timeIntervalSince1970 + MAX(delay, 60), retryAt) forKey:[IMPrefix stringByAppendingString:@"retryAfter"]];
                self.statusKey = @"GitHub rate limit reached. Try again later.";
            } else {
                self.statusKey = error ? @"Unable to check. Check your connection." : @"Unable to read the latest release.";
            }
            [self.session finishTasksAndInvalidate];
            self.session = nil;
            [self changed];
            if (valid && self.updateAvailable) {
                [NSNotificationCenter.defaultCenter postNotificationName:LCABUpdateAvailableNotification object:self];
            }
        });
    }] resume];
}
@end

// Modified 2026-12-30 for LCAdvancedBackground. See Vendor/ImmortalizerJailed/NOTICE.md.
//
//  IMState.m
//  ImmortalizerJailed
//

#import "IMState.h"
#import "IMStrings.h"
#import "IMLog.h"
#import <QuartzCore/QuartzCore.h>
#import <AVFoundation/AVFoundation.h>
#import <AVKit/AVKit.h>

NSNotificationName const IMStateDidChangeNotification = @"com.sergy.immortalizerjailed.statechanged";
NSString * const IMVersionString = @"4.0.0";

@interface IMState ()
@property (nonatomic, assign, readwrite) BOOL enabled;
@property (nonatomic, assign, readwrite) BOOL suppressLifecycle;
@property (nonatomic, assign, readwrite) IMStrategy preferredStrategy;
@property (nonatomic, assign, readwrite) BOOL pipEnabled;
@property (nonatomic, assign, readwrite) BOOL locationEnabled;
@property (nonatomic, assign, readwrite) BOOL physicalBackground;
@property (nonatomic, assign, readwrite) BOOL appInactive;
@property (nonatomic, assign, readwrite) IMStrategy activeStrategy;
@property (nonatomic, assign, readwrite) CFTimeInterval pauseShieldUntil;
@property (nonatomic, copy, readwrite) NSArray<NSString *> *backgroundModes;
@property (nonatomic, assign, readwrite) BOOL hasAudioMode;
@property (nonatomic, assign, readwrite) BOOL hasLocationMode;
@property (nonatomic, assign, readwrite) BOOL pipAvailable;
@property (nonatomic, assign, readwrite) BOOL locationUsageDeclared;
@property (nonatomic, copy, readwrite) NSString *appName;
@property (nonatomic, copy, readwrite) NSString *bundleIdentifier;
@end

@implementation IMState

+ (IMState *)shared {
    static IMState *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[IMState alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSBundle *bundle = [NSBundle mainBundle];
        _appName = [bundle objectForInfoDictionaryKey:@"CFBundleDisplayName"]
            ?: [bundle objectForInfoDictionaryKey:@"CFBundleName"]
            ?: [bundle bundleIdentifier]
            ?: @"App";
        _bundleIdentifier = [bundle bundleIdentifier] ?: @"unknown";
        _activeStrategy = IMStrategyNone;
        _pictureInPicturePossible = NO;
        _suppressLifecycle = YES;
        [self detectCapabilities];
    }
    return self;
}

- (void)detectCapabilities {
    NSBundle *bundle = [NSBundle mainBundle];

    id modes = [bundle objectForInfoDictionaryKey:@"UIBackgroundModes"];
    if ([modes isKindOfClass:[NSString class]]) {
        modes = @[modes];
    }
    _backgroundModes = [modes isKindOfClass:[NSArray class]] ? modes : @[];
    _hasAudioMode = [_backgroundModes containsObject:@"audio"];
    _hasLocationMode = [_backgroundModes containsObject:@"location"];

    // Continuous background updates may use When-In-Use authorization when
    // started while the app is in use. Always requests need both usage strings.
    id locationUsage = [bundle objectForInfoDictionaryKey:@"NSLocationWhenInUseUsageDescription"];
    _locationUsageDeclared = [locationUsage isKindOfClass:NSString.class] && [locationUsage length] > 0;

    // Our PiP keepalive uses the video-call content source, which is iOS 15+.
    // Reporting availability on iOS 14 would offer a strategy that can never
    // start.
    _pipAvailable = NO;
    if (@available(iOS 15.0, *)) {
        if (NSClassFromString(@"AVPictureInPictureController")) {
            _pipAvailable = [AVPictureInPictureController isPictureInPictureSupported];
        }
    }

    IMLog(@"capabilities: modes=%@ audio=%d location=%d pip=%d",
          [self backgroundModesDescription], _hasAudioMode, _hasLocationMode, _pipAvailable);
}

- (void)applyEnabled:(BOOL)enabled strategy:(IMStrategy)strategy suppressLifecycle:(BOOL)suppress {
    if (_enabled == enabled && _preferredStrategy == strategy && _suppressLifecycle == suppress) return;
    _preferredStrategy = strategy;
    _suppressLifecycle = suppress;
    // Leaving either opt-in mode also disarms it for fallback.
    _pipEnabled = strategy == IMStrategyPiP;
    _locationEnabled = strategy == IMStrategyLocation;
    _enabled = enabled;
    IMLog(@"global keep-alive = %d, strategy = %@, suppression = %d",
          enabled, [self strategyName:strategy], suppress);
    // IMKeepAlive observes this notification and reevaluates the complete snapshot.
    [self notifyChanged];
}

- (void)notePhysicalBackground:(BOOL)background {
    @synchronized (self) {
        if (_physicalBackground == background) return;
        _physicalBackground = background;
        IMLog(@"physicalBackground = %d", background);
        if (background) {
            [self openPauseShield];
        } else {
            _appInactive = NO;
        }
    }
    [self notifyChanged];
}

- (void)noteAppInactive:(BOOL)inactive {
    @synchronized (self) {
        if (_appInactive == inactive) return;
        _appInactive = inactive;
        if (inactive) [self openPauseShield];
        IMLog(@"appInactive = %d", inactive);
    }
    [self notifyChanged];
}

- (void)noteForeground {
    BOOL changed = NO;
    @synchronized (self) {
        changed = _physicalBackground || _appInactive;
        _physicalBackground = NO;
        _appInactive = NO;
    }
    if (changed) {
        IMLog(@"foreground");
        [self notifyChanged];
    }
}

- (void)openPauseShield {
    _pauseShieldUntil = CACurrentMediaTime() + 5.0;
}

- (BOOL)pauseShieldActive {
    return CACurrentMediaTime() < _pauseShieldUntil;
}

- (void)setActiveStrategyValue:(IMStrategy)strategy {
    if (_activeStrategy == strategy) return;
    _activeStrategy = strategy;
    IMLog(@"activeStrategy = %@", [self strategyName:strategy]);
    [self notifyChanged];
}

- (void)setLastError:(NSString *)lastError {
    // Comparing before notifying is essential: IMKeepAlive clears lastError
    // when it returns to the foreground, and an unconditional notification
    // here would bounce between the two objects forever on the main queue.
    NSString *existing = _lastError;
    if (existing == lastError || [existing isEqualToString:lastError]) return;

    _lastError = [lastError copy];
    if (lastError.length) IMLog(@"error: %@", lastError);
    [self notifyChanged];
}

- (void)notifyChanged {
    void (^post)(void) = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:IMStateDidChangeNotification object:self];
    };
    if (NSThread.isMainThread) {
        post();
    } else {
        dispatch_async(dispatch_get_main_queue(), post);
    }
}

- (NSString *)strategyName:(IMStrategy)strategy {
    switch (strategy) {
        case IMStrategyAuto: return IMLocalized(@"Auto");
        case IMStrategyAppAudio: return IMLocalized(@"App audio");
        case IMStrategySilentAudio: return IMLocalized(@"Silent audio");
        case IMStrategyPiP: return IMLocalized(@"Picture in Picture");
        case IMStrategyLocation: return IMLocalized(@"Location");
        case IMStrategyBackgroundTask: return IMLocalized(@"Time-limited fallback");
        case IMStrategyNone: return IMLocalized(@"Off");
    }
    return IMLocalized(@"Unknown");
}

- (NSString *)activeStrategyDescription {
    if (!self.enabled) return IMLocalized(@"Off");
    if (!self.physicalBackground) return IMLocalized(@"Standby");
    return [self strategyName:self.activeStrategy];
}

- (NSString *)backgroundModesDescription {
    if (self.backgroundModes.count == 0) return IMLocalized(@"(none)");
    return [self.backgroundModes componentsJoinedByString:@", "];
}

@end

// Modified 2026-12-30 for LCAdvancedBackground. See NOTICE.md.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSString *const LCABVersionString;
FOUNDATION_EXPORT NSNotificationName const IMUpdateDidChangeNotification;
FOUNDATION_EXPORT NSNotificationName const LCABUpdateAvailableNotification;
@interface IMUpdateChecker : NSObject
@property (class, nonatomic, readonly) IMUpdateChecker *shared;
@property (nonatomic) BOOL automaticChecks;
@property (nonatomic, readonly) BOOL checking;
@property (nonatomic, readonly) BOOL updateAvailable;
@property (nonatomic, readonly) NSString *statusText;
@property (nonatomic, readonly) NSURL *releaseURL;
@property (nonatomic, readonly, nullable) NSData *releaseData;
- (void)checkIfNeeded;
- (void)checkManually;
@end
NS_ASSUME_NONNULL_END

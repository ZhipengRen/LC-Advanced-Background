// Modified 2026-12-30 for LCAdvancedBackground. See NOTICE.md.
//
//  IMControlSheetViewController.h
//  ImmortalizerJailed
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface IMControlSheetViewController : UIViewController
// The host supplies global controls without starting guest services.
@property (nonatomic, strong, nullable) UIView *hostContent;
@property (nonatomic, copy, nullable) void (^hostDidDismiss)(void);
@end

NS_ASSUME_NONNULL_END

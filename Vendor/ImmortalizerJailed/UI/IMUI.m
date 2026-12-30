// Modified 2026-12-30 for LCAdvancedBackground. Removed orb window filtering.
//
//  IMUI.m
//  ImmortalizerJailed
//

#import "IMUI.h"

NSNotificationName const IMSheetDidDismissNotification = @"com.sergy.immortalizerjailed.sheetdismissed";

@implementation IMSheetScrollView

- (BOOL)touchesShouldCancelInContentView:(UIView *)view {
    // Always hand the gesture to the scroll view once the pan starts. Without
    // this, touches that begin on the strategy/diagnostics UIControls never
    // scroll the sheet.
    return YES;
}

@end

UIWindow *IMKeyWindow(void) {
    UIApplication *application = UIApplication.sharedApplication;
    if (@available(iOS 15.0, *)) {
        for (UIScene *scene in application.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                if (window.isKeyWindow) {
                    return window;
                }
            }
        }
    }

    for (UIWindow *window in application.windows) {
        if (window.isKeyWindow) {
            return window;
        }
    }

    return application.windows.firstObject;
}

UIViewController *IMVisibleViewController(UIViewController *controller) {
    if (!controller) return nil;

    if ([controller isKindOfClass:[UINavigationController class]]) {
        return IMVisibleViewController(((UINavigationController *)controller).visibleViewController);
    }
    if ([controller isKindOfClass:[UITabBarController class]]) {
        return IMVisibleViewController(((UITabBarController *)controller).selectedViewController);
    }
    if ([controller isKindOfClass:[UISplitViewController class]]) {
        UISplitViewController *split = (UISplitViewController *)controller;
        return IMVisibleViewController(split.viewControllers.lastObject);
    }
    if ([controller isKindOfClass:[UIAlertController class]]) {
        // Presenting from an alert is unreliable; use whatever presented it.
        return IMVisibleViewController(controller.presentingViewController);
    }
    return controller;
}

UIViewController *IMTopViewController(void) {
    UIWindow *window = IMKeyWindow();
    UIViewController *controller = window.rootViewController;
    while (controller.presentedViewController) {
        controller = controller.presentedViewController;
    }
    return IMVisibleViewController(controller);
}

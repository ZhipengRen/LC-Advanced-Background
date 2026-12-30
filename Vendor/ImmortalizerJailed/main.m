// Modified 2026-12-30 for LCAdvancedBackground. See Vendor/ImmortalizerJailed/NOTICE.md.
/*
    Copyright (C) 2025  Serge Alagon

    This program is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with this program.  If not, see <https://www.gnu.org/licenses/>.
*/

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#include <stdbool.h>

#import "IMState.h"
#import "IMSceneHooks.h"
#import "IMLifecycleHooks.h"
#import "IMPauseShield.h"
#import "IMNotificationHooks.h"
#import "IMKeepAlive.h"
#import "IMLog.h"
#import "Compat.h"
#import "IMStrings.h"

void LCStartImmortalizer(void) {
    // Called on the main queue after LiveContainer identifies a multitask guest.
    static BOOL started;
    if (started) return;
    started = YES;
    @autoreleasepool {
        IMLog(@"Immortalizer %@ starting on %@ (%@)", IMVersionString, IMOSVersionString(), IMHardwareModel());

        // Make sure the frameworks we hook are loaded before the app starts
        // using them. dlopen is idempotent.
        dlopen("/System/Library/Frameworks/AVFoundation.framework/AVFoundation", RTLD_NOW);
        dlopen("/System/Library/Frameworks/UserNotifications.framework/UserNotifications", RTLD_NOW);
        dlopen("/System/Library/Frameworks/CoreLocation.framework/CoreLocation", RTLD_NOW);

        [IMState shared];

        [IMSceneHooks install];
        [IMLifecycleHooks install];
        [IMPauseShield install];
        [IMNotificationHooks install];

        [IMKeepAlive shared];

        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            [NSNotificationCenter.defaultCenter postNotificationName:IMLanguageDidChangeNotification object:nil];
        }];
        dispatch_async(dispatch_get_main_queue(), ^{
            [[IMKeepAlive shared] reevaluate];

            IMState *state = [IMState shared];
            if (state.enabled && state.physicalBackground) {
                [[IMKeepAlive shared] handleBackground];
            }
        });
    }
}

void LCApplyImmortalizerConfig(bool enabled, int mode, bool suppress) {
    [IMState.shared applyEnabled:enabled strategy:IMPreferredStrategyFromStoredValue(mode)
              suppressLifecycle:suppress];
}

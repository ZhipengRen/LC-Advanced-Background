#import <notify.h>

void LCStartImmortalizer(void);
#import "../Vendor/ImmortalizerJailed/UI/IMDiagnosticsSheetViewController.h"
#include <stdbool.h>
void LCApplyImmortalizerConfig(bool enabled, int mode, bool suppress);
#import "../Vendor/ImmortalizerJailed/UI/IMTheme.h"
#import "../Vendor/ImmortalizerJailed/UI/IMControlSheetViewController.h"
#import "../Vendor/ImmortalizerJailed/Support/IMUpdateChecker.h"
#import "../Vendor/ImmortalizerJailed/Support/IMVersion.h"
void LCABSignUpdate(NSURL * _Nonnull file, void (^ _Nonnull completion)(BOOL));
CALayer * _Nullable LCABScenePortal(CALayer * _Nonnull source);

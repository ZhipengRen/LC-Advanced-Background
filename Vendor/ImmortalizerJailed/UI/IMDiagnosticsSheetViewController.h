// Modified 2026-12-30 for LCAdvancedBackground. See NOTICE.md.
#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSData *LCDiagnosticSnapshot(NSString *action);

// Keep the upstream grouped table in the host navigation stack. All values,
// logs and actions belong to the selected LiveProcess, never the host.
@interface IMDiagnosticsSheetViewController : UITableViewController
@property (nonatomic, copy) NSArray<NSArray<NSDictionary<NSString *, NSString *> *> *> *sections;
@property (nonatomic, copy) NSArray<NSString *> *sectionTitles;
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *strings;
@property (nonatomic, copy) NSString *reportText;
@property (nonatomic, copy) void (^requestAction)(NSString *action);
@property (nonatomic, assign) BOOL rightToLeft;
- (void)reloadReport;
@end
NS_ASSUME_NONNULL_END

// Modified 2026-12-30 for LCAdvancedBackground. See NOTICE.md.
// Generate diagnostics inside the guest without creating or presenting a controller.
#import <UIKit/UIKit.h>
#import "IMDiagnosticsSheetViewController.h"
#import "IMTheme.h"
#import "IMState.h"
#import "IMLog.h"
#import "Compat.h"
#import "IMStrings.h"
#import "IMAudioKeepAlive.h"
#import "IMKeepAlive.h"
#import <CoreLocation/CoreLocation.h>
#import <AVFoundation/AVFoundation.h>

static void IMRunChecks(void) {
    IMState *state = IMState.shared;
    IMLog(@"--- diagnostics check ---");
    IMLog(@"enabled=%d suppress=%d preferred=%@ active=%@",
          state.enabled, state.suppressLifecycle,
          [state strategyName:state.preferredStrategy],
          [state strategyName:state.activeStrategy]);
    IMLog(@"background=%d inactive=%d modes=%@ audio=%d location=%d pip=%d",
          state.physicalBackground, state.appInactive,
          [state backgroundModesDescription], state.hasAudioMode,
          state.hasLocationMode, state.pipAvailable);
    IMLog(@"hooks scene=%d lifecycle=%d pause=%d notifications=%d",
          state.sceneHookInstalled, state.lifecycleHookInstalled,
          state.pauseShieldInstalled, state.notificationHookInstalled);
    IMLog(@"audio engine=%d sessionActive=%d category=%@",
          state.silentAudioRunning, IMAudioSessionIsActive(),
          state.audioCategory ?: @"unknown");
}

static NSData *IMDetailReport(IMState *state) {
    AVAudioSession *session = AVAudioSession.sharedInstance;

    NSArray *status = @[
        @{@"key": @"Enabled", @"value": state.enabled ? @"Yes" : @"No"},
        @{@"key": @"Active strategy", @"value": state.activeStrategyDescription},
        @{@"key": @"Preferred strategy", @"value": [state strategyName:state.preferredStrategy]},
        @{@"key": @"Physical background", @"value": state.physicalBackground ? @"Yes" : @"No"},
        @{@"key": @"App inactive", @"value": state.appInactive ? @"Yes" : @"No"},
        @{@"key": @"Pause shield", @"value": state.pauseShieldActive ? @"Active" : @"Expired"},
    ];

    NSArray *environment = @[
        @{@"key": @"iOS", @"value": IMOSVersionString()},
        @{@"key": @"Device", @"value": IMHardwareModel()},
        @{@"key": @"App", @"value": state.appName},
        @{@"key": @"Bundle", @"value": state.bundleIdentifier},
        @{@"key": @"Background modes", @"value": [state backgroundModesDescription]},
        @{@"key": @"Scenes", @"value": [NSString stringWithFormat:@"%lu", (unsigned long)UIApplication.sharedApplication.connectedScenes.count]},
        @{@"key": @"Tweak", @"value": IMVersionString},
    ];

    NSArray *hooks = @[
        @{@"key": @"Scene filtering", @"value": state.sceneHookInstalled ? @"Installed" : @"Unavailable"},
        @{@"key": @"Lifecycle suppression", @"value": state.lifecycleHookInstalled ? @"Installed" : @"Unavailable"},
        @{@"key": @"Pause shield", @"value": state.pauseShieldInstalled ? @"Installed" : @"Unavailable"},
        @{@"key": @"Notification forwarding", @"value": state.notificationHookInstalled ? @"Installed" : @"Unavailable"},
        @{@"key": @"Picture in Picture", @"value": state.pipAvailable ? @"Available" : @"Unavailable"},
    ];

    NSArray *audio = @[
        @{@"key": @"Audio mode", @"value": state.hasAudioMode ? @"Declared" : @"Missing"},
        @{@"key": @"Session category", @"value": state.audioCategory ?: session.category ?: @"unknown"},
        @{@"key": @"Session active", @"value": IMAudioSessionIsActive() ? @"Yes" : @"No"},
        @{@"key": @"Silent engine", @"value": state.silentAudioRunning ? @"Running" : @"Stopped"},
        @{@"key": @"Interruptions", @"value": [NSString stringWithFormat:@"%ld", (long)state.interruptionCount]},
        @{@"key": @"PiP running", @"value": state.pictureInPictureRunning ? @"Yes" : @"No"},
        @{@"key": @"PiP possible", @"value": state.pictureInPicturePossible ? @"Yes" : @"No"},
        @{@"key": @"Location running", @"value": state.locationRunning ? @"Yes" : @"No"},
        @{@"key": @"Background task", @"value": state.backgroundTaskRunning ? @"Active" : @"Inactive"},
        @{@"key": @"Last error", @"value": state.lastError ?: @"None"},
    ];


    NSArray *titles = @[@"Status", @"Environment", @"Hooks", @"Audio & keepalive", @"Recent log"];
    NSArray *sections = @[status, environment, hooks, audio];
    NSMutableArray *localized = [NSMutableArray array];
    NSMutableArray *headings = [NSMutableArray array];
    NSMutableString *report = [NSMutableString stringWithFormat:@"Immortalizer %@ diagnostics\n%@ • %@\n\n",
                               IMVersionString, IMOSVersionString(), IMHardwareModel()];
    for (NSString *title in titles) [headings addObject:IMLocalized(title)];
    for (NSUInteger i = 0; i < sections.count; i++) {
        NSMutableArray *rows = [NSMutableArray array];
        [report appendFormat:@"== %@ ==\n", titles[i]];
        for (NSDictionary *row in sections[i]) {
            [rows addObject:@{@"key": IMLocalized(row[@"key"]), @"value": IMLocalized(row[@"value"])}];
            [report appendFormat:@"%@: %@\n", row[@"key"], row[@"value"]];
        }
        if (i == 0) [rows addObject:@{@"key": IMLocalized(@"Action"), @"value": IMLocalized(@"Run checks"), @"action": @"1"}];
        [localized addObject:rows];
        [report appendString:@"\n"];
    }
    NSMutableArray *log = [NSMutableArray array];
    for (NSString *line in IMLogRecentLines(120)) [log addObject:@{@"key": line, @"log": @"1"}];
    if (!log.count) [log addObject:@{@"key": IMLocalized(@"No log entries yet."), @"log": @"1"}];
    [localized addObject:log];
    [report appendFormat:@"== Recent log ==\n%@\n", IMLogRecentText(200)];
    NSMutableDictionary *strings = [NSMutableDictionary dictionary];
    for (NSString *key in @[@"Diagnostics", @"Copy", @"Clear", @"Copied", @"Diagnostics copied to the clipboard.", @"OK"]) {
        strings[key] = IMLocalized(key);
    }
    return [NSJSONSerialization dataWithJSONObject:@{@"sections": localized, @"titles": headings,
        @"strings": strings, @"report": report, @"rtl": @(IMIsRightToLeft())} options:0 error:NULL] ?: NSData.data;
}

NSData *LCDiagnosticSnapshot(NSString *action) {
    IMState *state = IMState.shared;
    BOOL canRequest = state.locationEnabled && state.hasLocationMode && state.locationUsageDeclared;
    if ([action isEqualToString:@"location"] && canRequest) {
        [IMKeepAlive.shared prepareStrategy:IMStrategyLocation];
    } else if ([action isEqualToString:@"closePiP"] && state.pictureInPictureRunning) {
        [IMKeepAlive.shared closePictureInPicture];
    } else if ([action isEqualToString:@"checks"]) {
        IMRunChecks();
    } else if ([action isEqualToString:@"clear"]) {
        IMLogClear();
    } else if ([action hasPrefix:@"language."]) {
        IMSetLanguage([action substringFromIndex:9]);
    }

    if ([@[@"details", @"checks", @"clear"] containsObject:action]) return IMDetailReport(state);

    NSArray *codes = IMLanguageCodes();
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *code in codes) [names addObject:IMLanguageName(code)];
    NSDictionary *snapshot = @{
        @"name": state.appName, @"bundle": state.bundleIdentifier, @"enabled": @(state.enabled),
        @"preferred": [state strategyName:state.preferredStrategy],
        @"active": state.activeStrategyDescription, @"audio": @(state.hasAudioMode),
        @"pip": @(state.pictureInPictureRunning), @"canRequest": @(canRequest),
        @"location": @(state.hasLocationMode && state.locationUsageDeclared ?
                       [CLLocationManager new].authorizationStatus : -1),
        @"language": IMSelectedLanguage(), @"codes": codes, @"names": names
    };
    return [NSJSONSerialization dataWithJSONObject:snapshot options:0 error:NULL] ?: NSData.data;
}

@implementation IMDiagnosticsSheetViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    self.title = self.strings[@"Diagnostics"];
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 44;

    UIBarButtonItem *share = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAction target:self action:@selector(shareTapped)];
    UIBarButtonItem *copy = [[UIBarButtonItem alloc] initWithTitle:self.strings[@"Copy"] style:UIBarButtonItemStylePlain target:self action:@selector(copyTapped)];
    UIBarButtonItem *clear = [[UIBarButtonItem alloc] initWithTitle:self.strings[@"Clear"] style:UIBarButtonItemStylePlain target:self action:@selector(clearTapped)];
    clear.tintColor = IMTheme.danger;
    self.navigationItem.rightBarButtonItems = @[share, copy, clear];

    [self reloadReport];
}

- (void)reloadReport {
    self.title = self.strings[@"Diagnostics"];
    self.navigationItem.rightBarButtonItems[1].title = self.strings[@"Copy"];
    self.navigationItem.rightBarButtonItems[2].title = self.strings[@"Clear"];
    self.view.semanticContentAttribute = self.rightToLeft ? UISemanticContentAttributeForceRightToLeft : UISemanticContentAttributeForceLeftToRight;
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.sections[section].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.sectionTitles[section];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *row = self.sections[indexPath.section][indexPath.row];
    BOOL isLog = [row[@"log"] boolValue];

    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"cell"];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundColor = IMTheme.cardBackground;
    }

    cell.textLabel.text = row[@"key"];
    cell.detailTextLabel.text = row[@"value"];
    cell.detailTextLabel.numberOfLines = 0;
    cell.textLabel.adjustsFontForContentSizeCategory = YES;
    cell.detailTextLabel.adjustsFontForContentSizeCategory = YES;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.textLabel.textColor = UIColor.labelColor;

    if (isLog) {
        cell.textLabel.font = IMTheme.monoFont;
        cell.textLabel.numberOfLines = 0;
        cell.detailTextLabel.text = nil;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessoryType = UITableViewCellAccessoryNone;
    } else {
        cell.textLabel.font = IMTheme.bodyFont;
        cell.textLabel.numberOfLines = 0;
        cell.detailTextLabel.font = IMTheme.captionFont;
        cell.detailTextLabel.textColor = IMTheme.secondaryLabel;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        if (row[@"action"] != nil) {
            cell.textLabel.textColor = IMTheme.accent;
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *row = self.sections[indexPath.section][indexPath.row];
    if (row[@"action"] != nil) {
        self.requestAction(@"checks");
    }
}

- (void)copyTapped {
    UIPasteboard.generalPasteboard.string = [self reportText];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:self.strings[@"Copied"]
                                                                   message:self.strings[@"Diagnostics copied to the clipboard."]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:self.strings[@"OK"] style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)clearTapped {
    self.requestAction(@"clear");
}

- (void)shareTapped {
    UIActivityViewController *controller = [[UIActivityViewController alloc] initWithActivityItems:@[[self reportText]] applicationActivities:nil];
    controller.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItems.firstObject;
    [self presentViewController:controller animated:YES completion:nil];
}

@end

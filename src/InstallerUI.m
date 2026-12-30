// Native front end for the same synchronous installer used by the CLI.
// All window state belongs to the main thread. Only GPInstall runs off it.
#import <Cocoa/Cocoa.h>
#import "Installer.h"

static NSString *const GPWebsite =
    @"https://www.psychologie.hhu.de/arbeitsgruppen/allgemeine-psychologie-und-arbeitspsychologie/gpower";

@interface GPInstallerContent : NSView
@end

@implementation GPInstallerContent
- (BOOL)isFlipped { return YES; }

- (void)drawRect:(NSRect)rect {
    [super drawRect:rect];
    NSBezierPath *box = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(28, 104, 480, 144)
                                                       xRadius:14 yRadius:14];
    [NSColor.controlBackgroundColor setFill];
    [box fill];
    [NSColor.separatorColor setStroke];
    box.lineWidth = 0.5;
    [box stroke];
    [NSColor.separatorColor setFill];
    NSRectFill(NSMakeRect(76, 176, 414, 0.5));
}
@end

static NSTextField *GPLabel(NSView *view, NSString *text, NSRect frame, CGFloat size,
                            NSFontWeight weight, NSColor *color) {
    NSTextField *field = [NSTextField labelWithString:text];
    field.font = [NSFont systemFontOfSize:size weight:weight];
    field.textColor = color;
    field.lineBreakMode = NSLineBreakByTruncatingMiddle;
    field.frame = frame;
    [view addSubview:field];
    return field;
}

static NSImageView *GPIcon(NSView *view, NSString *name, NSRect frame) {
    NSImageView *icon = [[NSImageView alloc] initWithFrame:frame];
    icon.image = [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
    icon.imageScaling = NSImageScaleProportionallyUpOrDown;
    icon.contentTintColor = NSColor.controlAccentColor;
    [view addSubview:icon];
    return icon;
}

static NSButton *GPButton(NSView *view, NSString *title, NSRect frame, id target, SEL action) {
    NSButton *button = [NSButton buttonWithTitle:title target:target action:action];
    button.controlSize = NSControlSizeLarge;
    button.frame = frame;
    [view addSubview:button];
    return button;
}

static NSButton *GPLink(NSView *view, NSString *title, NSRect frame, id target, SEL action) {
    NSButton *link = [NSButton buttonWithTitle:title target:target action:action];
    link.bordered = NO;
    link.alignment = NSTextAlignmentLeft;
    link.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:12],
        NSForegroundColorAttributeName: NSColor.linkColor,
        NSUnderlineStyleAttributeName: @(NSUnderlineStyleSingle)
    }];
    link.frame = frame;
    [view addSubview:link];
    return link;
}

@interface GPInstallerController : NSObject <NSApplicationDelegate, NSWindowDelegate>
@property(nonatomic, strong) NSWindow *window;
@property(nonatomic, strong) NSImageView *symbol, *sourceIcon;
@property(nonatomic, strong) NSTextField *headline, *subtitle, *sourceTitle, *sourceInfo, *destination;
@property(nonatomic, strong) NSTextField *consent, *status;
@property(nonatomic, strong) NSButton *primary, *secondary, *website, *useDownload;
@property(nonatomic, strong) NSProgressIndicator *spinner;
@property(nonatomic, copy) NSString *localPath, *installedPath;
@property(nonatomic) BOOL busy, quitAfterInstall;
@end

@implementation GPInstallerController

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    NSMenu *bar = [NSMenu new];
    NSMenu *appMenu = [NSMenu new];
    [appMenu addItemWithTitle:@"关闭窗口" action:@selector(performClose:) keyEquivalent:@"w"];
    [appMenu addItem:[NSMenuItem separatorItem]];
    [appMenu addItemWithTitle:@"退出 G*Power 中文安装器" action:@selector(terminate:) keyEquivalent:@"q"];
    [bar addItemWithTitle:@"" action:NULL keyEquivalent:@""].submenu = appMenu;
    NSApp.mainMenu = bar;

    NSRect bounds = NSMakeRect(0, 0, 536, 366);
    NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                              NSWindowStyleMaskMiniaturizable;
    self.window = [[NSWindow alloc] initWithContentRect:bounds styleMask:style
                                               backing:NSBackingStoreBuffered defer:NO];
    self.window.title = @"G*Power 中文安装器";
    self.window.releasedWhenClosed = NO;
    self.window.delegate = self;
    NSView *view = [[GPInstallerContent alloc] initWithFrame:bounds];
    self.window.contentView = view;
    NSColor *label = NSColor.labelColor, *muted = NSColor.secondaryLabelColor;

    self.symbol = GPIcon(view, @"character.bubble.fill", NSMakeRect(29, 25, 54, 54));
    self.headline = GPLabel(view, @"G*Power 简体中文版", NSMakeRect(97, 20, 410, 34),
                            24, NSFontWeightSemibold, label);
    self.subtitle = GPLabel(view, @"非官方汉化。保留英文原版，无需管理员权限。", NSMakeRect(98, 58, 410, 23),
                            13, NSFontWeightRegular, muted);

    self.sourceIcon = GPIcon(view, @"arrow.down.circle", NSMakeRect(44, 129, 21, 21));
    self.sourceTitle = GPLabel(view, @"原版来源", NSMakeRect(76, 118, 290, 21),
                               14, NSFontWeightMedium, label);
    self.sourceInfo = GPLabel(view, @"", NSMakeRect(76, 143, 414, 20), 13, NSFontWeightRegular, muted);
    self.useDownload = GPLink(view, @"改用官网下载", NSMakeRect(402, 118, 90, 21),
                              self, @selector(resetSource:));
    GPIcon(view, @"folder", NSMakeRect(44, 201, 21, 21));
    GPLabel(view, @"安装位置", NSMakeRect(76, 190, 410, 21), 14, NSFontWeightMedium, label);
    self.destination = GPLabel(view, @"个人应用程序文件夹（~/Applications）", NSMakeRect(76, 215, 414, 20),
                               13, NSFontWeightRegular, muted);

    self.consent = GPLabel(view, @"点击“一键安装”即表示同意", NSMakeRect(28, 267, 235, 20),
                           12, NSFontWeightRegular, muted);
    [self.consent sizeToFit];
    self.website = GPLink(view, @"G*Power 官网使用条款 ↗",
                          NSMakeRect(NSMaxX(self.consent.frame) + 2, 265, 200, 21),
                          self, @selector(openTerms:));
    self.website.toolTip = GPWebsite;
    self.spinner = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(30, 266, 17, 17)];
    self.spinner.style = NSProgressIndicatorStyleSpinning;
    self.spinner.controlSize = NSControlSizeSmall;
    self.spinner.displayedWhenStopped = NO;
    [view addSubview:self.spinner];
    self.status = GPLabel(view, @"", NSMakeRect(54, 265, 454, 22), 13, NSFontWeightRegular, muted);

    self.status.hidden = self.spinner.hidden = YES;
    self.secondary = GPButton(view, @"选择本地原版…", NSMakeRect(218, 304, 159, 40),
                              self, @selector(secondaryAction:));
    self.secondary.toolTip = @"支持 G*Power 3.1.9.6 和 3.1.9.7";
    self.primary = GPButton(view, @"一键安装", NSMakeRect(382, 304, 131, 40),
                            self, @selector(primaryAction:));
    self.primary.keyEquivalent = @"\r";
    [self resetSource:nil];
    [self.window center];
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

- (void)openTerms:(id)sender {
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:GPWebsite]];
}

- (void)resetSource:(id)sender {
    if (self.busy || self.installedPath) return;
    self.localPath = nil;
    self.sourceTitle.stringValue = @"原版来源";
    self.sourceInfo.stringValue = @"从杜塞尔多夫大学（HHU）官网下载 G*Power 3.1.9.7";
    self.sourceInfo.toolTip = nil;
    self.sourceIcon.image = [NSImage imageWithSystemSymbolName:@"arrow.down.circle" accessibilityDescription:nil];
    self.useDownload.hidden = YES;
}

- (void)secondaryAction:(id)sender {
    if (self.busy || self.window.attachedSheet) return;
    if (self.installedPath) {
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:
            @[[NSURL fileURLWithPath:self.installedPath isDirectory:YES]]];
        return;
    }

    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.prompt = @"选用原版";
    panel.message = @"请选择官方原版 G*Power.app（3.1.9.6 或 3.1.9.7）。";
    panel.canChooseDirectories = NO;
    panel.canChooseFiles = YES;
    panel.allowsMultipleSelection = NO;
    panel.treatsFilePackagesAsDirectories = NO;
    // Retain a Cocoa-only build, including in command-line installations.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    panel.allowedFileTypes = @[@"app"];
#pragma clang diagnostic pop
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        if (response != NSModalResponseOK || !panel.URL.isFileURL) return;
        self.localPath = panel.URL.path;
        self.sourceTitle.stringValue = @"本地原版";
        self.sourceInfo.stringValue = self.localPath.stringByAbbreviatingWithTildeInPath;
        self.sourceInfo.toolTip = self.localPath;
        self.sourceIcon.image = [NSImage imageWithSystemSymbolName:@"app" accessibilityDescription:nil];
        self.useDownload.hidden = NO;
    }];
}

- (void)showError:(NSString *)title details:(NSString *)details {
    NSAlert *alert = [NSAlert new];
    alert.messageText = title;
    alert.informativeText = details;
    [alert addButtonWithTitle:@"好"];
    [alert beginSheetModalForWindow:self.window completionHandler:nil];
}

- (void)openInstalledApp {
    NSURL *url = [NSURL fileURLWithPath:self.installedPath isDirectory:YES];
    self.primary.enabled = NO;
    [NSWorkspace.sharedWorkspace openApplicationAtURL:url
        configuration:[NSWorkspaceOpenConfiguration configuration]
        completionHandler:^(NSRunningApplication *app, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                self.primary.enabled = YES;
                if (!app && self.window.visible) {
                    [self showError:@"安装已完成，暂时无法打开中文版"
                            details:error.localizedDescription ?: @"请在访达中显示应用并尝试打开。"];
                }
            });
        }];
}

- (void)finishInstallation:(NSString *)path error:(NSError *)error {
    self.busy = NO;
    [self.spinner stopAnimation:nil];
    self.status.hidden = self.spinner.hidden = YES;
    if (self.quitAfterInstall) {
        [NSApp terminate:nil];
        return;
    }
    self.primary.enabled = YES;
    self.secondary.enabled = YES;
    self.status.stringValue = @"";
    self.status.toolTip = nil;
    if (!path.length) {
        self.primary.title = @"一键安装";
        self.consent.hidden = self.website.hidden = NO;
        self.useDownload.hidden = !self.localPath;
        [self showError:@"未能完成安装" details:error.localizedDescription ?: @"请检查原版应用后重试。"];
        return;
    }
    self.installedPath = path;
    self.headline.stringValue = @"中文版已安装";
    self.symbol.image = [NSImage imageWithSystemSymbolName:@"checkmark.circle.fill" accessibilityDescription:nil];
    self.symbol.contentTintColor = NSColor.systemGreenColor;
    self.destination.stringValue = path.stringByAbbreviatingWithTildeInPath;
    self.destination.toolTip = path;
    if (!self.localPath) self.sourceInfo.stringValue = @"杜塞尔多夫大学（HHU）官网 · G*Power 3.1.9.7";
    self.primary.title = @"打开中文版";
    self.secondary.title = @"在访达中显示";
    self.secondary.toolTip = nil;
    [self openInstalledApp];
}

- (void)primaryAction:(id)sender {
    if (self.busy || self.window.attachedSheet) return;
    if (self.installedPath) {
        [self openInstalledApp];
        return;
    }
    self.busy = YES;
    self.primary.enabled = self.secondary.enabled = NO;
    self.primary.title = @"正在安装…";
    self.consent.hidden = self.website.hidden = self.useDownload.hidden = YES;
    self.status.stringValue = @"正在准备安装…";
    self.status.hidden = self.spinner.hidden = NO;
    [self.spinner startAnimation:nil];

    NSString *source = self.localPath;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSString *path = nil;
            NSError *error = nil;
            BOOL ok = GPInstall(source, nil, ^(NSString *progress) {
                NSString *line = [progress copy];
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!self.busy || self.quitAfterInstall || !line.length) return;
                    self.status.stringValue = line;
                    self.status.toolTip = line;
                });
            }, &path, &error);
            dispatch_async(dispatch_get_main_queue(), ^{
                [self finishInstallation:ok ? path : nil error:error];
            });
        }
    });
}

// Let a pending file operation finish before exiting. Only the completion
// handler may terminate during installation, and it skips automatic launch.
- (BOOL)deferQuitIfBusy {
    if (!self.busy) return NO;
    self.quitAfterInstall = YES;
    self.status.stringValue = @"安装结束后将自动退出，届时不会打开中文版。";
    self.status.toolTip = nil;
    return YES;
}

- (BOOL)windowShouldClose:(NSWindow *)sender {
    return ![self deferQuitIfBusy];
}

- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    return [self deferQuitIfBusy] ? NSTerminateCancel : NSTerminateNow;
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    return YES;
}
@end

int GPRunInstallerUI(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        // NSApplication holds its delegate weakly.
        __attribute__((objc_precise_lifetime)) GPInstallerController *controller = [GPInstallerController new];
        app.delegate = controller;
        [app run];
        app.delegate = nil;
        return 0;
    }
}

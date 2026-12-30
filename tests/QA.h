// Included only in the two disposable QA builds. Run on the AppKit main thread.
#pragma once
#import <Cocoa/Cocoa.h>
#include <stdio.h>
#include <stdlib.h>

static void qaRequire(BOOL ok, NSString *reason) {
    if (!ok) {
        fprintf(stderr, "G*Power QA: %s\n", reason.UTF8String);
        exit(EXIT_FAILURE);
    }
}

static void qaWrite(NSString *tag, NSArray *rows) {
    NSData *line = [NSJSONSerialization dataWithJSONObject:@[tag, rows] options:0 error:NULL];
    qaRequire(line && fwrite(line.bytes, 1, line.length, stdout) == line.length &&
              fputc('\n', stdout) != EOF && fflush(stdout) == 0, @"Could not write JSON log");
}

// Rows preserve view order. For a field, record value, tooltip, geometry and
// intrinsic width. The verifier ignores changes in position and font metrics.
static void qaRecord(NSView *view, NSMutableArray *rows) {
    if (!view || view.hidden) return;
    if ([view isKindOfClass:NSPopUpButton.class]) {
        NSPopUpButton *popup = (id)view;
        [rows addObject:@[@"p", @(popup.indexOfSelectedItem), popup.itemTitles]];
    } else if ([view isKindOfClass:NSTextField.class]) {
        NSTextField *field = (id)view;
        [rows addObject:@[field.editable ? @"i" : @"t", field.stringValue, field.toolTip ?: @"",
                          @(NSMinX(field.frame)), @(NSMinY(field.frame)), @(NSWidth(field.frame)),
                          @(field.intrinsicContentSize.width)]];
    } else if ([view isKindOfClass:NSButton.class]) {
        [rows addObject:@[@"b", [(NSButton *)view title] ?: @""]];
    } else if ([view isKindOfClass:NSBox.class]) {
        NSBox *box = (id)view;
        [rows addObject:@[@"box", box.title ?: @""]];
        qaRecord(box.contentView, rows);
    } else if ([view isKindOfClass:NSMatrix.class]) {
        [rows addObject:@[@"mat", [[(NSMatrix *)view cells] valueForKey:@"title"]]];
    } else {
        if ([view isKindOfClass:NSTextView.class]) {
            NSTextView *textView = (id)view;
            [rows addObject:@[@"tv", textView.string, @(textView.editable)]];
        } else if ([view isKindOfClass:NSTabView.class]) {
            [rows addObject:@[@"tabs", [[(NSTabView *)view tabViewItems] valueForKey:@"label"]]];
        }
        for (NSView *child in view.subviews) qaRecord(child, rows);
    }
}

static void qaReport(NSWindow *window, NSString *tag) {
    [NSApp updateWindows];
    NSMutableArray *rows = [NSMutableArray array];
    qaRecord(window.contentView, rows);
    qaRequire(rows.count > 0, [@"No controls at " stringByAppendingString:tag]);
    qaWrite(tag, rows);
}

// Capture only the app's own views, never the desktop. Screenshots are opt-in.
static void qaSnapshot(NSWindow *window, NSString *name) {
    NSString *root = NSProcessInfo.processInfo.environment[@"GP_QA_DIR"];
    if (!root.length) return;
    NSString *folder = [root stringByAppendingPathComponent:ENGLISH ? @"en" : @"zh-Hans"];
    qaRequire([NSFileManager.defaultManager createDirectoryAtPath:folder
                                     withIntermediateDirectories:YES attributes:nil error:NULL],
              @"Cannot create screenshot directory");
    NSView *view = window.contentView;
    [view layoutSubtreeIfNeeded];
    [window displayIfNeeded];
    NSBitmapImageRep *image = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
    qaRequire(image != nil, @"Cannot create bitmap");
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:image];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:image]];
    [NSColor.windowBackgroundColor setFill];
    NSRectFillUsingOperation(NSMakeRect(0, 0, image.pixelsWide, image.pixelsHigh),
                            NSCompositingOperationDestinationOver);
    [NSGraphicsContext restoreGraphicsState];
    NSString *path = [folder stringByAppendingPathComponent:[name stringByAppendingString:@".png"]];
    NSData *png = [image representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    qaRequire([png writeToFile:path atomically:YES], @"Cannot save screenshot");
}

// File and Edit have 5 and 6 app commands. Ignore system-injected commands
// such as dictation, which depend on macOS version and keyboard settings.
static void qaMenus(NSString *stage) {
    for (NSMenuItem *item in NSApp.mainMenu.itemArray) {
        NSMenu *menu = item.submenu;
        BOOL file = [menu.title isEqual:@"File"] || [menu.title isEqual:@"文件"];
        BOOL edit = [menu.title isEqual:@"Edit"] || [menu.title isEqual:@"编辑"];
        if (!file && !edit) continue;
        [menu update];
        NSMutableArray *commands = [NSMutableArray array];
        for (NSMenuItem *child in menu.itemArray) {
            if (child.separatorItem) continue;
            [commands addObject:@[@"command", child.title, @(child.enabled)]];
            if (commands.count == (file ? 5 : 6)) break;
        }
        qaWrite([NSString stringWithFormat:@"menu/%@/%@", stage, file ? @"file" : @"edit"], commands);
    }
}

// Switching analyses rebuilds the controls. Look them up again before each action.
static void qaCollect(NSView *view, Class kind, NSMutableArray *matches) {
    if (!view || view.hidden) return;
    if ([view isKindOfClass:kind]) [matches addObject:view];
    for (NSView *child in view.subviews) qaCollect(child, kind, matches);
}

static NSArray *qaViews(NSWindow *window, Class kind) {
    NSMutableArray *matches = [NSMutableArray array];
    qaCollect(window.contentView, kind, matches);
    return matches;
}

static NSPopUpButton *qaPopup(NSWindow *window, NSUInteger index) {
    NSArray *popups = qaViews(window, NSPopUpButton.class);
    qaRequire(index < popups.count, @"Missing popup");
    return popups[index];
}

static void qaChoose(NSWindow *window, NSUInteger index, NSInteger choice) {
    NSPopUpButton *popup = qaPopup(window, index);
    qaRequire(choice >= 0 && choice < popup.numberOfItems, @"Missing popup choice");
    [popup selectItemAtIndex:choice];
    [popup sendAction:popup.action to:popup.target];
    [NSApp updateWindows];
}

static void qaPress(NSWindow *window, NSString *action) {
    for (NSButton *button in qaViews(window, NSButton.class)) {
        if ([button isKindOfClass:NSPopUpButton.class]) continue;
        BOOL matches = action ? [NSStringFromSelector(button.action) isEqual:action]
                              : [@[@"Draw plot", @"绘图"] containsObject:button.title];
        if (!matches) continue;
        [button sendAction:button.action to:button.target];
        [NSApp updateWindows];
        return;
    }
    qaRequire(NO, action ?: @"Missing plot button");
}

static void qaTab(NSWindow *window, NSInteger index) {
    NSTabView *tabs = qaViews(window, NSTabView.class).firstObject;
    qaRequire(tabs && index < tabs.numberOfTabViewItems, @"Missing tab");
    [tabs selectTabViewItemAtIndex:index];
    qaRequire(tabs.selectedTabViewItem == [tabs tabViewItemAtIndex:index], @"Tab did not switch");
}

static void qaWait(NSTimeInterval seconds) {
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

// In English QA runs the initial logistic direction can vary on entry.
// Report it separately and set the same input for the bilingual comparison.
static void qaSetLogisticInput(NSWindow *window, const char *stage) {
    NSPopUpButton *direction = qaPopup(window, 4);
    qaRequire([direction.itemTitles isEqualToArray:@[@"p2 <= p1", @"p2 >= p1"]] &&
              direction.indexOfSelectedItem >= 0, @"Missing effect direction");
    fprintf(stderr, "Initial logistic direction (%s, %s): %s\n",
            ENGLISH ? "en" : "zh", stage, direction.titleOfSelectedItem.UTF8String);
    qaChoose(window, 4, 0);
}

static void qaSweep(NSWindow *window) {
    NSInteger families = qaPopup(window, 0).numberOfItems;
    for (NSInteger i = 0; i < families; i++) {
        qaChoose(window, 0, i);
        NSInteger tests = qaPopup(window, 1).numberOfItems;
        for (NSInteger j = 0; j < tests; j++) {
            @autoreleasepool {
                qaChoose(window, 1, j);
                NSInteger modes = qaPopup(window, 2).numberOfItems;
                for (NSInteger k = 0; k < modes; k++) {
                    @autoreleasepool {
                        qaChoose(window, 2, k);
                        if (i == 4 && j == 4 && k == 4) qaSetLogisticInput(window, "sweep");
                        qaReport(window, [NSString stringWithFormat:@"mode/%ld/%ld/%ld", i, j, k]);
                    }
                }
                // Only the first mode per test is calculated in this sweep.
                qaChoose(window, 2, 0);
                qaPress(window, @"KnopfCalculate:");
                qaReport(window, [NSString stringWithFormat:@"calc/%ld/%ld", i, j]);
            }
        }
    }
}

static void qaSelect(NSWindow *window, NSInteger family, NSInteger test, NSInteger mode) {
    qaChoose(window, 0, family);
    qaChoose(window, 1, test);
    qaChoose(window, 2, mode);
}

static void runQA(void) {
    NSWindow *window = nil;
    for (NSWindow *candidate in NSApp.windows) {
        if (candidate.visible && [candidate.title hasPrefix:@"G*Power 3.1"]) {
            window = candidate;
            break;
        }
    }
    qaRequire(window != nil, @"Missing main window");
    qaReport(window, @"start");
    qaMenus(@"start");
    qaSweep(window);

    // G*Power 3.1.9.6: independent means, two tails, then the full protocol.
    qaSelect(window, 2, 6, 0);
    qaChoose(window, 3, 1);
    qaPress(window, @"KnopfCalculate:");
    qaReport(window, @"independent");
    qaSnapshot(window, @"means");
    qaMenus(@"means");
    qaTab(window, 1);
    qaReport(window, @"protocol");
    qaSnapshot(window, @"protocol");
    qaMenus(@"protocol");
    qaTab(window, 0);

    // Fixed-model R-squared increase.
    qaSelect(window, 1, 14, 0);
    qaPress(window, @"KnopfCalculate:");
    qaReport(window, @"increase");
    qaSnapshot(window, @"increase");

    // Logistic sensitivity: change effect direction, keeping tails fixed.
    qaSelect(window, 4, 4, 4);
    qaSetLogisticInput(window, "revisit");
    qaReport(window, @"logistic-before");
    qaRequire([qaPopup(window, 4).itemTitles containsObject:@"p2 <= p1"], @"Missing effect direction");
    for (NSInteger i = 0; i < 2; i++) {
        qaChoose(window, 4, i);
        qaPress(window, @"KnopfCalculate:");
        qaReport(window, [NSString stringWithFormat:@"log-dir-%ld", i]);
    }

    qaSelect(window, 2, 6, 0);
    qaPress(window, @"KnopfDetermine:");
    qaWait(0.4);
    BOOL sawDrawer = NO;
    for (NSDrawer *drawer in window.drawers) {
        if (drawer.state != NSDrawerOpenState && drawer.state != NSDrawerOpeningState) continue;
        qaReport(drawer.contentView.window, @"drawer");
        qaSnapshot(drawer.contentView.window, @"drawer");
        [drawer close];
        sawDrawer = YES;
        break;
    }
    qaRequire(sawDrawer, @"Effect size drawer did not open");
    qaWait(0.35);

    qaPress(window, @"KnopfXYPlot:");
    qaWait(0.35);
    NSWindow *plot = nil;
    for (NSWindow *candidate in NSApp.windows) {
        if (!candidate.visible || candidate == window) continue;
        for (NSButton *button in qaViews(candidate, NSButton.class)) {
            if ([@[@"Draw plot", @"绘图"] containsObject:button.title]) plot = candidate;
        }
    }
    qaRequire(plot != nil, @"Plot window did not open");
    qaReport(plot, @"plot");
    qaSnapshot(plot, @"plot");
    qaPress(plot, nil);
    qaWait(0.5);
    qaSnapshot(plot, @"plotline");
    qaTab(plot, 1);
    qaWait(0.27);
    qaReport(plot, @"table");
    qaSnapshot(plot, @"table");
    [plot performClose:nil];
    [NSApp terminate:nil];
}

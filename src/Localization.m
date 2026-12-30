// Simplified Chinese presentation layer for the local G*Power application copy.
// Build with ARC. The translation catalog lives in the copy's Resources folder.
#import <Cocoa/Cocoa.h>

#ifndef QA
#define QA 0
#endif
#ifndef ENGLISH
#define ENGLISH 0
#endif

#if QA
#import "QA.h"
#endif

@interface GPChineseApplication : NSApplication
@end

#if !ENGLISH
static NSDictionary<NSString *, NSString *> *GPLabels;
static NSDictionary<NSString *, NSString *> *GPMessages;
static NSArray<NSString *> *GPFragments;
static BOOL GPRefreshing;

static NSString *GPText(NSString *source) {
    return source.length ? GPLabels[source] : nil;
}

#import "caption.h"
#import "protocol.h"

static void GPLoadCatalog(void) {
    NSURL *url = [NSBundle.mainBundle URLForResource:@"GPLocalization" withExtension:@"plist"];
    if (!url) return;
    NSDictionary *catalog = [NSDictionary dictionaryWithContentsOfURL:url error:NULL];
    if (![catalog[@"text"] isKindOfClass:NSDictionary.class] ||
        ![catalog[@"messages"] isKindOfClass:NSDictionary.class]) return;
    GPLabels = catalog[@"text"];
    GPMessages = catalog[@"messages"];
    // Replace full sentences before shorter fragments in compound alerts.
    GPFragments = [GPMessages.allKeys sortedArrayUsingComparator:
        ^NSComparisonResult(NSString *a, NSString *b) {
            if (a.length == b.length) return [a compare:b options:NSLiteralSearch];
            return a.length > b.length ? NSOrderedAscending : NSOrderedDescending;
        }];
    GPInstallCaptions();
}

static NSString *GPAlertText(NSString *source) {
    NSString *label = GPText(source);
    if (label || source.length < 10 || source.length > 2048) return label;
    NSMutableString *result = nil;
    for (NSString *part in GPFragments) {
        if (!part.length || ![(result ?: source) containsString:part]) continue;
        if (!result) result = [source mutableCopy];
        [result replaceOccurrencesOfString:part withString:GPMessages[part]
                                   options:NSLiteralSearch range:NSMakeRange(0, result.length)];
    }
    return result;
}

static void GPTranslateMenu(NSMenu *menu) {
    for (NSMenuItem *item in menu.itemArray) {
        NSString *title = GPText(item.title);
        if (title && ![item.title isEqualToString:title]) item.title = title;
    }
}

static void GPTranslateHelp(NSTextView *view) {
    NSString *heading = @"A documentation for G*Power is available online:";
    if (view.editable || ![view.string containsString:heading]) return;
    NSTextStorage *storage = view.textStorage;
    // Preserve the vendor's existing link attributes and destinations.
    [storage beginEditing];
    @try {
        for (NSString *line in @[heading, @"Program handling", @"User guide: Analyses by design",
                                 @"User guide: Analyses by distribution", @"User guide: Type of Power Analysis"]) {
            NSRange range = [storage.string rangeOfString:line];
            NSString *label = GPText(line);
            if (range.location != NSNotFound && label)
                [storage replaceCharactersInRange:range withString:label];
        }
    } @finally {
        [storage endEditing];
    }
}

// G*Power uses the legacy NSMatrix and NSDrawer controls in its nib files.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
static void GPTranslateView(NSView *view, BOOL isDialog, BOOL isMainWindow) {
    if (!view || view.hidden) return;

    NSString *label = GPText(view.toolTip);
    if (label) view.toolTip = label;

    // NSPopUpButton is a subclass of NSButton. Update the menu item titles
    // without rebuilding the menu, selecting an item or invoking its action.
    if ([view isKindOfClass:NSPopUpButton.class]) {
        NSPopUpButton *popup = (NSPopUpButton *)view;
        NSString *previous = popup.titleOfSelectedItem;
        GPTranslateMenu(popup.menu);
        if (previous && ![popup.titleOfSelectedItem isEqualToString:previous])
            [popup synchronizeTitleAndSelectedItem];
        return;
    }
    if ([view isKindOfClass:NSButton.class]) {
        NSButton *button = (NSButton *)view;
        label = GPText(button.title);
        if (label) button.title = label;
        label = GPText(button.alternateTitle);
        if (label) button.alternateTitle = label;
        return;
    }
    if ([view isKindOfClass:NSBox.class]) {
        NSBox *box = (NSBox *)view;
        label = GPText(box.title);
        if (label) box.title = label;
        GPTranslateView(box.contentView, isDialog, isMainWindow);
        return;
    }
    if ([view isKindOfClass:NSTextField.class]) {
        NSTextField *field = (NSTextField *)view;
        if (field.editable || field.formatter) return;
        label = isDialog ? GPAlertText(field.stringValue) : GPText(field.stringValue);
        if (label) field.stringValue = label;
        return;
    }
    if ([view isKindOfClass:NSMatrix.class]) {
        for (NSCell *cell in [(NSMatrix *)view cells]) {
            if (![cell isKindOfClass:NSButtonCell.class]) continue;
            label = GPText(cell.title);
            if (label) cell.title = label;
        }
        return;
    }
    if ([view isKindOfClass:NSTableView.class]) {
        for (NSTableColumn *column in [(NSTableView *)view tableColumns]) {
            label = GPText(column.headerCell.stringValue);
            if (label) column.headerCell.stringValue = label;
        }
        return; // Table data belongs to the app.
    }
    if ([view isKindOfClass:NSTabView.class]) {
        for (NSTabViewItem *item in [(NSTabView *)view tabViewItems]) {
            label = GPText(item.label);
            if (label) item.label = label;
        }
    }
    if ([view isKindOfClass:NSTextView.class]) {
        if (isMainWindow) GPTranslateRecord((NSTextView *)view);
        else GPTranslateHelp((NSTextView *)view);
        return;
    }
    for (NSView *child in view.subviews)
        GPTranslateView(child, isDialog, isMainWindow);
}

static void GPRefreshWindows(void) {
    if (!NSThread.isMainThread || GPRefreshing || !GPLabels) return;
    GPRefreshing = YES;
    @try {
        for (NSWindow *window in NSApp.windows) {
            if (!window.visible || [window isKindOfClass:NSSavePanel.class] || !window.contentView)
                continue;
            BOOL panel = [window isKindOfClass:NSPanel.class];
            BOOL modal = window == NSApp.modalWindow;
            if (panel && !window.title.length && !modal && !window.sheetParent) continue;
            if (window.level > NSModalPanelWindowLevel && !modal) continue;
            NSString *label = GPText(window.title);
            if (label) window.title = label;

            BOOL main = [window.title hasPrefix:@"G*Power 3.1"];
            BOOL dialog = panel || modal || window.sheetParent || [window.title containsString:@"错误"];
            GPTranslateView(window.contentView, dialog, main);
            for (NSDrawer *drawer in window.drawers) {
                if (drawer.state == NSDrawerOpenState || drawer.state == NSDrawerOpeningState)
                    GPTranslateView(drawer.contentView, NO, NO);
            }
        }
    } @finally {
        GPRefreshing = NO;
    }
}
#pragma clang diagnostic pop
#endif

@implementation GPChineseApplication
- (void)finishLaunching {
#if !ENGLISH
    GPLoadCatalog();
#endif
    [super finishLaunching];
#if !ENGLISH
    if (GPLabels) {
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        for (NSNotificationName name in @[NSMenuDidBeginTrackingNotification,
                                          NSMenuDidChangeItemNotification,
                                          NSMenuDidAddItemNotification]) {
            [center addObserver:self selector:@selector(gp_menuChanged:) name:name object:nil];
        }
        GPRefreshWindows();
    }
#endif
#if QA
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC),
                   dispatch_get_main_queue(), ^{ runQA(); });
#endif
}

#if !ENGLISH
- (void)gp_menuChanged:(NSNotification *)note {
    if (!NSThread.isMainThread || GPRefreshing || ![note.object isKindOfClass:NSMenu.class])
        return;
    NSMenu *menu = note.object;
    if (menu.supermenu != self.mainMenu &&
        ![note.name isEqualToString:NSMenuDidBeginTrackingNotification]) return;
    GPRefreshing = YES;
    @try {
        GPTranslateMenu(menu);
    } @finally {
        GPRefreshing = NO;
    }
}

- (void)updateWindows {
    GPRefreshWindows();
    [super updateWindows];
}

- (BOOL)sendAction:(SEL)action to:(id)target from:(id)sender {
    BOOL handled = [super sendAction:action to:target from:sender];
    if ([sender isKindOfClass:NSControl.class] || [sender isKindOfClass:NSMenuItem.class])
        GPRefreshWindows();
    return handled;
}
#endif
@end

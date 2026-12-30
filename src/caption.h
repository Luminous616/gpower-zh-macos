#pragma once

#import <objc/runtime.h>
#import <string.h>

// Shared by plot titles and analysis records. Test names can contain a dash.
static NSString *GPHeading(NSString *source) {
    NSRange split = [source rangeOfString:@" - "];
    if (split.location == NSNotFound) return nil;

    NSString *key = [source substringToIndex:split.location];
    if (![key hasSuffix:@" tests"] && ![key isEqualToString:@"Exact"]) return nil;
    NSString *family = GPText(key);
    if (!family) return nil;

    NSString *name = [[source substringFromIndex:NSMaxRange(split)]
                      stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    return [NSString stringWithFormat:@"%@  ·  %@", family, GPText(name) ?: name];
}

typedef NSString *(*GPSymbolFormatter)(id, SEL, NSString *);
static GPSymbolFormatter GPOriginalFormatter;

static NSString *GPChartString(id receiver, SEL selector, NSString *raw) {
    // G*Power also uses this formatter outside the drawing code. Always let
    // the original implementation convert its mathematical notation first.
    NSString *value = GPOriginalFormatter(receiver, selector, raw);
    if (![value isKindOfClass:NSString.class] || !value.length || value.length > 2000 ||
        !NSThread.isMainThread || !NSGraphicsContext.currentContext) return value;

    // These legacy views draw using lockFocus in both supported versions.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    NSString *view = NSStringFromClass(NSView.focusView.class);
#pragma clang diagnostic pop
    if (![view isEqualToString:@"MyPlotView"] &&
        ![view isEqualToString:@"TableHeadView"] &&
        ![view isEqualToString:@"MyTableView"]) return value;

    NSString *title = GPHeading(value);
    if (title) return title;
    if ([value containsString:@"\t"] || [value containsString:@"\n"]) return value;

    if ([value containsString:@" = "]) {
        NSMutableArray<NSString *> *pairs = [NSMutableArray array];
        for (NSString *pair in [value componentsSeparatedByString:@", "]) {
            NSRange equals = [pair rangeOfString:@" = "];
            if (equals.location == NSNotFound) return value;
            NSString *label = [pair substringToIndex:equals.location];
            NSString *result = [pair substringFromIndex:NSMaxRange(equals)];
            [pairs addObject:[NSString stringWithFormat:@"%@ = %@",
                              GPText(label) ?: label, GPText(result) ?: result]];
        }
        return [pairs componentsJoinedByString:@"，"];
    }

    // Keep tick labels and other numeric strings exactly as G*Power drew them.
    if ([value rangeOfCharacterFromSet:NSCharacterSet.letterCharacterSet].location == NSNotFound)
        return value;
    NSString *localized = GPText(value);
    return localized && localized.length <= value.length ? localized : value;
}

static void GPInstallCaptions(void) {
    if (GPOriginalFormatter) return;
    Method method = class_getClassMethod(NSClassFromString(@"Tools"),
                                         NSSelectorFromString(@"TranslateToUnicode:"));
    const char *encoding = method ? method_getTypeEncoding(method) : NULL;
    // Decline to replace an unrecognized signature. This is the 64-bit ABI
    // observed in the Intel and Apple silicon builds of the supported app.
    if (!encoding || strcmp(encoding, "@24@0:8@16") != 0) return;
    GPOriginalFormatter = (GPSymbolFormatter)method_getImplementation(method);
    if (GPOriginalFormatter) method_setImplementation(method, (IMP)GPChartString);
}

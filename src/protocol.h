#pragma once

// Localize the date in a generated record. Keep the record number and time.
static NSString *GPRecordDate(NSString *line) {
    NSArray<NSString *> *parts = [line componentsSeparatedByString:@" -- "];
    if (parts.count != 3 || ![parts[0] hasPrefix:@"["]) return nil;

    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat = @"EEEE, MMMM d, yyyy";
    NSDate *date = [formatter dateFromString:parts[1]];
    if (!date) return nil;
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    formatter.dateFormat = @"yyyy年M月d日 EEEE";
    return [NSString stringWithFormat:@"%@  %@  %@", parts[0],
            [formatter stringFromDate:date], parts[2]];
}

static void GPTranslateRecord(NSTextView *view) {
    if (view.editable || ![view.string hasPrefix:@"["] ||
        ![view.string containsString:@"Analysis:\t"]) return;

    NSTextStorage *storage = view.textStorage;
    NSString *source = [storage.string copy];
    static NSRegularExpression *columns;
    static NSParagraphStyle *layout;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        columns = [NSRegularExpression regularExpressionWithPattern:@"[^\\t\\n\\r]+|\\t{2,}"
                                                           options:0 error:NULL];
        NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
        NSMutableArray<NSTextTab *> *stops = [NSMutableArray array];
        for (NSNumber *x in @[@62, @255, @276]) {
            [stops addObject:[[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentLeft
                                                             location:x.doubleValue options:@{}]];
        }
        style.tabStops = stops;
        style.minimumLineHeight = 16;
        style.lineSpacing = 1;
        layout = [style copy];
    });

    // Work backwards so replacing one label never invalidates later ranges.
    // Keep all numbers as text, including signs, exponents and decimal separators.
    NSArray<NSTextCheckingResult *> *matches =
        [columns matchesInString:source options:0 range:NSMakeRange(0, source.length)];
    [storage beginEditing];
    @try {
        for (NSTextCheckingResult *match in matches.reverseObjectEnumerator) {
            NSString *raw = [source substringWithRange:match.range];
            if ([raw hasPrefix:@"\t"]) {
                [storage replaceCharactersInRange:match.range withString:@"\t"];
                continue;
            }
            NSString *word = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (!word.length) continue;
            NSString *localized = GPText(word);
            if (!localized && [word containsString:@" - "]) localized = GPHeading(word);
            if (!localized && [word hasPrefix:@"["]) localized = GPRecordDate(word);
            if (!localized && [raw hasSuffix:@" "]) localized = word;
            if (localized)
                [storage replaceCharactersInRange:match.range withString:localized];
        }
        [storage addAttribute:NSParagraphStyleAttributeName value:layout
                        range:NSMakeRange(0, storage.length)];
    } @finally {
        [storage endEditing];
    }
}

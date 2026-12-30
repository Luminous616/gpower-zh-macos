#import "Resources.h"

static BOOL GPResourceError(NSError **error, NSString *description) {
    if (error) {
        *error = [NSError errorWithDomain:@"GPowerLocalization.Resources" code:1
                                 userInfo:@{NSLocalizedDescriptionKey: description}];
    }
    return NO;
}

static BOOL GPIsStringMap(id value) {
    if (![value isKindOfClass:NSDictionary.class] || ![value count]) return NO;
    for (id key in value) {
        if (![key isKindOfClass:NSString.class] || ![value[key] isKindOfClass:NSString.class])
            return NO;
    }
    return YES;
}

static BOOL GPWritePlist(id value, NSString *path, NSError **error) {
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:value
        format:NSPropertyListBinaryFormat_v1_0 options:0 error:error];
    return data && [data writeToFile:path options:NSDataWritingAtomic error:error];
}

// Keyed-archive references are opaque in Foundation. Convert just the reference
// through its XML plist form, never the NIB itself. The temporary key prevents
// the XML reader from immediately reconstituting the UID.
static NSUInteger GPIndex(id reference) {
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:reference
        format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL];
    if (!data) return NSNotFound;
    NSString *xml = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    xml = [xml stringByReplacingOccurrencesOfString:@"<key>CF$UID</key>"
                                        withString:@"<key>index</key>"];
    id object = [NSPropertyListSerialization propertyListWithData:
        [xml dataUsingEncoding:NSUTF8StringEncoding] options:0 format:NULL error:NULL];
    if (![object isKindOfClass:NSDictionary.class] || ![object[@"index"] isKindOfClass:NSNumber.class])
        return NSNotFound;
    return [object[@"index"] unsignedIntegerValue];
}

static id GPReference(NSUInteger index) {
    NSData *xml = [NSPropertyListSerialization dataWithPropertyList:@{@"CF$UID": @(index)}
        format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL];
    return [NSPropertyListSerialization propertyListWithData:xml options:0 format:NULL error:NULL];
}

static BOOL GPLocalizeNib(NSString *path, NSDictionary *text, NSError **error) {
    NSData *data = [NSData dataWithContentsOfFile:path options:0 error:error];
    if (!data) return NO;
    // G*Power 3.1.9.7 uses NIBArchive for two windows. Their labels are
    // translated at runtime instead of rewriting the compiled archive.
    if (([path.lastPathComponent isEqualToString:@"Calculator.nib"] ||
         [path.lastPathComponent isEqualToString:@"Test.nib"]) &&
        data.length >= 10 && !memcmp(data.bytes, "NIBArchive", 10)) return YES;

    id root = [NSPropertyListSerialization propertyListWithData:data
        options:NSPropertyListMutableContainers format:NULL error:error];
    if (!root) return NO;
    NSString *invalid = [NSString stringWithFormat:@"无法识别界面资源 %@。", path.lastPathComponent];
    if (![root isKindOfClass:NSDictionary.class] ||
        ![root[@"$archiver"] isEqual:@"NSKeyedArchiver"] ||
        ![root[@"$objects"] isKindOfClass:NSMutableArray.class]) {
        return GPResourceError(error, invalid);
    }
    NSMutableArray *objects = root[@"$objects"];
    NSUInteger count = objects.count;
    // NSLabel on NSNibOutletConnector and NSNibControlConnector names an
    // outlet or selector. Only allow known display fields on known classes.
    NSDictionary *displayKeys = @{
        @"NSButtonCell": @"NSContents", @"NSTextFieldCell": @"NSContents",
        @"NSTableHeaderCell": @"NSContents", @"NSWindowTemplate": @"NSWindowTitle",
        @"NSMenu": @"NSTitle", @"NSMenuItem": @"NSTitle",
        @"NSTabViewItem": @"NSLabel", @"NSClassSwapper": @"NSLabel"
    };
    NSUInteger i = 0;
    for (; i < count; ++i) {
        @autoreleasepool {
            id node = objects[i];
            if (![node isKindOfClass:NSMutableDictionary.class] || !node[@"$class"]) continue;
            if (!(node[@"NSContents"] || node[@"NSWindowTitle"] || node[@"NSTitle"] ||
                  (node[@"NSLabel"] && node[@"NSTabView"]))) continue;
            NSUInteger cls = GPIndex(node[@"$class"]);
            if (cls >= count || ![objects[cls] isKindOfClass:NSDictionary.class] ||
                ![objects[cls][@"$classname"] isKindOfClass:NSString.class])
                break;
            NSString *key = displayKeys[objects[cls][@"$classname"]];
            if (!key || !node[key]) continue;
            NSUInteger index = GPIndex(node[key]);
            if (index >= count) break;
            if (![objects[index] isKindOfClass:NSString.class]) continue;
            NSString *translation = text[objects[index]];
            if (!translation) continue;
            // Append rather than overwriting an existing string. A label and
            // an internal identifier can point to the same archive entry.
            id reference = GPReference(objects.count);
            if (!reference || [reference isKindOfClass:NSDictionary.class] ||
                GPIndex(reference) != objects.count) break;
            node[key] = reference;
            [objects addObject:translation];
        }
    }
    // Construct the caller's NSError outside the per-node autorelease pool.
    if (i < count || objects.count == count) return GPResourceError(error, invalid);
    return GPWritePlist(root, path, error);
}

BOOL GPLocalizeResources(NSString *resDir, NSString *dictionaryPath, NSError **error) {
    NSData *data = [NSData dataWithContentsOfFile:dictionaryPath options:0 error:error];
    if (!data) return NO;
    id dictionary = [NSJSONSerialization JSONObjectWithData:data options:0 error:error];
    if (!dictionary) return NO;
    if (![dictionary isKindOfClass:NSDictionary.class] || !GPIsStringMap(dictionary[@"text"]) ||
        !GPIsStringMap(dictionary[@"messages"])) {
        return GPResourceError(error, @"中文翻译词典格式错误。");
    }

    NSArray *nibs = @[@"Base.lproj/MainMenu.nib", @"Base.lproj/Plotfenster.nib",
                      @"Base.lproj/GLM-Explorer.nib", @"Base.lproj/MeanCovMatrixEffHotelling.nib",
                      @"Base.lproj/Test.nib", @"Calculator.nib", @"MeanCovMatrixEff.nib"];
    for (NSString *nib in nibs) {
        if (!GPLocalizeNib([resDir stringByAppendingPathComponent:nib], dictionary[@"text"], error))
            return NO;
    }
    return GPWritePlist(@{@"text": dictionary[@"text"], @"messages": dictionary[@"messages"]},
                        [resDir stringByAppendingPathComponent:@"GPLocalization.plist"], error);
}

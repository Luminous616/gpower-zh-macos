// Only the two known, signed G*Power distributions are supported. The UI
// constants below are shared between Cocoa's menu controller and its views.
#import "Edition.h"
#import <CommonCrypto/CommonDigest.h>
#import <mach-o/fat.h>
#import <arpa/inet.h>
#import <mach-o/loader.h>

NSString *GPSHA256(NSData *data) {
    if (!data || data.length > UINT32_MAX) return nil;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *s = [NSMutableString string];
    for (NSUInteger i = 0; i < sizeof digest; ++i) [s appendFormat:@"%02x", digest[i]];
    return s;
}

typedef struct {
    cpu_type_t cpu;
    uint32_t code, length, constants, count, labels, limit;
    const char *hash;
} Layout;

static const Layout mac6[] = {
    {CPU_TYPE_X86_64, 7632, 2348126, 2906744, 375, 4096, 7632,
     "2b45ae0745d64c22772b12889bd880fa477e4aa2c79e8ece353de030934177c9"}
};
static const Layout mac7[] = {
    {CPU_TYPE_X86_64, 3496, 2259020, 2492296, 376, 0x254600, 0x255000,
     "7cd71b72b4860bccacc808330922a0a08b00c591a5d694f1e6ce8f15c34ef531"},
    {CPU_TYPE_ARM64, 3744, 1901264, 2176504, 376, 0x207200, 0x208000,
     "02d575b8bd90cf9aef3954adc0aca5ba1249670d0c494cfb744b3d87dff21b41"}
};

static BOOL allZero(const uint8_t *p, size_t size) {
    for (size_t i = 0; i < size; ++i) if (p[i]) return NO;
    return YES;
}

static BOOL applyLabels(uint8_t *p, Layout layout) {
    NSDictionary *titles = @{
        @"File": @"文件", @"Edit": @"编辑", @"critical ": @"临界值 ",
        @"New": @"新建", @"Load": @"打开", @"Close": @"关闭", @"Print": @"打印",
        @"Save distributions plot": @"保存分布图…", @"Print distributions plot": @"打印分布图…",
        @"Save protocol": @"保存分析记录…", @"Print protocol": @"打印分析记录…",
        @"Save x-y plot": @"保存 X-Y 图…", @"Print x-y plot": @"打印 X-Y 图…",
        @"Close plot window": @"关闭绘图窗口", @"New calculator file": @"新建计算文件",
        @"Load calculator protocol": @"载入计算记录…", @"Save calculator protocol": @"保存计算记录…",
        @"Close calculator window": @"关闭计算器窗口",
        @"Copy distributions plot": @"拷贝分布图", @"Copy x-y plot": @"拷贝 X-Y 图",
        @"Central and noncentral distributions": @"中心分布与非中心分布",
        @"Protocol of power analyses": @"功效分析记录"
    };
    NSMutableSet *seen = [NSMutableSet set];
    NSUInteger location = layout.labels;
    const uint64_t base = 0x100000000;
    for (uint32_t i = 0; i < layout.count; ++i) {
        uint64_t *item = (uint64_t *)(p + layout.constants + i * 32);
        if (item[1] != 1992 || item[2] < base || item[2] - base >= layout.constants ||
            item[3] > layout.constants - (item[2] - base)) continue;
        NSString *key = [[NSString alloc] initWithBytes:p + (item[2] - base)
                                                 length:item[3] encoding:NSUTF8StringEncoding];
        NSString *value = key ? titles[key] : nil;
        if (!value) continue;
        NSData *utf16 = [value dataUsingEncoding:NSUTF16LittleEndianStringEncoding];
        if (location + utf16.length + 2 > layout.limit ||
            !allZero(p + location, utf16.length + 2)) return NO;
        memcpy(p + location, utf16.bytes, utf16.length);
        item[1] = 2000; // constant NSString containing UTF-16
        item[2] = base + location;
        item[3] = value.length;
        location += utf16.length + 2;
        [seen addObject:key];
    }
    return seen.count == titles.count;
}

static BOOL process(NSMutableData *data, BOOL universal, BOOL build, BOOL english) {
    if (data.length < 4096) return NO;
    uint8_t *bytes = data.mutableBytes;
    struct fat_header *fat = (void *)bytes;
    if (universal && (fat->magic != FAT_CIGAM || ntohl(fat->nfat_arch) != 2)) return NO;
    struct fat_arch *arches = (void *)(fat + 1);
    for (int i = 0; i < (universal ? 2 : 1); ++i) {
        Layout layout = universal ? mac7[i] : mac6[i];
        NSUInteger offset = universal ? ntohl(arches[i].offset) : 0;
        NSUInteger size = universal ? ntohl(arches[i].size) : data.length;
        if (offset + size > data.length || (offset % 8) ||
            size < layout.constants + layout.count * 32) return NO;
        uint8_t *p = bytes + offset;
        struct mach_header_64 *header = (void *)p;
        if (header->magic != MH_MAGIC_64 || header->cputype != layout.cpu) return NO;
        NSData *code = [NSData dataWithBytes:p + layout.code length:layout.length];
        if (![GPSHA256(code) isEqualToString:@(layout.hash)]) return NO;
        if (!build) continue;

        // The paired UI module always lives inside this copy of the app.
        const char name[] = "@executable_path/../Frameworks/ZH.dylib";
        struct dylib_command command = {0};
        command.cmd = LC_LOAD_DYLIB;
        command.cmdsize = sizeof command + sizeof name;
        command.dylib.name.offset = sizeof command;
        command.dylib.current_version = command.dylib.compatibility_version = 0x10000;
        size_t start = sizeof *header + header->sizeofcmds;
        if (command.cmdsize != 64 || start + command.cmdsize > MIN(layout.labels,layout.code) ||
            !allZero(p + start, command.cmdsize)) return NO;
        memcpy(p + start, &command, sizeof command);
        memcpy(p + start + sizeof command, name, sizeof name);
        header->ncmds++;
        header->sizeofcmds += command.cmdsize;
        if (!english && !applyLabels(p, layout)) return NO;
    }
    return YES;
}

BOOL GPPrepareEdition(NSString *file, NSString *version, BOOL english, NSError **error) {
    NSMutableData *data = [NSMutableData dataWithContentsOfFile:file options:0 error:error];
    if (!data) return NO;
    NSDictionary *expected = @{
        @"3.1.9.7": @"d6200d8886060f80f6254a679db469eebe0ed640ab24b5c7c38a1c16074d39f6",
        @"3.1.9.6": @"3a150119b9666ed715e1316001e9a3eaabddccff39d5d0bd7b80d3aa57572be4"
    };
    if (![GPSHA256(data) isEqualToString:expected[version]] ||
        !process(data, [version isEqual:@"3.1.9.7"], YES, english)) {
        if (error) *error = [NSError errorWithDomain:@"GPowerZh" code:2 userInfo:@{
            NSLocalizedDescriptionKey: @"原版文件与支持的版本不匹配。请使用官网原版。"}];
        return NO;
    }
    return [data writeToFile:file options:NSDataWritingAtomic error:error];
}

BOOL GPVerifyCode(NSString *file, NSString *version) {
    return process([NSMutableData dataWithContentsOfFile:file], [version isEqual:@"3.1.9.7"], NO, NO);
}

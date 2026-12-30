#import <Cocoa/Cocoa.h>
#import "Installer.h"
#import "Resources.h"
#import "Edition.h"
#import <unistd.h>

#ifndef ENGLISH
#define ENGLISH 0
#endif
#ifndef QA
#define QA 0
#endif

static NSString *const archiveURL = @"https://www.psychologie.hhu.de/fileadmin/redaktion/"
    "Fakultaeten/Mathematisch-Naturwissenschaftliche_Fakultaet/Psychologie/AAP/gpower/GPowerMac_3.1.9.7.zip";
static NSString *const archiveSHA = @"c3b9e7eb484eabd540b72975c24cccfecfe743f5e3e46e903acb615379d59bad";
static NSString *const originRequirement =
    @"=anchor apple generic and identifier \"gpower\" and certificate leaf[subject.OU] = \"EV3M3S93N9\"";

static BOOL fail(NSError **error, NSString *reason) {
    if (error) *error = [NSError errorWithDomain:@"GPowerZh" code:1
                                       userInfo:@{NSLocalizedDescriptionKey:reason}];
    return NO;
}

static NSString *join(NSString *dir, NSString *name) {
    return [dir stringByAppendingPathComponent:name];
}

static BOOL run(NSString *path, NSArray<NSString *> *args, NSString *failure, NSError **error) {
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:path];
    task.arguments = args;
    if (![task launchAndReturnError:error]) return NO;
    [task waitUntilExit];
    return task.terminationStatus == 0 || fail(error, failure);
}

// Read and write the data forks only. Finder metadata on files synced with
// iCloud is not part of an application's signed resources.
static BOOL copyTree(NSString *from, NSString *to, NSError **error) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSDictionary *attr = [fm attributesOfItemAtPath:from error:error];
    if (!attr) return NO;
    if ([attr.fileType isEqual:NSFileTypeDirectory]) {
        if (![fm createDirectoryAtPath:to withIntermediateDirectories:NO attributes:nil error:error]) return NO;
        NSArray *names = [fm contentsOfDirectoryAtPath:from error:error];
        if (!names) return NO;
        for (NSString *name in names) {
            if ([name isEqual:@".DS_Store"]) continue;
            if (!copyTree(join(from,name),join(to,name),error)) return NO;
        }
        return YES;
    }
    if (![attr.fileType isEqual:NSFileTypeRegular] || attr.fileSize > 16000000)
        return fail(error, @"原版应用中存在无法识别的文件。");
    NSData *data = [NSData dataWithContentsOfFile:from options:0 error:error];
    if (![data writeToFile:to options:NSDataWritingWithoutOverwriting error:error]) return NO;
    if (attr.filePosixPermissions & 0111)
        return [fm setAttributes:@{NSFilePosixPermissions:@0755} ofItemAtPath:to error:error];
    return YES;
}

static BOOL verify(NSString *path, BOOL original, NSError **error) {
    NSMutableArray *args = [@[@"--verify",@"--strict",@"--deep",@"--all-architectures"] mutableCopy];
    if (original) [args addObjectsFromArray:@[@"-R",originRequirement]];
    [args addObject:path];
    return run(@"/usr/bin/codesign",args,original ?
        @"未能验证 G*Power 原版签名。请使用官方原版。" : @"未能验证中文版的本地签名。",error);
}

static BOOL signCopy(NSString *path, NSError **error) {
    return run(@"/usr/bin/codesign",@[@"--force",@"--sign",@"-",@"--timestamp=none",path],
               @"本地签名失败。请检查可用空间及系统版本。",error);
}

static BOOL prepare(NSString *source, NSString *parent, NSString *tmp,
                    void (^progress)(NSString *), NSString **installedPath, NSError **error) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *original = join(tmp,@"G*Power.app");
    if (!source) {
        progress(@"正在从 HHU 官网下载 G*Power 3.1.9.7…");
        NSString *archive = join(tmp,@"original.zip");
        if (!run(@"/usr/bin/curl",@[@"-q",@"--fail",@"--silent",@"--show-error",
                 @"--proto",@"=https",@"--max-time",@"90",@"--connect-timeout",@"20",
                 @"--max-filesize",@"12000000",@"--output",archive,archiveURL],
                 @"官网下载失败。请检查网络，或选择已下载的原版。",error)) return NO;
        if (![GPSHA256([NSData dataWithContentsOfFile:archive]) isEqual:archiveSHA])
            return fail(error,@"官网压缩包校验失败。文件可能已更新，请查看项目的最新发布。");
        if (!run(@"/usr/bin/ditto",@[@"-x",@"-k",archive,tmp],@"无法展开原版压缩包。",error)) return NO;
    } else {
        progress(@"正在读取本地原版…");
        if (![[source.pathExtension lowercaseString] isEqual:@"app"] ||
            ![fm fileExistsAtPath:join(source,@"Contents/MacOS/G*Power")])
            return fail(error,@"请选择原版 G*Power.app。");
        if (!copyTree(source,original,error)) return NO;
    }
    progress(@"正在校验原版签名和版本…");
    if (!verify(original,YES,error)) return NO;
    NSString *base = join(original,@"Contents");
    NSMutableDictionary *info = [NSMutableDictionary dictionaryWithContentsOfFile:join(base,@"Info.plist")];
    NSString *version = info[@"CFBundleShortVersionString"];
    if (!([version isEqual:@"3.1.9.7"] || [version isEqual:@"3.1.9.6"]) ||
        ![info[@"CFBundleExecutable"] isEqual:@"G*Power"])
        return fail(error,@"仅支持 G*Power for Mac 3.1.9.7 和 3.1.9.6 官方原版。");

    NSString *name = QA ? (ENGLISH ? @"GPTestEN" : @"GPTestZH") : @"GPower 中文版";
    // Keep the earlier local 3.1.9.6 edition available when upgrading.
    NSString *currentInfo = join(parent,@"GPower 中文版.app/Contents/Info.plist");
    NSDictionary *previous = [NSDictionary dictionaryWithContentsOfFile:currentInfo];
    if (!QA && [version isEqual:@"3.1.9.7"] &&
        [previous[@"CFBundleShortVersionString"] isEqual:@"3.1.9.6"] &&
        [@[@"local.gpower.zhHans",@"io.github.luminous616.gpower.zh"]
            containsObject:previous[@"CFBundleIdentifier"]]) name = @"GPower 中文版 3.1.9.7";
    NSString *appName = [name stringByAppendingString:@".app"];
    NSString *app = join(tmp,appName);
    NSString *dest = join(parent,appName);
    NSString *bundleID = QA ? [@"io.github.gpower.test." stringByAppendingString:name]
                            : @"io.github.luminous616.gpower.zh";
    if ([name hasSuffix:@"3.1.9.7"]) bundleID = [bundleID stringByAppendingString:@".v7"];
    if ([fm fileExistsAtPath:dest]) {
        return fail(error, [NSString stringWithFormat:
            @"目标位置已有 %@。如需重新安装，请先退出并将旧副本移到其他位置。",appName]);
    }
    progress(@"正在生成独立的应用副本…");
    NSString *contents = join(app,@"Contents");
    NSString *frameworks = join(contents,@"Frameworks");
    if (![fm createDirectoryAtPath:frameworks withIntermediateDirectories:YES attributes:nil error:error]) return NO;
    for (NSString *part in @[@"Resources",@"MacOS",@"PkgInfo"])
        if (!copyTree(join(base,part),join(contents,part),error)) return NO;

    NSString *resources = join(contents,@"Resources");
    NSString *exe = join(join(contents,@"MacOS"),name);
    NSString *lib = join(frameworks,@"ZH.dylib");
    NSString *own = NSBundle.mainBundle.bundlePath;
    if (![fm moveItemAtPath:join(contents,@"MacOS/G*Power") toPath:exe error:error] ||
        !GPPrepareEdition(exe,version,ENGLISH,error) ||
        ![fm setAttributes:@{NSFilePosixPermissions:@0755} ofItemAtPath:exe error:error] ||
        !copyTree(join(own,@"Contents/Frameworks/ZH.dylib"),lib,error)) return NO;
    [info addEntriesFromDictionary:@{
        @"CFBundleIdentifier":bundleID, @"CFBundleName":name, @"CFBundleDisplayName":name,
        @"CFBundleExecutable":name, @"NSPrincipalClass":@"GPChineseApplication",
        @"LSMinimumSystemVersion":@"12.0", @"GPTranslationVersion":@"1.0.0"
    }];
    if (!ENGLISH) {
        progress(@"正在汉化菜单、图表和参数…");
        info[@"CFBundleDevelopmentRegion"] = @"zh-Hans";
        info[@"CFBundleLocalizations"] = @[@"zh-Hans"];
        NSString *catalog = join(own,@"Contents/Resources/Localizable.json");
        if (!GPLocalizeResources(resources,catalog,error)) return NO;
        NSString *zh = join(resources,@"zh-Hans.lproj");
        if (![fm createDirectoryAtPath:zh withIntermediateDirectories:YES attributes:nil error:error]) return NO;
        if (![@{@"CFBundleDisplayName":name} writeToURL:
              [NSURL fileURLWithPath:join(zh,@"InfoPlist.strings")] error:error]) return NO;
    }
    if (![info writeToURL:[NSURL fileURLWithPath:join(contents,@"Info.plist")] error:error]) return NO;
    progress(@"正在验证本地签名与计算代码…");
    if (!signCopy(lib,error) || !signCopy(app,error) || !verify(app,NO,error)) return NO;
    if (!GPVerifyCode(exe,version)) return fail(error,@"代码段校验失败，已停止安装。");
    if (![fm createDirectoryAtPath:parent withIntermediateDirectories:YES attributes:nil error:error]) return NO;
    if (![fm moveItemAtPath:app toPath:dest error:error]) return NO;
    *installedPath = dest;
    return YES;
}

BOOL GPInstall(NSString *source, NSString *parent, void (^progress)(NSString *),
               NSString **installedPath, NSError **error) {
    if (geteuid() == 0) return fail(error,@"请直接以当前用户身份运行，无需 sudo。");
    NSString *tmp = join(NSTemporaryDirectory(),NSUUID.UUID.UUIDString);
    NSFileManager *fm = NSFileManager.defaultManager;
    if (![fm createDirectoryAtPath:tmp withIntermediateDirectories:NO
                        attributes:@{NSFilePosixPermissions:@0700} error:error]) return NO;
    @try {
        return prepare(source,parent ?: join(NSHomeDirectory(),@"Applications"),tmp,progress,installedPath,error);
    } @finally {
        [fm removeItemAtPath:tmp error:NULL];
    }
}

int main(int argc, const char *argv[] __attribute__((unused))) {
    @autoreleasepool {
        NSArray<NSString *> *args = NSProcessInfo.processInfo.arguments;
        if (argc == 1 || [args[1] hasPrefix:@"-psn_"]) return GPRunInstallerUI();
        if (![args[1] isEqual:@"--install"] || argc > 4) {
            fprintf(stderr,"Usage: GPowerZH --install [official|/path/to/G*Power.app] [output directory]\n");
            return 2;
        }
        NSString *source = argc > 2 && ![args[2] isEqual:@"official"] ? args[2] : nil;
        NSString *parent = argc > 3 ? args[3] : nil;
        NSError *error = nil;
        NSString *out = nil;
        BOOL ok = GPInstall(source,parent,^(NSString *msg){fprintf(stderr,"%s\n",msg.UTF8String);},&out,&error);
        if (!ok) {
            fprintf(stderr,"%s\n",(error.localizedDescription ?: @"安装未完成。").UTF8String);
            return 1;
        }
        puts(out.fileSystemRepresentation);
        return 0;
    }
}

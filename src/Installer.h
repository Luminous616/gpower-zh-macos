#import <Foundation/Foundation.h>

int GPRunInstallerUI(void);
BOOL GPInstall(NSString *source, NSString *parent, void (^progress)(NSString *),
               NSString **installedPath, NSError **error);

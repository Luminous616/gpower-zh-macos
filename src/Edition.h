#import <Foundation/Foundation.h>

NSString *GPSHA256(NSData *data);
BOOL GPPrepareEdition(NSString *file, NSString *version, BOOL english, NSError **error);
BOOL GPVerifyCode(NSString *file, NSString *version);

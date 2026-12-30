#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Localize the Resources directory of a disposable, verified copy of G*Power.
BOOL GPLocalizeResources(NSString *resDir, NSString *dictionaryPath,
                         NSError * _Nullable * _Nullable error);

NS_ASSUME_NONNULL_END

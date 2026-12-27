#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface VoiceSession : NSObject
- (nullable instancetype)initWithFolder:(NSURL *)folder;
- (nullable NSData *)render:(NSArray<NSString *> *)lines
                     voice:(NSString *)voice
                     speed:(float)speed
                    starts:(NSMutableArray<NSNumber *> *)starts;
@end

NS_ASSUME_NONNULL_END

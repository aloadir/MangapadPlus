#import "MPSources.h"

NSString *MPEdition(NSDictionary *book);
NSString *MPDownloadKey(NSDictionary *ch);
@interface MPDownloads : NSObject
@property(readonly) NSArray *jobs;
@property(readonly) BOOL paused;
@property(readonly) BOOL diskError;
@property(readonly) BOOL removing;
- (unsigned long long)downloadBytes;
- (void)recount;
- (instancetype)initForProbe:(MPSources *)sources settings:(NSDictionary *)settings;
- (void)discardProbe:(dispatch_block_t)done;
+ (void)clearAbandonedProbes;
- (void)removeJobs:(NSArray *)jobs completion:(void (^)(NSUInteger failures))completion;
- (instancetype)initWithStore:(MPStore *)store sources:(MPSources *)sources;
- (NSDictionary *)job:(NSDictionary *)ch;
- (NSArray *)saved:(NSDictionary *)book;
- (MPPages *)local:(NSDictionary *)ch;
- (NSUInteger)add:(NSArray *)chapters book:(NSDictionary *)book;
- (void)pause:(BOOL)paused;
- (void)retry:(NSDictionary *)job;
- (void)remove:(NSDictionary *)job;
- (void)start;
@end

@interface MPUpdates : NSObject
@property(readonly) BOOL checking;
@property(readonly) NSUInteger failures,total,position,found;
- (instancetype)initWithStore:(MPStore *)store sources:(MPSources *)sources;
- (void)check:(BOOL)manual;
- (void)clear;
- (void)read;
- (void)accept:(NSArray *)chapters book:(NSDictionary *)book;
@end

#import "MPCore.h"

// Calls and completions run on the main queue. Catalog page numbers start at 1.
typedef NS_ENUM(NSInteger, MPOperation) { MPCatalog, MPDetails, MPChapters, MPImages };
@protocol MPProvider <NSObject>
@property(readonly,copy) NSString *source;
@property(readonly,copy) NSString *home;
@property(readonly,copy) NSArray *languages;
- (MPTask *)request:(MPOperation)operation value:(NSString *)value order:(NSString *)order
               page:(NSUInteger)page language:(NSString *)lang reply:(MPReply)reply;
@end

typedef void (^MPResult)(NSString *source, NSDictionary *page, NSInteger error);
@interface MPSources : NSObject
@property(readonly) NSArray *ordered;
- (instancetype)initWithStore:(MPStore *)store dex:(MPDex *)dex;
- (id<MPProvider>)provider:(NSString *)source;
- (NSArray *)diagnosticSources:(NSArray *)candidates includeVerified:(BOOL)all;
- (NSArray *)displayRowsForProbe:(MPTask *)task;
- (NSDictionary *)settings:(NSString *)source;
- (void)configure:(NSString *)source enabled:(BOOL)enabled language:(NSString *)lang priority:(NSInteger)priority;
- (MPTask *)search:(NSString *)text order:(NSString *)order source:(NSString *)source
              page:(NSUInteger)page result:(MPResult)result complete:(dispatch_block_t)complete;
- (unsigned long long)cacheBytes;
- (BOOL)unavailable:(NSString *)source;
- (MPTask *)test:(NSString *)source decode:(void (^)(NSData *,dispatch_block_t,dispatch_block_t))decode reply:(MPReply)reply;
- (MPTask *)test:(NSString *)source full:(BOOL)full progress:(void (^)(NSUInteger,NSUInteger))progress decode:(void (^)(NSData *,dispatch_block_t,dispatch_block_t))decode reply:(MPReply)reply;
// With a book and chapter, diagnose only that selection. Otherwise exercise all compatibility stages.
- (MPTask *)compatibility:(NSString *)sid book:(NSDictionary *)book chapter:(NSDictionary *)chapter
    status:(void (^)(NSString *,NSUInteger,NSUInteger,NSUInteger))status
    decode:(void (^)(NSData *,dispatch_block_t,dispatch_block_t))decode reply:(MPReply)reply;
- (void)clearCache:(NSString *)source;
- (void)select:(NSDictionary *)edition forLibraryKey:(NSString *)key;
- (NSDictionary *)editions:(NSString *)key;
- (MPPages *)pages:(NSDictionary *)chapter;
@end

@interface MPPages (Online)
- (instancetype)initWithProvider:(id<MPProvider>)provider http:(MPHTTP *)http chapter:(NSDictionary *)chapter;
@end
NSString *MPCubariKey(NSString *url);
NSString *MPRoute(NSString *source, NSString *home, MPOperation op, NSString *value,
                  NSString *order, NSUInteger page, NSString *language);
id MPParse(NSString *source, NSString *address, MPOperation op, NSString *value,
           NSString *language, NSData *data, NSInteger *error);

NSDictionary *MPCandidateURLs(void);
NSUInteger MPCatalogCount(NSData *data,BOOL jsonAPI);

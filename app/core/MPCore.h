#import <Foundation/Foundation.h>
#import "MPLog.h"
#import <dispatch/dispatch.h>

NSArray *MPModes(void);
NSString *MPText(id value);
NSString *MPKey(NSDictionary *chapter);
NSArray *MPSorted(NSArray *chapters);
NSDictionary *MPNext(NSArray *chapters, NSDictionary *current);
NSDictionary *MPNeighbor(NSArray *ordered,NSDictionary *current,BOOL forward);
NSDictionary *MPContinue(NSArray *ordered,NSString *last,NSDictionary *progress);
NSArray *MPUnreadBatch(NSArray *ordered,NSDictionary *start,NSDictionary *progress,NSSet *busy,NSUInteger limit,BOOL all);
NSArray *MPMarkRange(NSArray *ordered,NSDictionary *selected,BOOL through);
BOOL MPMarkChapters(NSDictionary *state,NSString *book,NSArray *rows,NSDictionary *selected,BOOL read);
BOOL MPImage(NSString *path);
BOOL MPIsPDF(NSString *path);
BOOL MPBookFile(NSString *path);
BOOL MPArchive(NSString *path);
NSComparisonResult MPFileOrder(NSString *a,NSString *b);
NSArray *MPFolder(NSString *path);
NSString *MPImport(NSString *source,NSString *folder);
NSData *MPFirstPage(NSString *path);
NSArray *MPAppLanguages(void);
NSArray *MPAppLanguageNames(void);
NSString *MPDetectLanguage(NSArray *preferred);
NSDictionary *MPStrings(NSString *code);
NSString *MPTranslate(NSString *code, NSString *en, NSString *pt);
NSString *MPMessage(NSString *lang, NSInteger code);
NSArray *MPLanguages(NSArray *values);

// Main-queue cache. Costs approximate decoded pixels or serialized metadata.
@interface MPTrackedCache : NSObject
@property NSUInteger totalCostLimit,countLimit;
- (id)objectForKey:(NSString *)key;
- (void)setObject:(id)value forKey:(NSString *)key cost:(NSUInteger)cost;
- (void)removeAllObjects;
- (unsigned long long)estimatedBytes;
@end

@interface MPStore : NSObject
@property(readonly) NSString *root;
@property(readonly) NSMutableDictionary *state;
- (instancetype)initWithRoot:(NSString *)root;
- (void)changed;
- (NSString *)modeForSeries:(NSString *)key longStrip:(BOOL)strip;
- (BOOL)saveMode:(NSString *)mode shifted:(BOOL)shift series:(NSString *)key;
- (BOOL)saveBlanks:(NSArray *)pages chapter:(NSString *)key;
- (BOOL)flush;
- (BOOL)clearFileRecents;
- (NSInteger)resumeFile:(NSString *)key count:(NSInteger)count;
- (BOOL)clearTemporaryFiles;
- (BOOL)removeLibraryKey:(NSString *)key;
- (BOOL)saveCover:(NSData *)data key:(NSString *)key;
- (NSData *)coverForKey:(NSString *)key;
- (void)deleteCover:(NSString *)key;
- (unsigned long long)temporaryBytes:(BOOL *)complete;
- (BOOL)saveList:(NSArray *)items key:(NSString *)key;
- (NSArray *)listForKey:(NSString *)key;
- (void)record:(NSString *)key page:(NSInteger)page count:(NSInteger)count;
- (void)move:(NSString *)oldPath to:(NSString *)newPath;
@end

NSString *MPSeriesName(NSString *filename);
NSArray *MPGroupPlan(NSArray *rows);
NSDictionary *MPGroupSummary(NSString *folder,NSArray *rows,NSDictionary *progress);
NSString *MPGroupRoot(MPStore *store);
BOOL MPGroupFiles(MPStore *store,NSArray *paths,NSString *name);
BOOL MPUngroup(MPStore *store,NSString *path);
NSString *MPRenameLocal(MPStore *store,NSString *path,NSString *name);
BOOL MPDeleteLocal(MPStore *store,NSString *path);

typedef void (^MPReply)(id value, NSInteger error);
@interface MPTask : NSObject
@property(atomic) BOOL cancelled;
- (void)cancel;
@end
@interface MPHTTP : NSObject
- (instancetype)initWithCA:(NSString *)path;
- (MPTask *)get:(NSString *)url priority:(NSInteger)priority jsonBody:(NSDictionary *)body reply:(MPReply)reply;
@end

@interface MPDex : NSObject
@property(copy) NSArray *languages;
@property(copy) NSString *language;
@property(readonly) MPHTTP *http;
- (instancetype)initWithHTTP:(MPHTTP *)http;
- (MPTask *)search:(NSString *)query order:(NSString *)order offset:(NSUInteger)offset reply:(MPReply)reply;
- (MPTask *)series:(NSString *)ident reply:(MPReply)reply;
- (MPTask *)feed:(NSString *)ident offset:(NSUInteger)offset reply:(MPReply)reply;
- (MPTask *)recent:(NSString *)ident reply:(MPReply)reply;
- (MPTask *)manifest:(NSString *)chapter reply:(MPReply)reply;
@end

@interface MPPages : NSObject
@property BOOL downloading;
- (NSString *)revision;
- (instancetype)initWithDex:(MPDex *)dex chapter:(NSString *)ident saver:(BOOL)saver;
- (instancetype)initWithPath:(NSString *)path;
- (NSUInteger)indexOfFile:(NSString *)name;
- (MPTask *)prepare:(MPReply)reply;
- (MPTask *)page:(NSUInteger)index reply:(MPReply)reply;
@end

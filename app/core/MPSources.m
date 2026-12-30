#include <string.h>
#import "MPSources.h"

@interface MPChain : MPTask
@property(strong) MPTask *child;
@end
@implementation MPChain
- (void)cancel { [super cancel]; [self.child cancel]; }
@end

@interface MPSite : NSObject <MPProvider>
@property(copy) NSString *source;
@property(copy) NSString *home;
@property(copy) NSArray *languages;
@property(strong) MPDex *dex;
@property(strong) MPStore *store;
@property(strong) MPTrackedCache *cache;
@property NSUInteger generation;
@end

static dispatch_queue_t parserQueue(void) {
    static dispatch_once_t once;
    static dispatch_queue_t queue;
    dispatch_once(&once, ^{queue=dispatch_queue_create("io.github.mangapadplus.parse",DISPATCH_QUEUE_SERIAL);});
    return queue;
}

@implementation MPSite
- (MPTask *)request:(MPOperation)op value:(NSString *)key order:(NSString *)order
               page:(NSUInteger)page language:(NSString *)lang reply:(MPReply)reply {
    NSDictionary *options=self.store.state[@"settings"][@"sources"][self.source];
    lang=lang.length?lang:options[@"language"];
    if(![self.languages containsObject:lang]) lang=self.languages.firstObject;
    if(![options[@"enabled"] boolValue] || page<1 || page>10000) {
        MPTask *t=[MPTask new];
        dispatch_async(dispatch_get_main_queue(),^{if(!t.cancelled) reply(nil,-8);});
        return t;
    }
    NSTimeInterval start=[NSDate timeIntervalSinceReferenceDate];
    MPReply deliver=^(id result,NSInteger error) {
        NSMutableDictionary *prefs=self.store.state[@"settings"][@"sources"][self.source];
        NSString *stage=@[@"catalog",@"details",@"chapters",@"imageList"][op];
        NSMutableDictionary *checks=[prefs[@"checks"] mutableCopy]?:[NSMutableDictionary dictionary];
        checks[stage]=@{@"ms":@(MAX(0,(NSInteger)(([NSDate timeIntervalSinceReferenceDate]-start)*1000))),@"error":@(error),@"time":@([NSDate date].timeIntervalSince1970)};
        prefs[@"checks"]=checks;
        if(error||MPVerbose()) {
            id items=[result isKindOfClass:NSDictionary.class]?result[@"items"]:result;
            MPEvent(self.source,@"Source",error,[NSString stringWithFormat:@"%@ count=%@ %@ms",stage,
                [items isKindOfClass:NSArray.class]?@([items count]):@"-",checks[stage][@"ms"]]);
        }
        if(op==MPCatalog) {
            if(error==403||error==451||error==-9||error==-3||error==410)
                prefs[@"pauseUntil"]=@([NSDate date].timeIntervalSince1970+900);
            if(!error) [prefs removeObjectForKey:@"pauseUntil"];
        }
        prefs[@"lastError"]=@(error);
        if(!error) prefs[@"lastSuccess"]=@([NSDate date].timeIntervalSince1970);
        [self.store changed];
        reply(result,error);
    };
    if([self.source isEqual:@"md"]) {
        MPReply normalized=^(id raw,NSInteger error) {
            if(error || op==MPImages) { deliver(raw,error); return; }
            NSMutableDictionary *record=[raw mutableCopy];
            if(op==MPDetails) record[@"source"]=@"md";
            else {
                NSMutableArray *items=[NSMutableArray array];
                for(NSDictionary *d in raw[@"items"]) {
                    NSMutableDictionary *m=[d mutableCopy]; m[@"source"]=@"md"; [items addObject:m];
                }
                NSUInteger end=(page-1)*(op==MPChapters?500:30)+[raw[@"received"] unsignedIntegerValue];
                record[@"items"]=items;
                record[@"hasMore"]=@(items.count && end<MIN(10000,[raw[@"total"] unsignedIntegerValue]));
            }
            deliver(record,0);
        };
        self.dex.languages=([options[@"customLanguage"] boolValue]?@[lang]:MPLanguages(self.store.state[@"settings"][@"langs"]));
        if((op==MPCatalog && page>334)||(op==MPChapters && page>20)) {
            MPTask *t=[MPTask new];
            dispatch_async(dispatch_get_main_queue(),^{ if(!t.cancelled) reply(@{@"items":@[],@"received":@0,@"hasMore":@NO},0); });
            return t;
        }
        if(op==MPCatalog) return [self.dex search:key order:order offset:(page-1)*30 reply:normalized];
        if(op==MPDetails) return [self.dex series:key reply:normalized];
        if(op==MPChapters && [order isEqual:@"updates"]) return [self.dex recent:key reply:normalized];
        if(op==MPChapters) return [self.dex feed:key offset:(page-1)*500 reply:normalized];
        return [self.dex manifest:key reply:normalized];
    }
    MPChain *task=[MPChain new];
    NSString *url=MPRoute(self.source,self.home,op,key,order,page,lang);
    if(!url) {
        dispatch_async(dispatch_get_main_queue(),^{if(!task.cancelled) deliver(nil,-5);});
        return task;
    }
    BOOL mangaRead=op==MPImages&&[self.source isEqual:@"mangaread"];
    BOOL listStyle=mangaRead&&[order isEqual:@"list"];
    if(listStyle) url=[url stringByAppendingString:@"?style=list"];
    NSString *cacheKey=[NSString stringWithFormat:@"%ld:%@:%@",(long)op,lang,url];
    NSUInteger generation=self.generation;
    NSDictionary *cached=[self.cache objectForKey:cacheKey];
    BOOL retryCatalog=op==MPCatalog&&[options[@"pauseUntil"] doubleValue]>NSDate.date.timeIntervalSince1970;
    if(!retryCatalog && cached && [cached[@"expiry"] timeIntervalSinceNow]>0) {
        dispatch_async(dispatch_get_main_queue(),^{ if(!task.cancelled) reply(cached[@"data"],0); });
        return task;
    }
    task.child=[self.dex.http get:url priority:op==MPImages?0:1 jsonBody:nil reply:^(id response,NSInteger error){
        if(task.cancelled) return;
        if(error) { deliver(nil,error); return; }
        dispatch_async(parserQueue(),^{ @autoreleasepool {
            if(task.cancelled) return;
            NSInteger status=0;
            id parsed=MPParse(self.source,url,op,key,lang,response[@"bytes"],&status);
            dispatch_async(dispatch_get_main_queue(),^{
                if(task.cancelled) return;
                if(mangaRead&&!listStyle&&status==-7) {
                    task.child=[self request:op value:key order:@"list" page:page language:lang reply:reply];
                    return;
                }
                if(parsed && op!=MPImages && self.generation==generation)
                    [self.cache setObject:@{@"data":parsed,@"expiry":[NSDate dateWithTimeIntervalSinceNow:180]}
                                   forKey:cacheKey cost:[response[@"bytes"] length]];
                deliver(parsed,status);
            });
        }});
    }];
    return task;
}
@end

@interface MPGroupSearch : MPTask
@property(strong) NSMutableArray *pending;
@property(strong) NSMutableDictionary *running;
@property(copy) MPResult result;
@property(copy) dispatch_block_t completion;
@property(copy) NSString *text, *order;
@property NSUInteger page;
- (void)pump;
@end
@implementation MPGroupSearch
- (void)cancel {
    [super cancel];
    for(MPTask *task in self.running.allValues) [task cancel];
    [self.running removeAllObjects]; [self.pending removeAllObjects];
    self.result=nil; self.completion=nil;
}
- (void)pump {
    if(self.cancelled) return;
    while(self.pending.count && self.running.count<3 && !self.cancelled) {
        MPSite *site=self.pending.firstObject;
        [self.pending removeObjectAtIndex:0];
        NSString *sid=site.source;
        self.running[sid]=[MPTask new];
        MPTask *t=[site request:MPCatalog value:self.text order:self.order page:self.page language:nil reply:^(id data,NSInteger error) {
            dispatch_async(dispatch_get_main_queue(),^{
                if(self.cancelled) return;
                [self.running removeObjectForKey:sid];
                self.result(sid,data,error);
                [self pump];
            });
        }];
        if(t) self.running[sid]=t;
    }
    if(!self.running.count&&!self.pending.count&&self.completion) {
        dispatch_block_t finish=self.completion;
        self.completion=nil; self.result=nil; finish();
    }
}
@end

// Run one representative series through the same pipeline used by the reader.
@interface MPProbe : MPChain
@property(strong) MPSources *sources;
@property(copy) NSString *sid;
@property(strong) MPHTTP *http;
@property(copy) void (^decode)(NSData *,dispatch_block_t,dispatch_block_t);
@property(copy) MPReply reply;
@property(strong) NSMutableDictionary *prefs;
@property(strong) MPPages *pages;
@property(strong) NSMutableArray *indices;
@property NSInteger coverError;
@property BOOL full;
@property NSUInteger decoded,total,current;
@property unsigned long long bytes;
@property NSTimeInterval started;
@property(strong) NSMutableOrderedSet *formats;
@property(copy) void (^progress)(NSUInteger,NSUInteger);
- (void)start;
@end
@implementation MPProbe
- (void)cancel {
    if(!self.cancelled&&self.reply) MPEvent(self.sid,@"Test",0,@"Cancelled");
    [super cancel]; self.reply=nil; self.child=nil;
}
- (void)recordImage:(NSData *)data {
    self.bytes+=data.length;
    [self.formats addObject:MPFormat(data)];
}
- (void)finish:(NSString *)stage error:(NSInteger)e {
    if(self.cancelled||!self.reply) return;
    self.prefs[@"probeCoverError"]=@(self.coverError);
    self.prefs[@"probeStage"]=stage;
    self.prefs[@"probeError"]=@(e);
    if(!e) self.prefs[@"lastReadTest"]=@([NSDate date].timeIntervalSince1970);
    self.prefs[@"probeStats"]=@{@"full":@(self.full),@"decoded":@(self.decoded),@"total":@(self.total),
        @"bytes":@(self.bytes),@"formats":[self.formats.array componentsJoinedByString:@", "],
        @"ms":@(MAX(0,(NSInteger)(([NSDate timeIntervalSinceReferenceDate]-self.started)*1000)))};
    NSMutableArray *errors=[self.prefs[@"probeHistory"] mutableCopy]?:[NSMutableArray array];
    if(e) [errors insertObject:@{@"stage":stage,@"code":@(e),@"page":@([stage isEqual:@"reading"]?self.current:0),
        @"time":@([NSDate date].timeIntervalSince1970)} atIndex:0];
    if(errors.count>5) [errors removeLastObject];
    self.prefs[@"probeHistory"]=errors;
    MPEvent(self.sid,@"Test",e,[NSString stringWithFormat:@"%@ %@ pages=%@/%@ bytes=%@ formats=%@ %@ms",
        self.full?@"full":@"quick",stage,@(self.decoded),@(self.total),@(self.bytes),
        self.prefs[@"probeStats"][@"formats"],self.prefs[@"probeStats"][@"ms"]]);
    MPReply callback=self.reply; self.reply=nil; self.child=nil;
    callback(stage,e);
}
- (void)sample {
    if(self.cancelled) return;
    if(self.full&&self.decoded<self.total) [self.indices addObject:@(self.decoded)];
    if(!self.indices.count) { [self finish:self.coverError?@"cover":@"reading" error:self.coverError]; return; }
    NSNumber *index=self.indices.firstObject;
    [self.indices removeObjectAtIndex:0];
    self.current=index.unsignedIntegerValue+1;
    if(self.progress) self.progress(self.current,self.total);
    self.child=[self.pages page:index.unsignedIntegerValue reply:^(NSData *bytes,NSInteger e){
        if(self.cancelled) return;
        if(e) { [self finish:@"reading" error:e]; return; }
        [self recordImage:bytes];
        self.decode(bytes,^{ self.decoded++; [self sample]; },^{ [self finish:@"reading" error:-5]; });
    }];
}
- (void)chapters:(NSString *)key {
    if(self.cancelled) return;
    self.child=[[self.sources provider:self.sid] request:MPChapters value:key order:nil page:1 language:nil reply:^(id feed,NSInteger e){
        NSDictionary *chosen=nil;
        for(NSDictionary *ch in feed[@"items"]) if(!MPText(ch[@"externalURL"]).length) { chosen=ch; break; }
        self.pages=[self.sources pages:chosen];
        if(!self.pages||e) { [self finish:@"chapters" error:e?:-7]; return; }
        self.child=[self.pages prepare:^(NSNumber *count,NSInteger err){
            NSUInteger n=count.unsignedIntegerValue;
            if(err||!n) { [self finish:@"imageList" error:err?:-5]; return; }
            self.total=n;
            if(self.full) { self.indices=[NSMutableArray array]; [self sample]; return; }
            self.indices=[NSMutableArray arrayWithObject:@0];
            if(n>2) [self.indices addObject:@(n/2)];
            if(n>1) [self.indices addObject:@(n-1)];
            [self sample];
        }];
    }];
}
- (void)start {
    id<MPProvider> site=[self.sources provider:self.sid];
    NSString *query=[self.sid isEqual:@"mangademon"]?@"Absolute Sword Sense":
        ([@[@"mangafreak",@"mangahub"] containsObject:self.sid]?@"Dandadan":@"One Piece");
    self.child=[site request:MPCatalog value:query order:nil page:1 language:nil reply:^(id result,NSInteger e){
        NSDictionary *book=[result[@"items"] firstObject];
        for(NSDictionary *item in result[@"items"])
            if([item[@"title"] caseInsensitiveCompare:query]==NSOrderedSame) { book=item; break; }
        if(e||!book) { [self finish:@"catalog" error:e?:-5]; return; }
        NSString *key=book[@"ident"];
        self.child=[site request:MPDetails value:key order:nil page:1 language:nil reply:^(id info,NSInteger err){
            if(err) { [self finish:@"details" error:err]; return; }
            NSString *cover=[info[@"coverURL"] length]?info[@"coverURL"]:book[@"coverURL"];
            if(!cover.length) { self.coverError=-5; [self chapters:key]; return; }
            self.child=[self.http get:cover priority:2 jsonBody:nil reply:^(id response,NSInteger code){
                if(code) { self.coverError=code; [self chapters:key]; return; }
                [self recordImage:response[@"bytes"]];
                self.decode(response[@"bytes"],^{ [self chapters:key]; },^{ self.coverError=-5; [self chapters:key]; });
            }];
        }];
    }];
}
@end

@implementation MPSources {
    MPStore *_store;
    MPDex *_dex;
    NSMutableDictionary *_sites, *_prefs;
}
- (instancetype)initWithStore:(MPStore *)store dex:(MPDex *)dex {
    if(!(self=[super init])) return nil;
    _store=store; _dex=dex; _sites=[NSMutableDictionary dictionary];
    NSMutableDictionary *settings=store.state[@"settings"];
    if(![settings[@"sources"] isKindOfClass:NSDictionary.class]) settings[@"sources"]=[NSMutableDictionary dictionary];
    _prefs=settings[@"sources"];
    NSArray *multi=MPLanguages(@[@"pt-br",@"en",@"es-la",@"es",@"pt",@"ja",@"fr",@"it",@"de",@"ru",@"pl",@"tr",@"id",@"vi",@"ko",@"zh",@"zh-hk",@"uk",@"ar"]);
    NSArray *registry=@[
        @[@"md",@"https://mangadex.org",multi,@"MangaDex"],
        @[@"mangafire",@"https://mangafire.to",@[@"pt-br",@"en",@"es",@"fr"],@"MangaFire"],
        @[@"brscans",@"https://brscans.vercel.app",@[@"pt-br"],@"BRScans"],
        @[@"weebcentral",@"https://weebcentral.com",@[@"en"],@"Weeb Central"],
        @[@"mangafox",@"https://fanfox.net",@[@"en"],@"MangaFox"],
        @[@"mangahere",@"https://www.mangahere.cc",@[@"en"],@"MangaHere"],
        @[@"mangago",@"https://www.mangago.me",@[@"en"],@"Mangago"],
        @[@"mangapill",@"https://mangapill.com",@[@"en"],@"MangaPill"],
        @[@"mangalivre",@"https://mangalivre.blog",@[@"pt-br"],@"MangaLivre"],
        @[@"mangaread",@"https://www.mangaread.org",@[@"en"],@"MangaRead"],
        @[@"mangafreak",@"https://ww3.mangafreak.me",@[@"en"],@"MangaFreak"],
        @[@"mangademon",@"https://demonicscans.org",@[@"en"],@"Manga Demon"],
        @[@"mangahub",@"https://mangahub.io",@[@"en"],@"MangaHub"],
        @[@"cubari",@"https://cubari.moe",@[@"und"],@"Cubari"]];
    for(NSArray *row in registry) {
        MPSite *site=[MPSite new];
        site.source=row[0]; site.home=row[1]; site.languages=row[2]; site.dex=dex; site.store=store;
        site.cache=[MPTrackedCache new]; site.cache.totalCostLimit=1024*1024; site.cache.countLimit=8;
        BOOL stable=[@[@"md",@"weebcentral",@"mangalivre",@"mangaread"] containsObject:site.source];
        BOOL link=[site.source isEqual:@"cubari"];
        if(![_prefs[row[0]] isKindOfClass:NSDictionary.class])
            _prefs[row[0]]=[@{@"enabled":@(stable||link),@"language":site.languages.firstObject,@"priority":@(_sites.count)} mutableCopy];
        _prefs[row[0]][@"name"]=row[3];
        _prefs[row[0]][@"status"]=stable?@"stable":(link||[@[@"mangapill",@"mangafreak",@"mangademon",@"mangahub"] containsObject:site.source])?@"experimental":@"unavailable";
        _sites[site.source]=site;
    }
    if(![store.state[@"editions"] isKindOfClass:NSDictionary.class]) store.state[@"editions"]=[NSMutableDictionary dictionary];
    return self;
}
- (NSArray *)ordered {
    return [_sites.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a,NSString *b){
        NSComparisonResult r=[self->_prefs[a][@"priority"] compare:self->_prefs[b][@"priority"]];
        return r?:[a compare:b];
    }];
}
- (id<MPProvider>)provider:(NSString *)sid { return _sites[sid]; }
- (NSDictionary *)settings:(NSString *)sid { return [_prefs[sid] copy]; }
- (void)configure:(NSString *)sid enabled:(BOOL)enabled language:(NSString *)lang priority:(NSInteger)priority {
    MPSite *site=_sites[sid];
    if(!site) return;
    if([site.languages containsObject:lang]) {
        _prefs[sid][@"language"]=lang;
        _prefs[sid][@"customLanguage"]=@YES;
    }
    _prefs[sid][@"priority"]=@(priority); _prefs[sid][@"enabled"]=@(enabled);
    [_store changed];
}
- (MPTask *)search:(NSString *)text order:(NSString *)order source:(NSString *)source page:(NSUInteger)page result:(MPResult)result complete:(dispatch_block_t)complete {
    MPGroupSearch *g=[MPGroupSearch new];
    g.text=[text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]?:@""; g.order=order; g.page=page; g.result=result; g.completion=complete;
    g.pending=[NSMutableArray array]; g.running=[NSMutableDictionary dictionary];
    // Recent errors affect cache freshness only. Always try enabled catalogs.
    for(NSString *sid in self.ordered) {
        if([sid isEqual:@"cubari"]||![_prefs[sid][@"enabled"] boolValue]) continue;
        if(source&&![sid isEqual:source]) continue;
        [g.pending addObject:_sites[sid]];
    }
    dispatch_async(dispatch_get_main_queue(),^{ [g pump]; });
    return g;
}
- (unsigned long long)cacheBytes {
    unsigned long long n=0;
    for(MPSite *site in _sites.allValues) n+=[site.cache estimatedBytes];
    return n;
}
- (BOOL)unavailable:(NSString *)sid {
    return [_prefs[sid][@"pauseUntil"] doubleValue]>[NSDate date].timeIntervalSince1970;
}
- (MPTask *)test:(NSString *)sid decode:(void (^)(NSData *,dispatch_block_t,dispatch_block_t))decode reply:(MPReply)reply {
    return [self test:sid full:NO progress:nil decode:decode reply:reply];
}
- (MPTask *)test:(NSString *)sid full:(BOOL)full progress:(void (^)(NSUInteger,NSUInteger))progress decode:(void (^)(NSData *,dispatch_block_t,dispatch_block_t))decode reply:(MPReply)reply {
    [self clearCache:sid];
    MPProbe *t=[MPProbe new];
    t.full=full; t.progress=progress; t.started=[NSDate timeIntervalSinceReferenceDate];
    t.formats=[NSMutableOrderedSet orderedSet];
    t.sources=self; t.sid=sid; t.http=_dex.http; t.decode=decode; t.reply=reply;
    t.prefs=_prefs[sid];
    [t start];
    return t;
}
- (void)clearCache:(NSString *)sid { MPSite *site=_sites[sid]; site.generation++; [site.cache removeAllObjects]; }
- (void)select:(NSDictionary *)edition forLibraryKey:(NSString *)key {
    NSString *sid=MPText(edition[@"source"]), *ident=MPText(edition[@"ident"]);
    if(!key.length || !_sites[sid] || !ident.length) return;
    NSString *choice=[NSString stringWithFormat:@"%@:%@",sid,ident];
    NSMutableDictionary *all=_store.state[@"editions"];
    NSMutableDictionary *options=[all[key][@"options"] mutableCopy]?:[NSMutableDictionary dictionary];
    options[choice]=@{@"source":sid,@"ident":ident,@"title":MPText(edition[@"title"]),@"coverURL":MPText(edition[@"coverURL"])};
    all[key]=@{@"selected":choice,@"options":options};
    [_store changed];
}
- (NSDictionary *)editions:(NSString *)key { return _store.state[@"editions"][key]; }
- (MPPages *)pages:(NSDictionary *)chapter {
    NSString *sid=chapter[@"source"]?:chapter[@"kind"];
    if(!sid||![_prefs[sid][@"enabled"] boolValue]||MPText(chapter[@"externalURL"]).length) return nil;
    if([sid isEqual:@"md"]) return [[MPPages alloc] initWithDex:_dex chapter:chapter[@"ident"] saver:[(chapter[@"downloadSaver"]?:_store.state[@"settings"][@"saver"]) boolValue]];
    return [[MPPages alloc] initWithProvider:_sites[sid] http:_dex.http chapter:chapter];
}
@end

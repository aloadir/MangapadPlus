#include <stdlib.h>
// Main-queue state machine. A targeted chapter never silently changes series.
@interface MPProbe : MPChain
@property(strong) MPSources *sources;
@property(strong) MPStore *store;
@property(copy) NSString *sid;
@property(strong) MPHTTP *http;
@property(copy) void (^decode)(NSData *,dispatch_block_t,dispatch_block_t);
@property(copy) MPReply reply;
@property(strong) NSMutableDictionary *prefs,*checks;
@property(strong) MPPages *pages;
@property(strong) MPDownloads *downloads;
@property(strong) NSMutableArray *indices,*chapters,*rows,*displayRows;
@property(strong) NSDictionary *book,*chapter;
@property(strong) NSMutableSet *seen;
@property(strong) NSArray *queries,*popular,*latest;
@property(copy) NSString *selection;
@property BOOL morePopular,moreLatest;
@property NSUInteger page,deepLimit;
- (void)feed:(NSString *)order;
@property NSInteger coverError;
@property BOOL full,advanced,targeted,offline;
@property NSUInteger decoded,total,current,attempt,expected;
@property unsigned long long bytes;
@property NSTimeInterval started;
@property(strong) NSMutableOrderedSet *formats;
@property(copy) void (^progress)(NSUInteger,NSUInteger);
@property(copy) void (^status)(NSString *,NSUInteger,NSUInteger,NSUInteger);
- (void)start;
- (void)attemptSeries;
- (void)nextChapter;
- (void)sample;
- (void)download;
@end
static BOOL probeStop(NSInteger code) {
    return code==429||code==451||code==-14||code==-8;
}
static NSString *probeOutcome(NSInteger code,NSDictionary *checks,NSUInteger attempt) {
    if(!code) {
        for(NSNumber *n in checks.allValues) if(n.integerValue) return @"partial";
        return attempt>1?@"partial":@"compatible";
    }
    if(code==403||code==401||code==451||code==-3||code==-17) return @"restricted";
    if(code==429||code==-1||code==-2||code<=-8||code==408||code>=500) return @"inconclusive";
    return @"failed";
}
@implementation MPProbe
- (void)cancel {
    if(!self.cancelled&&self.reply) MPEvent(self.sid,@"Test",0,@"Cancelled");
    [super cancel]; self.reply=nil; self.child=nil;
    [self.downloads discardProbe:nil]; self.downloads=nil;
}
- (void)recordImage:(NSData *)data {
    self.bytes+=data.length;
    [self.formats addObject:MPFormat(data)];
}
- (void)stage:(NSString *)name {
    if(self.status&&!self.cancelled) self.status(name,self.attempt,self.current,self.total);
}
- (void)finish:(NSString *)stage error:(NSInteger)e {
    if(self.cancelled||!self.reply) return;
    if(self.downloads) {
        MPDownloads *downloads=self.downloads; self.downloads=nil;
        [downloads discardProbe:^{ [self finish:stage error:e]; }];
        return;
    }
    self.checks[stage]=@(e);
    if([stage isEqual:@"reading"]||[stage isEqual:@"imageList"]||[stage isEqual:@"offline"]) {
        NSString *point=self.offline?@"offline":!self.advanced?@"reading":self.chapters.count==0&&self.checks[@"first"]?@"last":self.checks[@"first"]?@"middle":@"first";
        self.checks[point]=@(e);
    }
    NSString *outcome=[self.selection isEqual:@"empty"]?@"inconclusive":probeOutcome(e,self.checks,self.attempt);
    NSString *method=self.selection?:@"catalog";
    self.prefs[@"probeOutcome"]=outcome;
    [self.rows addObject:@{@"attempt":@(self.attempt),@"method":method,@"page":@(self.page),@"outcome":outcome,@"checks":[self.checks copy],@"error":@(e),@"stage":stage}];
    self.prefs[@"probeRows"]=[self.rows copy];
    // Keep display names only in the running task, separate from persisted checks and logs.
    NSMutableDictionary *visible=[self.rows.lastObject mutableCopy];
    visible[@"seriesTitle"]=MPText(self.book[@"title"]);
    [self.displayRows addObject:visible];
    if(self.advanced&&!self.targeted&&!e&&[stage isEqual:@"offline"])
        self.prefs[@"verifiedOffline"]=@YES;
    self.prefs[@"probeCoverError"]=@(self.coverError);
    self.prefs[@"probeStage"]=stage; self.prefs[@"probeError"]=@(e);
    if(!e) self.prefs[@"lastReadTest"]=@([NSDate date].timeIntervalSince1970);
    self.prefs[@"probeStats"]=@{@"full":@(self.full||self.advanced),@"decoded":@(self.decoded),@"total":@(self.total),
        @"attempt":@(self.attempt),@"bytes":@(self.bytes),@"formats":[self.formats.array componentsJoinedByString:@", "],
        @"ms":@(MAX(0,(NSInteger)(([NSDate timeIntervalSinceReferenceDate]-self.started)*1000)))};
    NSMutableArray *errors=[self.prefs[@"probeHistory"] mutableCopy]?:[NSMutableArray array];
    if(e) [errors insertObject:@{@"stage":stage,@"code":@(e),@"page":@(self.current),
        @"time":@([NSDate date].timeIntervalSince1970)} atIndex:0];
    if(errors.count>5) [errors removeLastObject];
    self.prefs[@"probeHistory"]=errors;
    [self.store changed];
    NSDictionary *settings=self.store.state[@"settings"];
    MPEvent(self.sid,@"Test",e,[NSString stringWithFormat:@"%@ attempt=%@ method=%@ catalogPage=%@ result=%@ search=%@ cover=%@ %@ pages=%@/%@ bytes=%@ formats=%@ %@ms%@ %@",
        self.targeted?@"chapter":self.advanced?@"compatibility":self.full?@"full":@"quick",@(self.attempt),method,@(self.page),outcome,self.checks[@"catalog"]?:@"-",self.checks[@"cover"]?:@"-",stage,@(self.decoded),@(self.total),@(self.bytes),
        self.prefs[@"probeStats"][@"formats"],self.prefs[@"probeStats"][@"ms"],
        MPLogContext(settings,self.book,self.chapter),e?MPMessage(settings[@"uiLang"],e):@"OK"]);
    self.child=nil; self.pages=nil;
    if(e&&!self.targeted&&self.attempt<self.queries.count&&!probeStop(e)) {
        dispatch_async(dispatch_get_main_queue(),^{ [self attemptSeries]; });
        return;
    }
    MPReply callback=self.reply; self.reply=nil;
    callback(stage,e);
}
- (void)sample {
    if(self.cancelled) return;
    BOOL all=self.full||self.offline;
    if(all&&self.decoded<self.total) [self.indices addObject:@(self.decoded)];
    NSString *stage=self.offline?@"offline":@"reading";
    if(!self.indices.count) {
        self.checks[stage]=@0;
        if(self.advanced&&!self.offline) {
            NSString *point=!self.checks[@"first"]?@"first":self.chapters.count?@"middle":@"last";
            self.checks[point]=@0;
        }
        MPEvent(self.sid,@"Test",0,[NSString stringWithFormat:@"attempt=%@ %@ pages=%@/%@%@",@(self.attempt),stage,
            @(self.decoded),@(self.total),MPLogContext(self.store.state[@"settings"],self.book,self.chapter)]);
        if(self.advanced&&!self.offline) { [self nextChapter]; return; }
        [self finish:stage error:0]; return;
    }
    NSNumber *index=self.indices.firstObject; [self.indices removeObjectAtIndex:0];
    self.current=index.unsignedIntegerValue+1;
    if(self.progress) self.progress(self.current,self.total);
    [self stage:stage];
    self.child=[self.pages page:index.unsignedIntegerValue reply:^(NSData *bytes,NSInteger e){
        if(self.cancelled) return;
        if(e) { [self finish:stage error:e]; return; }
        [self recordImage:bytes];
        self.decode(bytes,^{ self.decoded++; [self sample]; },^{ [self finish:stage error:-5]; });
    }];
}
- (void)prepare {
    if(self.cancelled) return;
    self.current=self.decoded=self.total=0;
    NSString *stage=self.offline?@"offline":@"imageList";
    [self stage:stage];
    if(!self.pages) { [self finish:stage error:-7]; return; }
    self.child=[self.pages prepare:^(NSNumber *count,NSInteger err){
        if(self.cancelled) return;
        NSUInteger n=count.unsignedIntegerValue;
        if(err||!n||(self.offline&&n!=self.expected)) { [self finish:stage error:err?:-5]; return; }
        self.total=n;
        if(!self.offline) self.checks[stage]=@0;
        self.indices=[NSMutableArray array];
        if(!self.full&&!self.offline) {
            [self.indices addObject:@0];
            if(n>2) [self.indices addObject:@(n/2)];
            if(n>1) [self.indices addObject:@(n-1)];
        }
        [self sample];
    }];
}
- (void)inspectDownload {
    if(self.cancelled) return;
    NSDictionary *job=[self.downloads job:self.chapter];
    self.current=[job[@"page"] unsignedIntegerValue]; self.total=[job[@"total"] unsignedIntegerValue];
    [self stage:@"download"];
    NSInteger e=[job[@"error"] integerValue];
    if(e||self.downloads.diskError||!job) { [self finish:@"download" error:e?:-14]; return; }
    if([job[@"done"] boolValue]) {
        self.expected=self.total;
        self.checks[@"download"]=@0;
        self.offline=YES; self.pages=[self.downloads local:self.chapter];
        [self prepare]; return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC/3),dispatch_get_main_queue(),^{ [self inspectDownload]; });
}
- (void)download {
    if(self.cancelled) return;
    self.pages=nil; self.current=self.total=self.decoded=0;
    self.downloads=[[MPDownloads alloc] initForProbe:self.sources settings:self.store.state[@"settings"]];
    if(!self.downloads||[self.downloads add:@[self.chapter] book:self.book]!=1) {
        [self finish:@"download" error:-14]; return;
    }
    [self inspectDownload];
}
- (void)nextChapter {
    if(self.cancelled) return;
    if(!self.chapters.count) { [self download]; return; }
    self.chapter=self.chapters.firstObject; [self.chapters removeObjectAtIndex:0];
    self.pages=[self.sources pages:self.chapter]; [self prepare];
}
- (void)chapters:(NSString *)key {
    if(self.cancelled) return;
    [self stage:@"chapters"];
    self.child=[[self.sources provider:self.sid] request:MPChapters value:key order:nil page:1 language:nil reply:^(id feed,NSInteger e){
        if(self.cancelled) return;
        NSMutableArray *eligible=[NSMutableArray array];
        for(NSDictionary *ch in feed[@"items"]) if(!MPText(ch[@"externalURL"]).length) [eligible addObject:ch];
        if(!eligible.count||e) { [self finish:@"chapters" error:e?:-7]; return; }
        self.checks[@"chapters"]=@0;
        NSArray *sorted=MPSorted(eligible);
        self.chapters=[NSMutableArray arrayWithObject:sorted.firstObject];
        if(self.advanced&&sorted.count>2) [self.chapters addObject:sorted[sorted.count/2]];
        if(self.advanced&&sorted.count>1) [self.chapters addObject:sorted.lastObject];
        [self nextChapter];
    }];
}
// New IDs take precedence over recently tested books. Never reuse an ID in one run.
- (NSDictionary *)pick:(NSArray *)pool {
    NSMutableArray *fresh=[NSMutableArray array],*recent=[NSMutableArray array];
    NSMutableSet *ids=[self.seen mutableCopy];
    for(NSDictionary *item in pool) {
        NSString *key=MPText(item[@"ident"]);
        if(!key.length||!MPText(item[@"title"]).length||[ids containsObject:key]) continue;
        [ids addObject:key];
        BOOL repeated=[self.prefs[@"probeRecent"] containsObject:key];
        [(repeated?recent:fresh) addObject:item];
    }
    NSArray *choices=fresh.count?fresh:recent;
    return choices.count?choices[arc4random_uniform((uint32_t)choices.count)]:nil;
}
- (void)coverDone:(NSInteger)code {
    if(self.cancelled) return;
    self.coverError=code; self.checks[@"cover"]=@(code);
    if(code) MPEvent(self.sid,@"Test",code,[NSString stringWithFormat:@"attempt=%@ cover format=%@",@(self.attempt),self.formats.lastObject?:@"unknown"]);
    if(probeStop(code)) { [self finish:@"cover" error:code]; return; }
    [self chapters:self.book[@"ident"]];
}
- (void)details {
    [self stage:@"details"];
    self.child=[[self.sources provider:self.sid] request:MPDetails value:self.book[@"ident"] order:nil page:1 language:nil reply:^(id info,NSInteger err){
        if(self.cancelled) return;
        if(err) { [self finish:@"details" error:err]; return; }
        self.checks[@"details"]=@0;
        NSString *cover=[info[@"coverURL"] length]?info[@"coverURL"]:self.book[@"coverURL"];
        [self stage:@"cover"];
        if(!cover.length) { [self coverDone:-5]; return; }
        self.child=[self.http get:cover priority:2 jsonBody:nil reply:^(id response,NSInteger code){
            if(self.cancelled) return;
            if(code) { [self coverDone:code]; return; }
            [self recordImage:response[@"bytes"]];
            self.decode(response[@"bytes"],^{ [self coverDone:0]; },^{ [self coverDone:-5]; });
        }];
    }];
}
- (void)useBook:(NSDictionary *)book method:(NSString *)method page:(NSUInteger)page {
    self.selection=method; self.page=page; self.book=book;
    NSString *key=book[@"ident"];
    [self.seen addObject:key];
    NSMutableArray *history=[self.prefs[@"probeRecent"] mutableCopy]?:[NSMutableArray array];
    [history removeObject:key]; [history insertObject:key atIndex:0];
    while(history.count>10) [history removeLastObject];
    self.prefs[@"probeRecent"]=history;
    [self.store changed];
    MPEvent(self.sid,@"Test",0,[NSString stringWithFormat:@"attempt=%@ method=%@ catalogPage=%@ history=%@%@",
        @(self.attempt),method,@(page),@(history.count),MPLogContext(self.store.state[@"settings"],book,nil)]);
    if([method isEqual:@"fallback"]) { self.checks[@"catalog"]=@0; [self details]; return; }
    // Search is measured independently. Always follow the original catalog ID.
    [self stage:@"catalog"];
    self.child=[[self.sources provider:self.sid] request:MPCatalog value:book[@"title"] order:nil page:1 language:nil reply:^(id result,NSInteger e){
        if(self.cancelled) return;
        BOOL match=NO;
        for(NSDictionary *item in result[@"items"]) if([key isEqual:item[@"ident"]]) { match=YES; break; }
        NSInteger code=e?e:match?0:[result[@"items"] count]?-19:-18;
        self.checks[@"catalog"]=@(code);
        if(code) MPEvent(self.sid,@"Test",code,e?@"Search request or parsing failed":MPMessage(self.store.state[@"settings"][@"uiLang"],code));
        if(probeStop(code)) { [self finish:@"catalog" error:code]; return; }
        [self details];
    }];
}
- (void)chooseLocal {
    NSUInteger limit=MIN(self.popular.count,20);
    NSDictionary *item=nil;
    NSString *method=@"latest";
    if(self.attempt<3) {
        item=[self pick:[self.popular subarrayWithRange:NSMakeRange(0,limit)]];
        method=[self.sid isEqual:@"mangafreak"]?@"featured":[self.sid isEqual:@"mangakatana"]?@"directory":@"popular";
    }
    if(!item) { item=[self pick:self.latest]; method=@"latest"; }
    if(!item) { item=[self pick:self.popular]; method=@"directory"; }
    if(item) { [self useBook:item method:method page:1]; return; }
    self.selection=@"fallback";
    [self stage:@"catalog"];
    NSString *query=self.queries[self.attempt-1];
    self.child=[[self.sources provider:self.sid] request:MPCatalog value:query order:nil page:1 language:nil reply:^(id feed,NSInteger e){
        if(self.cancelled) return;
        NSDictionary *choice=[self pick:feed[@"items"]];
        if(e||!choice) {
            if(!e) self.selection=@"empty";
            [self finish:@"catalog" error:e?:-5]; return;
        }
        [self useBook:choice method:@"fallback" page:1];
    }];
}
- (void)attemptSeries {
    if(self.cancelled) return;
    self.attempt++;
    if(self.attempt>1) {
        NSMutableDictionary *fresh=[NSMutableDictionary dictionary];
        for(NSString *key in @[@"popular",@"latest"]) if(self.checks[key]) fresh[key]=self.checks[key];
        self.checks=fresh;
    }
    self.offline=NO; self.current=self.total=self.decoded=self.bytes=0; self.coverError=0;
    self.formats=[NSMutableOrderedSet orderedSet]; self.book=nil; self.chapter=nil; self.chapters=nil;
    self.started=[NSDate timeIntervalSinceReferenceDate]; self.page=1; self.selection=nil;
    if(self.attempt!=3||(!self.morePopular&&!self.moreLatest)) { [self chooseLocal]; return; }
    // One bounded extra request. A next link does not guarantee a deep page exists.
    NSString *order=self.morePopular?@"popular":@"latest";
    NSUInteger page=2+arc4random_uniform((uint32_t)(self.deepLimit-1));
    self.selection=@"directory"; self.page=page;
    [self stage:@"directory"];
    self.child=[[self.sources provider:self.sid] request:MPCatalog value:@"" order:order page:page language:nil reply:^(id feed,NSInteger e){
        if(self.cancelled) return;
        if(probeStop(e)) { [self finish:@"directory" error:e]; return; }
        NSDictionary *choice=e?nil:[self pick:feed[@"items"]];
        if(choice) [self useBook:choice method:@"directory" page:page];
        else {
            MPEvent(self.sid,@"Test",e,@"No additional catalog candidate, using first-page pools");
            self.page=1; [self chooseLocal];
        }
    }];
}
- (void)feed:(NSString *)order {
    if(self.cancelled) return;
    [self stage:order];
    self.child=[[self.sources provider:self.sid] request:MPCatalog value:@"" order:order page:1 language:nil reply:^(id result,NSInteger e){
        if(self.cancelled) return;
        NSArray *items=result[@"items"]?:@[];
        NSInteger code=e?e:(items.count?0:-5);
        self.checks[order]=@(code);
        MPEvent(self.sid,@"Test",code,[NSString stringWithFormat:@"%@ count=%@ %@",order,@(items.count),code?MPMessage(self.store.state[@"settings"][@"uiLang"],code):@"OK"]);
        if(probeStop(code)) { self.attempt=1; [self finish:order error:code]; return; }
        // MangaDex limits accessible results to 10,000. Other providers may
        // expose only a next link, in which case try one of pages 2 through 5.
        if(!self.morePopular&&[result[@"hasMore"] boolValue]) {
            NSInteger last=[result[@"pageCount"] integerValue];
            if([self.sid isEqual:@"md"]) last=(MIN(10000,[result[@"total"] integerValue])+29)/30;
            self.deepLimit=last>1?MIN(last,10000):5;
        }
        if([order isEqual:@"popular"]) {
            self.popular=items; self.morePopular=[result[@"hasMore"] boolValue];
            [self feed:@"latest"];
        } else {
            self.latest=items; self.moreLatest=[result[@"hasMore"] boolValue];
            [self attemptSeries];
        }
    }];
}
- (void)start {
    self.seen=[NSMutableSet set]; self.rows=[NSMutableArray array]; self.displayRows=[NSMutableArray array]; self.checks=[NSMutableDictionary dictionary];
    self.queries=[self.sid isEqual:@"mangademon"]?@[@"Absolute Sword Sense",@"Eleceed",@"Infinite Mage"]:
        [self.sid isEqual:@"mangahub"]?@[@"Naruto",@"Dandadan",@"One Piece"]:
        [self.sid isEqual:@"mangafreak"]?@[@"Dandadan",@"Naruto",@"One Piece"]:@[@"One Piece",@"Naruto",@"Dandadan"];
    if(self.targeted) { self.selection=@"targeted"; self.attempt=1; [self download]; }
    else [self feed:@"popular"];
}
@end

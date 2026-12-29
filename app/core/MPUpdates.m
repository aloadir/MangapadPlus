#import "MPOffline.h"

@implementation MPUpdates {
    MPStore *_store;
    MPSources *_sources;
    NSMutableArray *_pending;
    NSUInteger _successes;
}
- (instancetype)initWithStore:(MPStore *)store sources:(MPSources *)sources {
    if((self=[super init])) { _store=store; _sources=sources; }
    return self;
}
- (void)notify {
    [_store changed];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"MPUpdatesChanged" object:self];
}
- (void)read {
    if(![_store.state[@"settings"][@"unseen"] integerValue]) return;
    _store.state[@"settings"][@"unseen"]=@0;
    [self notify];
}
- (void)clear {
    [_store.state[@"updates"] removeAllObjects];
    _store.state[@"settings"][@"unseen"]=@0;
    [self notify];
}
- (void)accept:(NSArray *)chapters book:(NSDictionary *)book {
    NSString *key=MPEdition(book);
    BOOL dex=[book[@"source"] isEqual:@"md"];
    NSMutableDictionary *state=_store.state;
    NSDictionary *prior=state[@"baselines"][key];
    NSString *water=MPText(prior[@"watermark"]);
    NSArray *previous=prior[@"ids"]?:@[];
    NSSet *seen=[NSSet setWithArray:previous];
    NSMutableOrderedSet *recent=[NSMutableOrderedSet orderedSet];
    NSMutableArray *updates=state[@"updates"];
    NSMutableSet *known=[NSMutableSet set];
    for(NSDictionary *item in updates) [known addObject:MPDownloadKey(item[@"chapter"])];
    NSMutableArray *fresh=[NSMutableArray array];
    NSString *newest=water;
    for(NSDictionary *ch in MPSorted(chapters).reverseObjectEnumerator) {
        NSString *ident=MPText(ch[@"ident"]),*date=MPText(ch[@"readableAt"]);
        if(!ident.length||![ch[@"kind"] isEqual:book[@"source"]]||![ch[@"mangaId"] isEqual:book[@"ident"]]) continue;
        if(dex && [date compare:newest]==NSOrderedDescending) newest=date;
        if(recent.count>=500&&!dex) break;
        [recent addObject:ident];
        BOOL added=dex?([date compare:water]==NSOrderedDescending):![seen containsObject:ident];
        if(!prior||!added||[known containsObject:MPDownloadKey(ch)]) continue;
        [known addObject:MPDownloadKey(ch)];
        [fresh addObject:@{@"book":book,@"chapter":ch}];
    }
    if(!recent.count) return;
    for(NSString *old in previous) { if(recent.count>=500) break; [recent addObject:old]; }
    state[@"baselines"][key]=@{@"watermark":newest,@"ids":recent.array};
    if(_checking) _found+=fresh.count;
    for(NSDictionary *row in fresh.reverseObjectEnumerator) [updates insertObject:row atIndex:0];
    while(updates.count>300) [updates removeLastObject];
    state[@"settings"][@"unseen"]=@(MIN(updates.count,[state[@"settings"][@"unseen"] unsignedIntegerValue]+fresh.count));
    [self notify];
}
- (void)next {
    while(_pending.count) {
        NSDictionary *book=_pending.firstObject;
        [_pending removeObjectAtIndex:0];
        NSString *sid=book[@"source"];
        if(![[_sources settings:sid][@"enabled"] boolValue]||![_sources provider:sid]) continue;
        _position=_total-_pending.count;
        [self notify];
        [_sources clearCache:sid];
        [[_sources provider:sid] request:MPChapters value:book[@"ident"] order:@"updates" page:1 language:nil reply:^(id feed,NSInteger e){
            if([[self->_sources settings:sid][@"enabled"] boolValue]) {
                if(e||![feed[@"items"] count]) self->_failures++;
                else { _successes++; [self accept:feed[@"items"] book:book]; }
            }
            [self next];
        }];
        return;
    }
    _checking=NO;
    if(_successes) _store.state[@"settings"][@"lastCheck"]=@(NSDate.date.timeIntervalSince1970);
    [self notify]; [_store flush];
}
- (void)check:(BOOL)manual {
    NSDictionary *settings=_store.state[@"settings"];
    if(_checking||(!manual&&(![settings[@"auto"] boolValue]||NSDate.date.timeIntervalSince1970-[settings[@"lastCheck"] doubleValue]<10800))) return;
    _pending=[NSMutableArray array];
    NSMutableSet *scheduled=[NSMutableSet set];
    for(NSDictionary *row in _store.state[@"library"]) {
        NSDictionary *ed=[_sources editions:row[@"key"]];
        NSDictionary *book=ed?ed[@"options"][ed[@"selected"]]:nil;
        if(!book) book=row[@"manga"];
        if(!book||!MPText(book[@"ident"]).length) continue;
        NSString *sid=book[@"source"]?:row[@"kind"]?:@"md";
        if(![[_sources settings:sid][@"enabled"] boolValue]) continue;
        NSDictionary *entry=@{@"source":sid,@"ident":book[@"ident"],@"title":MPText(book[@"title"]),@"longStrip":book[@"longStrip"]?:@NO};
        if([scheduled containsObject:MPEdition(entry)]) continue;
        [scheduled addObject:MPEdition(entry)]; [_pending addObject:entry];
    }
    if(!_pending.count&&!manual) return;
    _total=_pending.count; _position=_found=_failures=_successes=0;
    _checking=YES; [self next];
}
@end

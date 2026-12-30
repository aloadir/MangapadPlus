#import "MPOffline.h"

NSString *MPEdition(NSDictionary *b) {
    return [NSString stringWithFormat:@"%@:%@",b[@"source"],b[@"ident"]];
}
NSString *MPDownloadKey(NSDictionary *ch) {
    return [NSString stringWithFormat:@"%@:%lu:%@:%@",ch[@"kind"],(unsigned long)[ch[@"mangaId"] length],ch[@"mangaId"],ch[@"ident"]];
}
// Keep UUIDs readable. Encode slashes, uppercase and punctuation, including
// dot segments, for providers whose identifiers are URLs or case sensitive.
static NSString *component(NSString *s) {
    NSData *bytes=[s dataUsingEncoding:NSUTF8StringEncoding];
    const unsigned char *p=bytes.bytes;
    NSMutableString *out=[NSMutableString string];
    for(NSUInteger i=0;i<bytes.length;i++) {
        unsigned c=p[i];
        if((c>='a'&&c<='z')||(c>='0'&&c<='9')||c=='-'||c=='_') [out appendFormat:@"%c",c];
        else [out appendFormat:@"~%02x",c];
    }
    return out;
}
static NSString *folder(NSString *root,NSDictionary *ch) {
    return [NSString stringWithFormat:@"%@/%@/%@/%@",root,component(ch[@"kind"]),component(ch[@"mangaId"]),component(ch[@"ident"])];
}
static NSDictionary *jsonAt(NSString *path) {
    NSData *bytes=[NSData dataWithContentsOfFile:path];
    id raw=bytes?[NSJSONSerialization JSONObjectWithData:bytes options:NSJSONReadingMutableContainers error:NULL]:nil;
    return [raw isKindOfClass:NSDictionary.class]?raw:nil;
}
static BOOL saveJSON(NSDictionary *data,NSString *path) {
    return [[NSJSONSerialization dataWithJSONObject:data options:0 error:NULL] writeToFile:path atomically:YES];
}
static NSString *imagePath(NSString *dir,NSUInteger i) {
    // ImageIO, AVIF and WebP inspect the bytes. Use a common extension for the
    // folder reader so resumed transfers have a deterministic name.
    return [dir stringByAppendingFormat:@"/%06lu.jpg",(unsigned long)i];
}
static unsigned long long fileBytes(NSString *path) {
    NSDictionary *a=[[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL];
    return [a[NSFileType] isEqual:NSFileTypeRegular]?[a[NSFileSize] unsignedLongLongValue]:0;
}
static BOOL validJob(id j) {
    if(![j isKindOfClass:NSDictionary.class]) return NO;
    NSDictionary *b=j[@"book"],*ch=j[@"chapter"];
    return [b isKindOfClass:NSDictionary.class]&&[ch isKindOfClass:NSDictionary.class]&&
        MPText(b[@"source"]).length&&MPText(b[@"ident"]).length&&MPText(ch[@"ident"]).length&&
        [ch[@"mangaId"] isEqual:b[@"ident"]]&&[ch[@"kind"] isEqual:b[@"source"]];
}
@implementation MPDownloads {
    MPSources *_sources;
    NSString *_root,*_queue;
    NSMutableArray *_list;
    NSMutableDictionary *_index,*_active;
    MPPages *_provider;
    MPTask *_task;
    dispatch_queue_t _io;
    NSUInteger _token,_revision;
    BOOL _counting;
    NSTimeInterval _next;
    MPStore *_store;
    NSString *_probeRoot;
}
static NSString *probeBase(void) {
    return [NSTemporaryDirectory() stringByAppendingPathComponent:@"MangaPadPlus-Diagnostics"];
}
+ (void)clearAbandonedProbes {
    NSString *path=probeBase();
    if([NSFileManager.defaultManager fileExistsAtPath:path])
        [NSFileManager.defaultManager removeItemAtPath:path error:NULL];
}
- (instancetype)initForProbe:(MPSources *)sources settings:(NSDictionary *)settings {
    NSString *path=[probeBase() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    MPStore *store=[[MPStore alloc] initWithRoot:path];
    if(!store) { [NSFileManager.defaultManager removeItemAtPath:path error:NULL]; return nil; }
    [store.state[@"settings"] addEntriesFromDictionary:settings];
    if((self=[self initWithStore:store sources:sources])) _probeRoot=path;
    return self;
}
- (void)discardProbe:(dispatch_block_t)done {
    NSString *path=_probeRoot;
    if(!path) return;
    _probeRoot=nil;
    _paused=YES; [self stop];
    dispatch_async(_io,^{ @autoreleasepool {
        if(![NSFileManager.defaultManager removeItemAtPath:path error:NULL])
            MPEvent(nil,@"Storage",-14,@"Temporary diagnostic cleanup failed");
        if(done) dispatch_async(dispatch_get_main_queue(),done);
    }});
}
- (instancetype)initWithStore:(MPStore *)store sources:(MPSources *)sources {
    if(!(self=[super init])) return nil;
    _store=store; _sources=sources;
    _root=[store.root stringByAppendingPathComponent:@"Downloads"];
    _queue=[_root stringByAppendingPathComponent:@"queue.json"];
    _io=dispatch_queue_create("io.github.mangapadplus.downloads",DISPATCH_QUEUE_SERIAL);
    _list=[NSMutableArray array]; _index=[NSMutableDictionary dictionary];
    NSFileManager *fm=NSFileManager.defaultManager;
    // Read one marker per directory, never enumerate individual page files.
    for(NSString *sid in sources.ordered) {
        NSString *source=[_root stringByAppendingPathComponent:sid];
        for(NSString *name in [fm contentsOfDirectoryAtPath:source error:NULL]) {
            NSString *book=[source stringByAppendingPathComponent:name];
            for(NSString *part in [fm contentsOfDirectoryAtPath:book error:NULL]) @autoreleasepool {
                if([part isEqual:@"manga.json"]) continue;
                NSString *dir=[book stringByAppendingPathComponent:part];
                NSDictionary *job=jsonAt([dir stringByAppendingPathComponent:@"chapter.json"]);
                if(!validJob(job)||![folder(_root,job[@"chapter"]) isEqual:dir]||![job[@"done"] boolValue]) continue;
                _index[MPDownloadKey(job[@"chapter"])]=job; [_list addObject:job];
            }
        }
    }
    NSDictionary *saved=jsonAt(_queue);
    _paused=[saved[@"paused"] boolValue];
    if([saved[@"jobs"] isKindOfClass:NSArray.class]) for(NSMutableDictionary *job in saved[@"jobs"]) {
        if(!validJob(job)||_index[MPDownloadKey(job[@"chapter"])]||[job[@"done"] boolValue]) continue;
        [job removeObjectForKey:@"active"];
        _index[MPDownloadKey(job[@"chapter"])]=job; [_list addObject:job];
    }
    [self recount];
    return self;
}
- (unsigned long long)downloadBytes {
    unsigned long long total=0;
    for(NSDictionary *job in _list) total+=[job[@"bytes"] unsignedLongLongValue];
    return total;
}
// Repair stale or missing byte counts on pre-existing and paused chapters.
// Disk access is serialized with the actual writes and deletions.
- (void)recount {
    if(_counting||_removing||!_list.count) return;
    _counting=YES;
    NSMutableDictionary *paths=[NSMutableDictionary dictionary];
    for(NSString *key in _index) paths[key]=folder(_root,_index[key][@"chapter"]);
    NSUInteger stamp=_revision;
    dispatch_async(_io,^{
        NSMutableDictionary *sizes=[NSMutableDictionary dictionary];
        for(NSString *key in paths) @autoreleasepool {
            NSString *dir=paths[key];
            unsigned long long size=0;
            for(NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:NULL])
                if(MPImage(name)) size+=fileBytes([dir stringByAppendingPathComponent:name]);
            sizes[key]=@(size);
        }
        dispatch_async(dispatch_get_main_queue(),^{
            self->_counting=NO;
            if(stamp!=self->_revision) { [self recount]; return; }
            BOOL changed=NO;
            for(NSString *key in sizes) {
                NSMutableDictionary *job=self->_index[key];
                if(!job||job==self->_active||[sizes[key] isEqual:job[@"bytes"]]) continue;
                job[@"bytes"]=sizes[key]; changed=YES;
            }
            if(changed) [self notify];
        });
    });
}
- (NSArray *)jobs { return [_list copy]; }
- (NSDictionary *)job:(NSDictionary *)ch { return _index[MPDownloadKey(ch)]; }
- (NSArray *)saved:(NSDictionary *)book {
    NSMutableArray *rows=[NSMutableArray array];
    for(NSDictionary *job in _list) if([job[@"done"] boolValue]&&[MPEdition(job[@"book"]) isEqual:MPEdition(book)]) [rows addObject:job[@"chapter"]];
    return MPSorted(rows);
}
- (MPPages *)local:(NSDictionary *)ch {
    if(![[self job:ch][@"done"] boolValue]) return nil;
    return [[MPPages alloc] initWithPath:folder(_root,ch)];
}
- (void)notify { [[NSNotificationCenter defaultCenter] postNotificationName:@"MPDownloadsChanged" object:self]; }
- (void)persist {
    NSMutableArray *pending=[NSMutableArray array];
    for(NSDictionary *job in _list) if(![job[@"done"] boolValue]) [pending addObject:job];
    _diskError=!saveJSON(@{@"paused":@(_paused),@"jobs":pending},_queue);
    [self notify];
}
- (NSUInteger)add:(NSArray *)chapters book:(NSDictionary *)book {
    if(_removing||![[_sources settings:book[@"source"]][@"enabled"] boolValue]) return 0;
    NSUInteger count=0;
    NSDictionary *compact=@{@"source":book[@"source"],@"ident":book[@"ident"],@"title":MPText(book[@"title"]),@"longStrip":book[@"longStrip"]?:@NO};
    for(NSDictionary *ch in chapters) {
        if(MPText(ch[@"externalURL"]).length||[self job:ch]) continue;
        NSMutableDictionary *job=[@{@"book":compact,@"chapter":ch,@"saver":_store.state[@"settings"][@"saver"]} mutableCopy];
        if(!validJob(job)) continue;
        _index[MPDownloadKey(ch)]=job; [_list addObject:job]; count++;
    }
    if(count) { [self persist]; [self start]; }
    return count;
}
- (void)stop {
    _token++; [_task cancel]; _task=nil; _provider=nil;
    [_active removeObjectForKey:@"active"]; _active=nil;
}
- (void)pause:(BOOL)paused {
    _paused=paused;
    if(paused) { [self stop]; _revision++; [self recount]; }
    [self persist]; [self start];
}
- (void)retry:(NSDictionary *)target {
    MPEvent(target[@"chapter"][@"source"],@"Download",0,@"Retry");
    for(NSMutableDictionary *job in _list) if(job[@"error"]&&(!target||target==job)) [job removeObjectForKey:@"error"];
    [self persist]; [self start];
}
- (void)remove:(NSDictionary *)job {
    if(job) [self removeJobs:@[job] completion:nil];
}
- (void)removeJobs:(NSArray *)jobs completion:(void (^)(NSUInteger))completion {
    if(_removing) { if(completion) completion(jobs.count); return; }
    NSMutableDictionary *selected=[NSMutableDictionary dictionary];
    for(NSDictionary *job in jobs) {
        if([self job:job[@"chapter"]]!=job) continue;
        if(job==_active) [self stop];
        selected[MPDownloadKey(job[@"chapter"])]=folder(_root,job[@"chapter"]);
    }
    if(!selected.count) { if(completion) completion(0); return; }
    _removing=YES; _revision++; [self notify];
    dispatch_async(_io,^{
        NSFileManager *fm=NSFileManager.defaultManager;
        NSMutableArray *removed=[NSMutableArray array];
        for(NSString *key in selected) @autoreleasepool {
            NSString *dir=selected[key];
            BOOL exists=[fm fileExistsAtPath:dir];
            BOOL ours=jsonAt([dir stringByAppendingPathComponent:@"partial.json"])!=nil||
                validJob(jsonAt([dir stringByAppendingPathComponent:@"chapter.json"]));
            if(!exists||!ours||[fm removeItemAtPath:dir error:NULL]) [removed addObject:key];
        }
        dispatch_async(dispatch_get_main_queue(),^{
            for(NSString *key in removed) {
                [self->_list removeObjectIdenticalTo:self->_index[key]];
                [self->_index removeObjectForKey:key];
            }
            self->_removing=NO; [self persist]; [self start];
            if(completion) completion(selected.count-removed.count);
        });
    });
}
- (void)finish:(NSInteger)error {
    MPEvent(_active[@"chapter"][@"source"],@"Download",error,[NSString stringWithFormat:@"Finished pages=%@/%@",@([_active[@"page"] unsignedIntegerValue]),@([_active[@"total"] unsignedIntegerValue])]);
    if(error) {
        NSDictionary *settings=_store.state[@"settings"];
        MPEvent(_active[@"book"][@"source"],@"Download",error,[NSString stringWithFormat:@"%@%@ · %@",
            _probeRoot?@"Temporary download":@"Download",MPLogContext(settings,_active[@"book"],_active[@"chapter"]),MPMessage(settings[@"uiLang"],error)]);
    }
    if(error) _active[@"error"]=@(error); else _active[@"done"]=@YES;
    [self stop]; [self persist];
    _next=NSDate.date.timeIntervalSince1970+(error?5:2);
    [self start];
}
- (void)step {
    if(!_active) return;
    if(![[_sources settings:_active[@"book"][@"source"]][@"enabled"] boolValue]) { [self finish:-8]; return; }
    NSUInteger token=_token,i=[_active[@"page"] unsignedIntegerValue],total=[_active[@"total"] unsignedIntegerValue];
    NSString *dir=folder(_root,_active[@"chapter"]);
    if(i==total) {
        NSMutableDictionary *marker=[_active mutableCopy];
        marker[@"done"]=@YES; [marker removeObjectForKey:@"active"];
        BOOL ok=saveJSON(marker,[dir stringByAppendingPathComponent:@"chapter.json"]);
        [self finish:ok?0:-14]; return;
    }
    _task=[_provider page:i reply:^(NSData *bytes,NSInteger error){
        if(token!=self->_token) return;
        if(error||!bytes.length||bytes.length>100ULL*1024*1024) { [self finish:error?:-4]; return; }
        dispatch_async(self->_io,^{
            BOOL ok=[bytes writeToFile:imagePath(dir,i) atomically:YES];
            dispatch_async(dispatch_get_main_queue(),^{
                if(token!=self->_token) return;
                if(!ok) { [self finish:-14]; return; }
                if(MPVerbose()) MPEvent(self->_active[@"chapter"][@"source"],@"Download",0,[NSString stringWithFormat:@"Page %@/%@",@(i+1),@(total)]);
                self->_active[@"page"]=@(i+1);
                self->_active[@"bytes"]=@([self->_active[@"bytes"] unsignedLongLongValue]+bytes.length);
                [self notify]; [self step];
            });
        });
    }];
}
- (void)prepareFolder:(NSUInteger)n {
    NSUInteger token=_token;
    NSString *dir=folder(_root,_active[@"chapter"]);
    NSDictionary *book=_active[@"book"],*revision=@{@"count":@(n),@"revision":_provider.revision};
    dispatch_async(_io,^{
        NSFileManager *fm=NSFileManager.defaultManager;
        NSString *meta=[dir stringByAppendingPathComponent:@"partial.json"];
        BOOL ok=YES;
        if([fm fileExistsAtPath:dir]&&![jsonAt(meta) isEqual:revision]) {
            // Never erase an unrecognized folder when a manifest changes.
            NSArray *files=[fm contentsOfDirectoryAtPath:dir error:NULL];
            ok=files&&(!files.count||jsonAt(meta)!=nil);
            for(NSString *name in files) if(ok&&MPImage(name))
                ok=[fm removeItemAtPath:[dir stringByAppendingPathComponent:name] error:NULL];
        }
        ok=ok&&[fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL]&&
            saveJSON(book,[dir.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"manga.json"])&&saveJSON(revision,meta);
        NSUInteger i=0;
        unsigned long long size=0;
        while(ok&&i<n) {
            unsigned long long bytes=fileBytes(imagePath(dir,i));
            if(bytes<12) break;
            size+=bytes; i++;
        }
        dispatch_async(dispatch_get_main_queue(),^{
            if(token!=self->_token) return;
            if(!ok) { [self finish:-14]; return; }
            self->_active[@"page"]=@(i); self->_active[@"bytes"]=@(size); self->_active[@"total"]=@(n);
            [self notify]; [self step];
        });
    });
}
- (void)start {
    if(_removing||_paused||_active||_diskError) return;
    NSTimeInterval delay=_next-NSDate.date.timeIntervalSince1970;
    if(delay>0) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(delay*NSEC_PER_SEC)),dispatch_get_main_queue(),^{ [self start]; });
        return;
    }
    for(NSMutableDictionary *job in _list) if(![job[@"done"] boolValue]&&!job[@"error"]) { _active=job; break; }
    if(!_active) return;
    _revision++; _active[@"active"]=@YES;
    NSMutableDictionary *ch=[_active[@"chapter"] mutableCopy]; ch[@"downloadSaver"]=_active[@"saver"];
    _provider=[_sources pages:ch]; _provider.downloading=YES;
    if(!_provider) { [self finish:-8]; return; }
    NSUInteger token=++_token; [self notify];
    _task=[_provider prepare:^(NSNumber *count,NSInteger e){
        if(token!=self->_token) return;
        NSUInteger n=count.unsignedIntegerValue;
        if(e||!n||n>100000) [self finish:e?:-5];
        else [self prepareFolder:n];
    }];
}
@end

#include <math.h>
#import "MPCore.h"

NSArray *MPModes(void) { return @[@"rtl",@"ltr",@"vertical",@"rtl2",@"ltr2"]; }
NSString *MPText(id value) { return [value isKindOfClass:NSString.class] ? value : @""; }
NSString *MPKey(NSDictionary *chapter) {
    return [NSString stringWithFormat:@"%@:%@", chapter[@"kind"], chapter[@"ident"]];
}
NSArray *MPLanguages(NSArray *values) {
    NSMutableArray *out=[NSMutableArray array];
    for(id lang in values) if([@[@"pt-br",@"en",@"es-la",@"es",@"pt",@"ja",@"fr",@"it",@"de",@"ru",@"pl",@"tr",@"id",@"vi",@"ko",@"zh",@"zh-hk",@"uk",@"ar"] containsObject:lang] && ![out containsObject:lang]) [out addObject:lang];
    return out.count ? out : @[@"pt-br",@"en"];
}
BOOL MPImage(NSString *path) {
    return [@[@"jpg",@"jpeg",@"jfif",@"png",@"gif",@"webp",@"avif",@"bmp",@"tif",@"tiff"] containsObject:path.pathExtension.lowercaseString];
}
static BOOL numeric(NSString *s) {
    if(!s.length) return NO;
    NSScanner *scanner=[NSScanner scannerWithString:s];
    double value;
    return [scanner scanDouble:&value]&&scanner.isAtEnd&&isfinite(value);
}
static NSComparisonResult comparePart(NSString *a,NSString *b) {
    BOOL na=numeric(a),nb=numeric(b);
    if(na&&nb) return [@(a.doubleValue) compare:@(b.doubleValue)];
    if(na!=nb) return na?NSOrderedDescending:NSOrderedAscending;
    return [a compare:b options:NSNumericSearch];
}
NSArray *MPSorted(NSArray *chapters) {
    BOOL volumes=chapters.count>0;
    for(NSDictionary *c in chapters) if(!MPText(c[@"volume"]).length) { volumes=NO; break; }
    return [chapters sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSString *av=MPText(a[@"volume"]),*bv=MPText(b[@"volume"]);
        NSComparisonResult v=comparePart(av,bv);
        if(volumes&&v) return v;
        NSComparisonResult n=comparePart(MPText(a[@"number"]),MPText(b[@"number"]));
        return n?:v?:[MPText(a[@"readableAt"]) compare:MPText(b[@"readableAt"])]?:[MPKey(a) compare:MPKey(b)];
    }];
}
static BOOL playable(NSDictionary *c) {
    return !MPText(c[@"externalURL"]).length&&([c[@"pageCountUnknown"] boolValue]||[c[@"pages"] integerValue]>0);
}
static BOOL sameChapter(NSDictionary *a,NSDictionary *b) {
    NSString *n=MPText(a[@"number"]);
    return n.length&&comparePart(n,MPText(b[@"number"]))==NSOrderedSame&&
        comparePart(MPText(a[@"volume"]),MPText(b[@"volume"]))==NSOrderedSame;
}
static NSInteger locate(NSArray *rows,NSString *key) {
    for(NSUInteger i=0;i<rows.count;i++) if([MPKey(rows[i]) isEqual:key]) return (NSInteger)i;
    return -1;
}
static int preference(NSDictionary *c,NSDictionary *from) {
    return 2*[c[@"lang"] isEqual:from[@"lang"]]+[c[@"group"] isEqual:from[@"group"]];
}
NSDictionary *MPNeighbor(NSArray *rows,NSDictionary *current,BOOL forward) {
    NSInteger i=locate(rows,MPKey(current)),step=forward?1:-1;
    if(i<0) return nil;
    NSDictionary *best=nil;
    for(i+=step;i>=0&&i<(NSInteger)rows.count;i+=step) {
        NSDictionary *c=rows[i];
        if(best&&!sameChapter(c,best)) break;
        if(!playable(c)||sameChapter(c,current)) continue;
        if(!best||preference(c,current)>preference(best,current)) best=c;
    }
    return best;
}
NSDictionary *MPNext(NSArray *chapters, NSDictionary *current) {
    return MPNeighbor(MPSorted(chapters),current,YES);
}
NSDictionary *MPContinue(NSArray *rows,NSString *last,NSDictionary *progress) {
    NSInteger i=locate(rows,last);
    if(i>=0&&playable(rows[i])) {
        NSDictionary *c=rows[i];
        return [progress[last][@"read"] boolValue]?(MPNeighbor(rows,c,YES)?:c):c;
    }
    for(NSDictionary *c in rows) if(playable(c)) return c;
    return nil;
}
NSArray *MPUnreadBatch(NSArray *rows,NSDictionary *start,NSDictionary *progress,NSSet *busy,NSUInteger limit,BOOL all) {
    NSMutableArray *out=[NSMutableArray array];
    NSInteger index=start?locate(rows,MPKey(start)):-1;
    NSUInteger i=all||index<0?0:(NSUInteger)index;
    while(i&&sameChapter(rows[i-1],rows[i])) i--;
    while(i<rows.count&&out.count<limit) {
        NSDictionary *first=rows[i],*best=nil;
        BOOL skip=NO;
        do {
            NSDictionary *c=rows[i++];
            if(!playable(c)) continue;
            if([busy containsObject:MPKey(c)]||[progress[MPKey(c)][@"read"] boolValue]) skip=YES;
            if(!best||[MPKey(c) isEqual:MPKey(start)]||(![MPKey(best) isEqual:MPKey(start)]&&preference(c,start)>preference(best,start))) best=c;
        } while(i<rows.count&&sameChapter(first,rows[i]));
        if(best&&!skip) [out addObject:best];
    }
    return out;
}
NSArray *MPMarkRange(NSArray *rows,NSDictionary *selected,BOOL through) {
    NSInteger index=locate(rows,MPKey(selected));
    NSMutableArray *targets=[NSMutableArray array];
    if(index<0) return targets;
    for(NSInteger i=through?0:index;i<=index;i++) {
        NSDictionary *c=rows[i];
        if(![c[@"externalURL"] length]&&(i==index||!sameChapter(c,selected))) [targets addObject:c];
    }
    return targets;
}
BOOL MPMarkChapters(NSDictionary *state,NSString *book,NSArray *rows,NSDictionary *selected,BOOL read) {
    if(!rows.count) return NO;
    NSMutableDictionary *progress=state[@"progress"];
    for(NSDictionary *ch in rows) {
        NSString *key=MPKey(ch);
        NSMutableDictionary *entry=[progress[key] mutableCopy]?:[NSMutableDictionary dictionary];
        entry[@"read"]=@(read);
        if(!read&&[entry[@"c"] integerValue]>0&&[entry[@"p"] integerValue]+1>=[entry[@"c"] integerValue])
            entry[@"p"]=@0;
        if([key isEqual:MPKey(selected)]) entry[@"t"]=@(NSDate.date.timeIntervalSince1970);
        progress[key]=entry;
    }
    state[@"lastKey"][book]=MPKey(selected);
    return YES;
}
NSString *MPMessage(NSString *lang, NSInteger code) {
    NSDictionary *messages=@{
      @(-18):@[@"Search returned no titles.",@"A busca não retornou títulos."],
      @(-19):@[@"Series ID absent from the first results page.",@"O ID da série não apareceu na primeira página de resultados."],
      @(-17):@[@"The source has restricted the chapter list for this series.",@"A fonte restringiu a lista de capítulos desta série."],
      @(-15):@[@"This PDF is password protected.",@"Este PDF está protegido por senha."],
      @(-16):@[@"Cannot read this PDF. Check the file.",@"Não foi possível ler o PDF. Verifique o arquivo."],
      @(-14):@[@"Cannot save files. Check available storage.",@"Não foi possível gravar. Confira o espaço disponível."],
      @(-1):@[@"Request failed. Try again later.",@"A solicitação falhou. Tente mais tarde."],
      @(-9):@[@"DNS could not find the source host. Try later.",@"O DNS não encontrou o servidor da fonte. Tente mais tarde."],
      @(-10):@[@"Could not reach the server. Try later.",@"Não foi possível conectar ao servidor. Tente mais tarde."],
      @(-11):@[@"The server timed out. Try again.",@"O servidor demorou para responder. Tente novamente."],
      @(-12):@[@"TLS connection failed. Check date and time.",@"A conexão TLS falhou. Confira a data e a hora."],
      @(-13):@[@"The source redirected to an unsupported address. Open its website.",@"A fonte redirecionou para um endereço incompatível. Abra o site."],
      @(-2):@[@"Certificate refused. Check the iPad date and time.",@"Certificado recusado. Confira a data e a hora do iPad."],
      @(-3):@[@"A browser check is required. Open the site in a browser.",@"Verificação necessária. Abra o site no navegador."],
      @(-4):@[@"File too large. Try a smaller file.",@"Arquivo grande demais. Tente um arquivo menor."],
      @(-5):@[@"Invalid data. Try again.",@"Dados inválidos. Tente novamente."],
      @(-6):@[@"File unavailable. Check the file.",@"Arquivo indisponível. Verifique o arquivo."],
      @(-7):@[@"This chapter needs the website. Open it in a browser.",@"Este capítulo requer o site. Abra no navegador."],
      @(-8):@[@"Source unavailable. Check Settings.",@"Fonte indisponível. Confira os ajustes."],
      @(403):@[@"Access refused. Open the website.",@"Acesso recusado. Abra o site."],
      @(429):@[@"Too many requests. Try again in a minute.",@"Muitas solicitações. Tente novamente em um minuto."]};
    NSArray *pair=messages[@(code)];
    if(pair) return MPTranslate(lang,pair[0],pair[1]);
    return [NSString stringWithFormat:MPTranslate(lang,@"HTTP error %ld. Try again.",@"Erro HTTP %ld. Tente novamente."),(long)code];
}

static NSDictionary *defaults(void) {
    return @{@"settings":@{@"uiLang":@"en",@"langs":@[@"pt-br",@"en"],@"mode":@"rtl",@"twoUp":@YES,
        @"saver":@YES,@"awake":@YES,@"auto":@YES,@"readerBackground":@2,@"theme":@0,@"accent":@0,@"lastCheck":@0,@"unseen":@0},
        @"library":@[],@"progress":@{},@"backgrounds":@{},@"modes":@{},@"pairs":@{},@"blankPages":@{},@"lastKey":@{},@"seen":@{},@"recents":@[],@"updates":@[],@"baselines":@{}};
}
static NSMutableDictionary *load(NSString *file) {
    NSData *data=[NSData dataWithContentsOfFile:file];
    id obj=data?[NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers error:NULL]:nil;
    if(![obj isKindOfClass:NSDictionary.class] || !obj[@"settings"]) return nil;
    NSDictionary *base=defaults();
    // Upgrading keeps the original black reader until the user chooses otherwise.
    if(!obj[@"settings"][@"readerBackground"]) obj[@"settings"][@"readerBackground"]=@0;
    for(NSString *key in base) {
        Class expected=[base[key] isKindOfClass:NSArray.class]?NSArray.class:NSDictionary.class;
        if(obj[key] && ![obj[key] isKindOfClass:expected]) return nil;
        if(!obj[key]) obj[key]=[base[key] mutableCopy];
    }
    for(NSString *k in base[@"settings"]) if(!obj[@"settings"][k]) obj[@"settings"][k]=base[@"settings"][k];
    id langs=obj[@"settings"][@"langs"];
    obj[@"settings"][@"langs"]=MPLanguages([langs isKindOfClass:NSArray.class]?langs:nil);
    return obj;
}
static NSString *remap(NSString *value,NSString *from,NSString *to) {
    if(!value) return nil;
    for(NSString *prefix in @[@"",@"dir:",@"file:"]) {
        NSString *start=[prefix stringByAppendingString:from];
        if([value isEqual:start]||[value hasPrefix:[start stringByAppendingString:@"/"]])
            return to?[NSString stringWithFormat:@"%@%@%@",prefix,to,[value substringFromIndex:start.length]]:nil;
    }
    return value;
}

@implementation MPTrackedCache {
    NSCache *_data;
    NSMutableDictionary *_costs;
}
- (instancetype)init {
    if((self=[super init])) {
        _data=[NSCache new]; _costs=[NSMutableDictionary dictionary];
    }
    return self;
}
- (id)objectForKey:(NSString *)key { return [_data objectForKey:key]; }
- (void)setObject:(id)value forKey:(NSString *)key cost:(NSUInteger)cost {
    _data.totalCostLimit=_totalCostLimit; _data.countLimit=_countLimit;
    [_data setObject:value forKey:key cost:cost];
    _costs[key]=@(cost);
    if(_costs.count>MAX(32,_countLimit*2)) [self estimatedBytes];
}
- (unsigned long long)estimatedBytes {
    unsigned long long total=0;
    for(NSString *k in _costs.allKeys) {
        if([_data objectForKey:k]) total+=[_costs[k] unsignedLongLongValue];
        else [_costs removeObjectForKey:k];
    }
    return total;
}
- (void)removeAllObjects { [_data removeAllObjects]; [_costs removeAllObjects]; }
@end

@implementation MPStore {
    NSString *_file, *_backup;
    dispatch_queue_t _writer;
    BOOL _pending, _notify;
}
- (instancetype)initWithRoot:(NSString *)root {
    if(!(self=[super init])) return nil;
    _root=[root copy];
    _writer=dispatch_queue_create("io.github.mangapadplus.state",DISPATCH_QUEUE_SERIAL);
    for(NSString *dir in @[@"Manga",@"Downloads",@"Lists",@"LibraryCovers",@"Covers",@".cache"])
        if(![[NSFileManager defaultManager] createDirectoryAtPath:[root stringByAppendingPathComponent:dir] withIntermediateDirectories:YES attributes:nil error:NULL]) return nil;
    _file=[root stringByAppendingPathComponent:@"state.json"];
    _backup=[_file stringByAppendingString:@".bak"];
    _state=load(_file)?:load(_backup);
    if(!_state) {
        _state=[NSMutableDictionary dictionary];
        NSDictionary *base=defaults();
        for(NSString *key in base) _state[key]=[base[key] mutableCopy];
        _state[@"settings"][@"uiLang"]=MPDetectLanguage([NSLocale preferredLanguages]);
    }
    return self;
}
- (NSString *)listFile:(NSString *)key {
    // Every file also carries the full source key so a hash collision cannot mix editions.
    NSData *bytes=[key dataUsingEncoding:NSUTF8StringEncoding];
    const unsigned char *p=bytes.bytes;
    uint64_t value=14695981039346656037ULL;
    for(NSUInteger i=0;i<bytes.length;i++) value=(value^p[i])*1099511628211ULL;
    return [_root stringByAppendingPathComponent:[NSString stringWithFormat:@"Lists/%016llx.json",(unsigned long long)value]];
}
- (NSString *)coverFile:(NSString *)key {
    return [[_root stringByAppendingPathComponent:@"LibraryCovers"] stringByAppendingPathComponent:[self listFile:key].lastPathComponent];
}
- (BOOL)saveCover:(NSData *)data key:(NSString *)key {
    if(!key.length||!data.length) return NO;
    NSDictionary *entry=@{@"key":key,@"thumbnail":[data base64EncodedStringWithOptions:0]};
    return [[NSJSONSerialization dataWithJSONObject:entry options:0 error:NULL] writeToFile:[self coverFile:key] atomically:YES];
}
- (NSData *)coverForKey:(NSString *)key {
    NSData *bytes=[NSData dataWithContentsOfFile:[self coverFile:key]];
    if(!bytes.length) return nil;
    id entry=[NSJSONSerialization JSONObjectWithData:bytes options:0 error:NULL];
    if(![entry isKindOfClass:NSDictionary.class]||![entry[@"key"] isEqual:key]) return nil;
    return [[NSData alloc] initWithBase64EncodedString:MPText(entry[@"thumbnail"]) options:0];
}
- (void)deleteCover:(NSString *)key {
    if([self coverForKey:key]) [[NSFileManager defaultManager] removeItemAtPath:[self coverFile:key] error:NULL];
}
- (BOOL)removeLibraryKey:(NSString *)key {
    NSMutableArray *rows=_state[@"library"];
    for(NSUInteger i=0;i<rows.count;i++) {
        NSDictionary *row=rows[i];
        if(![row[@"key"] isEqual:key]) continue;
        NSDictionary *editions=_state[@"editions"][key];
        [rows removeObjectAtIndex:i]; [_state[@"editions"] removeObjectForKey:key];
        if([self flush]) { [self changed]; return YES; }
        [rows insertObject:row atIndex:i];
        if(editions) _state[@"editions"][key]=editions;
        return NO;
    }
    return YES;
}
- (BOOL)saveList:(NSArray *)items key:(NSString *)key {
    if(!key.length||!items.count) return NO;
    NSData *data=[NSJSONSerialization dataWithJSONObject:@{@"key":key,@"items":items} options:0 error:NULL];
    return [data writeToFile:[self listFile:key] atomically:YES];
}
- (NSArray *)listForKey:(NSString *)key {
    NSData *data=[NSData dataWithContentsOfFile:[self listFile:key]];
    id raw=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
    if(![raw isKindOfClass:NSDictionary.class]||![key isEqual:raw[@"key"]]||![raw[@"items"] isKindOfClass:NSArray.class]) return nil;
    for(id ch in raw[@"items"]) {
        if(![ch isKindOfClass:NSDictionary.class]||!MPText(ch[@"ident"]).length||!MPText(ch[@"kind"]).length||
           ![key isEqual:[NSString stringWithFormat:@"%@:%@",ch[@"kind"],ch[@"mangaId"]]]) return nil;
    }
    return raw[@"items"];
}
- (unsigned long long)temporaryBytes:(BOOL *)complete {
    NSFileManager *fm=[NSFileManager defaultManager];
    unsigned long long bytes=0;
    BOOL ok=YES;
    for(NSString *dir in @[@".cache",@"Covers"]) {
        NSString *path=[_root stringByAppendingPathComponent:dir];
        if(![[fm attributesOfItemAtPath:path error:NULL][NSFileType] isEqual:NSFileTypeDirectory]) { ok=NO; continue; }
        NSDirectoryEnumerator *files=[fm enumeratorAtPath:path];
        if(!files) ok=NO;
        for(NSString *name in files) {
            NSDictionary *attrs=[fm attributesOfItemAtPath:[path stringByAppendingPathComponent:name] error:NULL];
            if(!attrs) ok=NO;
            if([attrs[NSFileType] isEqual:NSFileTypeRegular]) bytes+=[attrs[NSFileSize] unsignedLongLongValue];
        }
    }
    if(complete) *complete=ok;
    return bytes;
}
- (BOOL)clearTemporaryFiles {
    NSFileManager *fm=[NSFileManager defaultManager];
    BOOL ok=YES;
    for(NSString *dir in @[@".cache",@"Covers"]) {
        NSString *path=[_root stringByAppendingPathComponent:dir];
        if(![[fm attributesOfItemAtPath:path error:NULL][NSFileType] isEqual:NSFileTypeDirectory]) {
            ok=NO; continue;
        }
        NSArray *entries=[fm contentsOfDirectoryAtPath:path error:NULL];
        if(!entries) ok=NO;
        for(NSString *name in entries)
            if(![fm removeItemAtPath:[path stringByAppendingPathComponent:name] error:NULL]) ok=NO;
    }
    return ok;
}
// Capture a consistent snapshot before handing immutable data to the serial
// writer. A synchronous save always waits behind previously scheduled writes.
- (BOOL)persist:(BOOL)wait {
    _pending=NO;
    NSData *out=[NSJSONSerialization dataWithJSONObject:_state options:0 error:NULL];
    if(!out) return NO;
    NSString *path=_file,*backup=_backup;
    __block BOOL ok=NO;
    dispatch_block_t write=^{ @autoreleasepool {
        if(load(path)&&![[NSData dataWithContentsOfFile:path] writeToFile:backup atomically:YES]) {
            NSLog(@"Could not back up MangaPad+ state");
            return;
        }
        ok=[out writeToFile:path atomically:YES];
        if(!ok) NSLog(@"Could not write MangaPad+ state");
    }};
    if(wait) { dispatch_sync(_writer,write); return ok; }
    dispatch_async(_writer,write);
    return YES;
}
- (BOOL)flush { return [self persist:YES]; }
- (NSString *)modeForSeries:(NSString *)key longStrip:(BOOL)strip {
    NSString *mode=_state[@"modes"][key];
    if(!mode||![MPModes() containsObject:mode]) {
        mode=strip?@"vertical":_state[@"settings"][@"mode"];
        if(!mode||![MPModes() containsObject:mode]) mode=@"rtl";
        _state[@"modes"][key]=mode;
        [self changed];
    }
    return mode;
}
- (BOOL)saveBlanks:(NSArray *)pages chapter:(NSString *)key {
    if(!key.length) return NO;
    NSMutableDictionary *entries=_state[@"blankPages"];
    NSArray *old=entries[key];
    if(pages.count) entries[key]=[pages copy]; else [entries removeObjectForKey:key];
    if([self flush]) { [self changed]; return YES; }
    entries[key]=old;
    return NO;
}
- (BOOL)saveMode:(NSString *)mode shifted:(BOOL)shift series:(NSString *)key {
    if(!key.length||![MPModes() containsObject:mode]) return NO;
    _state[@"modes"][key]=mode;
    _state[@"pairs"][key]=@(shift);
    [self changed];
    return [self flush];
}
- (void)changed {
    if(!_notify) {
        _notify=YES;
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_notify=NO;
            [[NSNotificationCenter defaultCenter] postNotificationName:@"MPStoreChanged" object:self];
        });
    }
    if(_pending) return;
    _pending=YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
        if(self->_pending && ![self persist:NO]) NSLog(@"Could not save MangaPad+ state");
    });
}
- (BOOL)clearFileRecents {
    NSMutableArray *history=_state[@"recents"];
    NSArray *before=[history copy];
    for(NSString *key in before)
        if([key hasPrefix:@"file:"]||[key hasPrefix:@"dir:"]) [history removeObject:key];
    if([self flush]) { [self changed]; return YES; }
    _state[@"recents"]=[before mutableCopy];
    return NO;
}
- (NSInteger)resumeFile:(NSString *)key count:(NSInteger)count {
    NSDictionary *entry=_state[@"progress"][key];
    if(!entry) {
        NSString *canonical=key.precomposedStringWithCanonicalMapping;
        for(NSString *other in _state[@"progress"]) {
            if([other.precomposedStringWithCanonicalMapping isEqual:canonical]) {
                entry=_state[@"progress"][other]; break;
            }
        }
    }
    // Completion is permanent, but a subsequent reread has its own position.
    NSInteger page=[entry[@"p"] integerValue];
    return page>=0&&page<count-1?page:0;
}
- (void)record:(NSString *)key page:(NSInteger)p count:(NSInteger)n {
    if(p<0||p>=n||!key.length) return;
    BOOL read=(p==n-1 || [_state[@"progress"][key][@"read"] boolValue]);
    _state[@"progress"][key]=@{@"p":@(p),@"c":@(n),@"read":@(read),@"t":@([NSDate date].timeIntervalSince1970)};
    NSMutableArray *a=_state[@"recents"];
    [a removeObject:key]; [a insertObject:key atIndex:0];
    while(a.count>10) [a removeLastObject];
    [self changed];
}
- (void)move:(NSString *)from to:(NSString *)to {
    if(!from.length) return;
    for(NSString *bucket in @[@"progress",@"pairs",@"blankPages",@"modes",@"backgrounds",@"lastKey",@"seen",@"pdfFit"]) {
        NSMutableDictionary *owner=[bucket isEqual:@"pdfFit"]?_state[@"settings"]:_state;
        NSMutableDictionary *d=owner[bucket];
        if(!d.count) continue;
        if(![d isKindOfClass:NSMutableDictionary.class]) owner[bucket]=d=[d mutableCopy];
        for(NSString *k in d.allKeys) {
            NSString *key=remap(k,from,to);
            id v=d[k];
            if([v isKindOfClass:NSString.class]) v=remap(v,from,to);
            if([key isEqual:k]&&[v isEqual:d[k]]) continue;
            [d removeObjectForKey:k];
            if(key && v) d[key]=v;
        }
    }
    for(NSString *bucket in @[@"recents",@"library",@"updates"]) {
        NSMutableArray *a=_state[bucket];
        for(NSInteger i=(NSInteger)a.count-1;i>=0;i--) {
            id item=a[i];
            if([item isKindOfClass:NSString.class]) item=remap(item,from,to);
            else if([item isKindOfClass:NSDictionary.class]) {
                item=[item mutableCopy];
                for(NSString *field in @[@"key",@"path",@"ident",@"lastKey",@"coverFile"]) {
                    if(![item[field] isKindOfClass:NSString.class]) continue;
                    NSString *mapped=remap(item[field],from,to);
                    if(!mapped && ![field isEqual:@"lastKey"] && ![field isEqual:@"coverFile"]) { item=nil; break; }
                    item[field]=mapped;
                }
            }
            if(item) a[i]=item; else [a removeObjectAtIndex:i];
        }
    }
    [self changed];
}
@end

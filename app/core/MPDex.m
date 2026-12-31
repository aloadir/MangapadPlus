#include <string.h>
#import "MPSources.h"

static NSDictionary *dict(id x) { return [x isKindOfClass:NSDictionary.class]?x:@{}; }
static NSArray *list(id x) { return [x isKindOfClass:NSArray.class]?x:@[]; }
static NSString *esc(NSString *s) {
    if([s isEqual:@"."] || [s isEqual:@".."]) return @"";
    return [s stringByAddingPercentEncodingWithAllowedCharacters:
        [NSCharacterSet characterSetWithCharactersInString:@"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._~"]];
}
static NSString *localized(id field,NSString *lang) {
    NSDictionary *d=dict(field);
    for(NSString *k in [@[lang,@"en",@"pt-br",@"ja-ro"] arrayByAddingObjectsFromArray:d.allKeys])
        if(MPText(d[k]).length) return d[k];
    return @"";
}
static NSString *relation(NSDictionary *item,NSString *type,NSString *attr) {
    NSMutableArray *names=[NSMutableArray array];
    for(id rel in list(item[@"relationships"])) {
        if(![dict(rel)[@"type"] isEqual:type]) continue;
        NSString *name=MPText(dict(dict(rel)[@"attributes"])[attr]);
        if(name.length) [names addObject:name];
    }
    return [names componentsJoinedByString:@", "];
}
static NSDictionary *model(id obj,NSString *lang,NSString *series) {
    NSDictionary *item=dict(obj), *a=dict(item[@"attributes"]);
    NSString *ident=MPText(item[@"id"]);
    if(!esc(ident).length || !a.count) return nil;
    if(series) {
        NSString *external=MPText(a[@"externalUrl"]);
        NSNumber *pages=[a[@"pages"] isKindOfClass:NSNumber.class]?a[@"pages"]:@0;
        if(pages.integerValue<=0 && !external.length) return nil;
        return @{@"kind":@"md",@"ident":ident,@"mangaId":series,@"number":MPText(a[@"chapter"]),
            @"volume":MPText(a[@"volume"]),@"title":MPText(a[@"title"]),@"lang":MPText(a[@"translatedLanguage"]),
            @"group":relation(item,@"scanlation_group",@"name"),@"readableAt":MPText(a[@"readableAt"]),
            @"externalURL":external,@"pages":pages};
    }
    BOOL strip=NO;
    for(id tag in list(a[@"tags"]))
        if([dict(dict(dict(tag)[@"attributes"])[@"name"])[@"en"] isEqual:@"Long Strip"]) strip=YES;
    NSMutableArray *lines=[NSMutableArray array];
    for(NSString *line in [localized(a[@"description"],lang) componentsSeparatedByString:@"\n"]) {
        if([line hasPrefix:@"---"]) break;
        [lines addObject:line];
    }
    NSString *cover=relation(item,@"cover_art",@"fileName");
    return @{@"ident":ident,@"title":localized(a[@"title"],lang),@"author":relation(item,@"author",@"name"),
        @"desc":[lines componentsJoinedByString:@"\n"],@"status":MPText(a[@"status"]),@"coverFile":cover,
        @"coverURL":cover.length?[NSString stringWithFormat:@"https://uploads.mangadex.org/covers/%@/%@.256.jpg",esc(ident),esc(cover)]:@"",
        @"originalLang":MPText(a[@"originalLanguage"]),@"langs":[list(a[@"availableTranslatedLanguages"]) filteredArrayUsingPredicate:
        [NSPredicate predicateWithBlock:^BOOL(id v,NSDictionary *bindings){return MPText(v).length>0;}]],@"longStrip":@(strip)};
}

@implementation MPDex
- (instancetype)initWithHTTP:(MPHTTP *)http {
    if((self=[super init])) { _http=http; _languages=MPLanguages(nil); _language=@"en"; }
    return self;
}
- (NSString *)filters:(BOOL)feed {
    NSMutableString *s=[NSMutableString string];
    for(NSString *l in MPLanguages(self.languages))
        [s appendFormat:@"&%@%%5B%%5D=%@",feed?@"translatedLanguage":@"availableTranslatedLanguage",l];
    for(NSString *r in @[@"safe",@"suggestive",@"erotica"]) [s appendFormat:@"&contentRating%%5B%%5D=%@",r];
    return s;
}
- (MPTask *)request:(NSString *)path priority:(NSInteger)p reply:(MPReply)reply {
    return [_http get:[@"https://api.mangadex.org" stringByAppendingString:path] priority:p jsonBody:nil reply:^(id response,NSInteger error) {
        NSDictionary *result=error?nil:dict([NSJSONSerialization JSONObjectWithData:response[@"bytes"] options:0 error:NULL]);
        if(![result[@"result"] isEqual:@"ok"]) { reply(nil,error?:-5); return; }
        reply(result,0);
    }];
}
- (MPTask *)items:(NSString *)path seriesID:(NSString *)ident reply:(MPReply)reply {
    return [self request:path priority:1 reply:^(id json,NSInteger error){
        if(error||![json[@"data"] isKindOfClass:NSArray.class]) { reply(nil,error?:-5); return; }
        NSMutableArray *out=[NSMutableArray array];
        for(id raw in json[@"data"]) {
            NSDictionary *m=model(raw,self.language,ident);
            if(m) [out addObject:m];
        }
        id total=json[@"total"];
        reply(@{@"items":ident?MPSorted(out):out,@"received":@([json[@"data"] count]),
                @"total":[total isKindOfClass:NSNumber.class]?total:@(out.count)},0);
    }];
}
- (MPTask *)search:(NSString *)query order:(NSString *)order offset:(NSUInteger)offset reply:(MPReply)reply {
    if(offset>=10000) { reply(nil,-5); return nil; }
    NSString *sort=query.length?@"order%5Brelevance%5D=desc&title=":
        [order isEqual:@"latest"]?@"order%5BlatestUploadedChapter%5D=desc":@"order%5BfollowedCount%5D=desc";
    NSString *path=[NSString stringWithFormat:@"/manga?limit=%lu&offset=%lu&includes%%5B%%5D=author&includes%%5B%%5D=cover_art&hasAvailableChapters=true&%@%@%@",
        (unsigned long)MIN(30,10000-offset),(unsigned long)offset,sort,esc(query?:@""),[self filters:NO]];
    return [self items:path seriesID:nil reply:reply];
}
- (MPTask *)series:(NSString *)ident reply:(MPReply)reply {
    NSString *path=[NSString stringWithFormat:@"/manga/%@?includes%%5B%%5D=author&includes%%5B%%5D=cover_art",esc(ident)];
    return [self request:path priority:1 reply:^(id json,NSInteger error){
        NSDictionary *m=model(json[@"data"],self.language,nil);
        reply(m,error?error:(m?0:-5));
    }];
}
- (MPTask *)feed:(NSString *)ident offset:(NSUInteger)offset reply:(MPReply)reply {
    if(offset>=10000) { reply(nil,-5); return nil; }
    NSString *path=[NSString stringWithFormat:@"/manga/%@/feed?limit=%lu&offset=%lu&includes%%5B%%5D=scanlation_group&order%%5Bchapter%%5D=asc%@",
        esc(ident),(unsigned long)MIN(500,10000-offset),(unsigned long)offset,[self filters:YES]];
    return [self items:path seriesID:ident reply:reply];
}
- (MPTask *)recent:(NSString *)ident reply:(MPReply)reply {
    NSString *url=[NSString stringWithFormat:@"/manga/%@/feed?limit=50&offset=0&includes%%5B%%5D=scanlation_group&order%%5BreadableAt%%5D=desc%@",esc(ident),[self filters:YES]];
    return [self items:url seriesID:ident reply:reply];
}
- (MPTask *)manifest:(NSString *)chapter reply:(MPReply)reply {
    return [self request:[@"/at-home/server/" stringByAppendingString:esc(chapter)] priority:0 reply:^(id json,NSInteger error){
        NSDictionary *c=dict(json[@"chapter"]);
        NSURL *url=[NSURL URLWithString:MPText(json[@"baseUrl"])];
        if(![url.scheme isEqual:@"https"]||!url.host.length||url.user||url.password||url.query||url.fragment||
           !esc(MPText(c[@"hash"])).length||!list(c[@"data"]).count) { reply(nil,error?:-5); return; }
        reply(@{@"base":url.absoluteString,@"hash":esc(c[@"hash"]),@"data":c[@"data"],@"data-saver":list(c[@"dataSaver"])},0);
    }];
}
@end

@interface MPPageTask : MPTask
@property(strong) MPTask *child;
@end
@implementation MPPageTask
- (void)cancel { [super cancel]; [self.child cancel]; }
@end

#import "MPZip.h"
@implementation MPPages {
    MPDex *_dex;
    id<MPProvider> _site;
    MPHTTP *_http;
    NSString *_language;
    NSArray *_urls;
    NSString *_chapter, *_path, *_quality;
    NSDictionary *_manifest;
    NSDate *_stamp;
    MPZip *_zip;
    NSArray *_files;
    NSDictionary *_indices;
    NSMutableArray *_pending;
    MPTask *_loading;
}
static dispatch_queue_t fileQueue(void) {
    static dispatch_once_t once;
    static dispatch_queue_t q;
    dispatch_once(&once, ^{q=dispatch_queue_create("io.github.mangapadplus.files",DISPATCH_QUEUE_SERIAL);});
    return q;
}
- (instancetype)initWithProvider:(id<MPProvider>)provider http:(MPHTTP *)http chapter:(NSDictionary *)chapter {
    if((self=[super init])) {
        _site=provider; _http=http; _chapter=[chapter[@"ident"] copy]; _language=[chapter[@"lang"] copy];
    }
    return self;
}
- (instancetype)initWithDex:(MPDex *)dex chapter:(NSString *)ident saver:(BOOL)saver {
    if((self=[super init])) {
        _dex=dex; _chapter=[ident copy]; _quality=saver?@"data-saver":@"data";
        _pending=[NSMutableArray array];
    }
    return self;
}
- (instancetype)initWithPath:(NSString *)path {
    if((self=[super init])) _path=[path copy];
    return self;
}
- (NSUInteger)indexOfFile:(NSString *)name { return [_files indexOfObject:name]; }
- (void)dealloc { mp_close(_zip); }
- (void)refresh:(MPReply)reply {
    [_pending addObject:[reply copy]];
    if(_loading) return;
    _loading=[_dex manifest:_chapter reply:^(id m,NSInteger error) {
        self->_loading=nil;
        self->_manifest=m; self->_stamp=[NSDate date];
        if(![m[self->_quality] count]) self->_quality=@"data";
        NSArray *callbacks=[self->_pending copy];
        [self->_pending removeAllObjects];
        for(MPReply cb in callbacks) cb(m?@([m[self->_quality] count]):nil,error);
    }];
}
- (NSString *)revision {
    if(_dex) return [NSString stringWithFormat:@"%@:%@",_quality,_manifest[@"hash"]];
    // Page paths stay stable across short-lived query strings.
    NSMutableArray *paths=[NSMutableArray array];
    for(NSString *url in _urls) [paths addObject:[NSURL URLWithString:url].path?:@""];
    return [paths componentsJoinedByString:@"\n"];
}
- (MPTask *)prepare:(MPReply)reply {
    if(_site) {
        return [_site request:MPImages value:_chapter order:nil page:1 language:_language reply:^(id urls,NSInteger error){
            self->_urls=urls;
            reply(error?nil:@([urls count]),error);
        }];
    }
    MPTask *task=[MPTask new];
    if(_dex) {
        [self refresh:^(id n,NSInteger e){ if(!task.cancelled) reply(n,e); }];
        return task;
    }
    dispatch_async(fileQueue(),^{
        NSFileManager *fm=[NSFileManager defaultManager];
        BOOL dir=NO;
        NSMutableDictionary *map=[NSMutableDictionary dictionary];
        mp_close(self->_zip); self->_zip=NULL;
        NSString *path=self->_path;
        if([fm fileExistsAtPath:path isDirectory:&dir]) {
            if(dir) {
                for(NSDictionary *row in MPFolder(path)) {
                    NSString *file=row[@"path"];
                    if(![row[@"dir"] boolValue]&&![row[@"pending"] boolValue]&&MPImage(file)) map[file.lastPathComponent]=file;
                }
            } else if(MPImage(path)) map[path.lastPathComponent]=path;
            else {
                self->_zip=mp_open(path.fileSystemRepresentation);
                for(size_t i=0;i<mp_count(self->_zip);i++) {
                    NSString *s=[NSString stringWithUTF8String:mp_name(self->_zip,i)];
                    if(s) map[s]=@(i);
                }
            }
        }
        self->_indices=map;
        self->_files=[map.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a,NSString *b){
            return MPFileOrder(a,b);
        }];
        dispatch_async(dispatch_get_main_queue(),^{ if(!task.cancelled) reply(@(map.count),map.count?0:-6); });
    });
    return task;
}
- (void)fetch:(NSUInteger)i retries:(int)retries task:(MPPageTask *)task reply:(MPReply)reply {
    if(task.cancelled) return;
    if(!_manifest || -_stamp.timeIntervalSinceNow>=840) {
        [self refresh:^(id n,NSInteger error){
            if(task.cancelled) return;
            if(error) reply(nil,error); else [self fetch:i retries:retries task:task reply:reply];
        }];
        return;
    }
    NSArray *names=_manifest[_quality];
    if(i>=names.count||!esc(MPText(names[i])).length) { reply(nil,-5); return; }
    NSString *url=[NSString stringWithFormat:@"%@/%@/%@/%@",_manifest[@"base"],_quality,_manifest[@"hash"],esc(names[i])];
    NSDate *start=[NSDate date];
    NSDictionary *used=_manifest;
    task.child=[_dex.http get:url priority:(self.downloading?4:2) jsonBody:nil reply:^(id response,NSInteger error){
        NSData *data=response[@"bytes"];
        const unsigned char *p=data.bytes;
        BOOL valid=data.length>=12 && ((p[0]==255&&p[1]==216&&p[2]==255)||!memcmp(p,"\211PNG\r\n\032\n",8)||
             !memcmp(p,"GIF8",4)||[MPFormat(data) isEqual:@"AVIF"]||(!memcmp(p,"RIFF",4)&&!memcmp(p+8,"WEBP",4)));
        NSString *host=[NSURL URLWithString:url].host.lowercaseString;
        if(![host isEqual:@"mangadex.org"]&&![host hasSuffix:@".mangadex.org"]) {
            NSDictionary *report=@{@"url":url,@"success":@(valid),@"cached":response[@"cached"]?:@NO,
                @"bytes":@(data.length),@"duration":@((long)(-1000*start.timeIntervalSinceNow))};
            [self->_dex.http get:@"https://api.mangadex.network/report" priority:5 jsonBody:report reply:nil];
        }
        if(task.cancelled) return;
        if(valid) { reply(data,0); return; }
        if(!retries||error==429||error==-3||error==-2||error==-4) { reply(nil,error?:-5); return; }
        if(self->_manifest==used) self->_manifest=nil;
        [self fetch:i retries:retries-1 task:task reply:reply];
    }];
}
- (MPTask *)page:(NSUInteger)i reply:(MPReply)reply {
    MPPageTask *task=[MPPageTask new];
    if(_site) {
        if(i>=_urls.count) { reply(nil,-5); return task; }
        NSString *provider=_site.source;
        BOOL download=self.downloading;
        task.child=[_http get:_urls[i] priority:(self.downloading?4:2) jsonBody:nil reply:^(id response,NSInteger error) {
            if(task.cancelled) return;
            NSData *data=response[@"bytes"];
            const unsigned char *p=data.bytes;
        BOOL valid=data.length>=12 && ((p[0]==255&&p[1]==216&&p[2]==255)||!memcmp(p,"\211PNG\r\n\032\n",8)||
             !memcmp(p,"GIF8",4)||[MPFormat(data) isEqual:@"AVIF"]||(!memcmp(p,"RIFF",4)&&!memcmp(p+8,"WEBP",4)));
            if(error&&[provider isEqual:@"mangaball"])
                MPEvent(provider,@"Image",error,[NSString stringWithFormat:@"Page %@ of %@ · %@ · image request failed",@(i+1),@(self->_urls.count),download?@"download":@"reading"]);
            reply(valid?data:nil,error?error:(valid?0:-5));
        }];
    } else if(_dex) [self fetch:i retries:2 task:task reply:reply];
    else dispatch_async(fileQueue(),^{
        if(task.cancelled) return;
        NSData *data=nil;
        if(i<self->_files.count) {
            id source=self->_indices[self->_files[i]];
            if(self->_zip) {
                size_t n=0;
                void *p=mp_read(self->_zip,[source unsignedIntegerValue],&n);
                if(p) data=[NSData dataWithBytesNoCopy:p length:n freeWhenDone:YES];
            } else {
                NSDictionary *attrs=[[NSFileManager defaultManager] attributesOfItemAtPath:source error:NULL];
                if([attrs[NSFileType] isEqual:NSFileTypeRegular] && [attrs[NSFileSize] unsignedLongLongValue]<=100ULL*1024*1024)
                    data=[NSData dataWithContentsOfFile:source];
            }
        }
        dispatch_async(dispatch_get_main_queue(),^{if(!task.cancelled) reply(data,data.length?0:-6);});
    });
    return task;
}
@end

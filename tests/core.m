#import "MPCore.h"
#import "../app/ui/MPTestProgress.h"
#include <assert.h>
#include <stdlib.h>
#include "MPLayout.h"
@interface MPStore (TestWrites)
- (BOOL)persist:(BOOL)wait;
@end

static dispatch_group_t group;
static void begin(void) { dispatch_group_enter(group); }
static void done(void) { dispatch_group_leave(group); }

#include "reader_stress.h"
#include "providers.h"
#include "offline.h"

static void library(void) {
    MPStore *store=[[MPStore alloc] initWithRoot:@"shelf"];
    NSString *key=@"md:a/b";
    store.state[@"editions"]=[NSMutableDictionary dictionary];
    store.state[@"editions"][key]=@{@"selected":key};
    [store.state[@"library"] addObject:@{@"key":key}];
    [store.state[@"library"] addObject:@{@"key":@"other"}];
    [store record:@"md:chapter" page:1 count:3];
    NSData *image=[@"cover" dataUsingEncoding:NSUTF8StringEncoding];
    assert([store saveCover:image key:key]&&[store flush]&&[store clearTemporaryFiles]);
    MPStore *again=[[MPStore alloc] initWithRoot:@"shelf"];
    assert([[again coverForKey:key] isEqual:image]&&![again coverForKey:@"mangaread:a/b"]);
    assert([again removeLibraryKey:key]);
    [again deleteCover:key];
    MPStore *end=[[MPStore alloc] initWithRoot:@"shelf"];
    assert(![end coverForKey:key]&&!end.state[@"editions"][key]);
    assert([end.state[@"library"] count]==1&&[end.state[@"library"][0][@"key"] isEqual:@"other"]);
    assert([end.state[@"progress"][@"md:chapter"][@"p"] intValue]==1);
    NSLog(@"Library covers survived restart and cache clearing. Removal preserved progress.");
}
static void storage(void) {
    library();
    assert(MPAppLanguages().count==7&&MPAppLanguageNames().count==7);
    assert([MPDetectLanguage(@[@"es-AR"]) isEqual:@"es"]);
    assert([MPDetectLanguage(@[@"pt_PT"]) isEqual:@"pt-br"]);
    assert([MPDetectLanguage((@[@"ja",@"fr-CA"])) isEqual:@"fr"]);
    assert([MPDetectLanguage(@[@"ja"]) isEqual:@"en"]);
    for(NSString *code in MPAppLanguages()) {
        assert([MPDetectLanguage(@[code]) isEqual:code]);
        if([code isEqual:@"pt-br"]||[code isEqual:@"en"]) continue;
        assert(MPStrings(code).count>400);
        assert(![MPMessage(code,403) isEqual:MPMessage(@"en",403)]);
        assert([MPMessage(code,522) containsString:@"522"]);
        assert([MPTranslate(code,@"Missing",@"Ausente") isEqual:@"Missing"]);
    }
    MPStore *langStore=[[MPStore alloc] initWithRoot:@"locale"];
    assert([langStore.state[@"settings"][@"uiLang"] isEqual:MPDetectLanguage([NSLocale preferredLanguages])]);
    langStore.state[@"settings"][@"uiLang"]=@"pl";
    assert([langStore flush]);
    MPStore *reopened=[[MPStore alloc] initWithRoot:@"locale"];
    assert([reopened.state[@"settings"][@"uiLang"] isEqual:@"pl"]);
    MPStore *s=[[MPStore alloc] initWithRoot:@"state"];
    assert(s && [s.state[@"settings"][@"langs"] count]==2);
    assert([[s modeForSeries:@"md:1" longStrip:NO] isEqual:@"rtl"]);
    assert([s saveMode:@"rtl2" shifted:YES series:@"md:1"]);
    assert([s saveMode:@"ltr2" shifted:NO series:@"weebcentral:1"]);
    assert([[s modeForSeries:@"md:2" longStrip:YES] isEqual:@"vertical"]);
    s.state[@"settings"][@"mode"]=@"ltr";
    assert([[s modeForSeries:@"md:3" longStrip:NO] isEqual:@"ltr"]);
    assert([s flush]);
    MPStore *fresh=[[MPStore alloc] initWithRoot:@"state"];
    assert([[fresh modeForSeries:@"md:1" longStrip:YES] isEqual:@"rtl2"]);
    assert([[fresh modeForSeries:@"weebcentral:1" longStrip:NO] isEqual:@"ltr2"]);
    assert([[fresh modeForSeries:@"md:2" longStrip:NO] isEqual:@"vertical"]);
    assert([fresh.state[@"pairs"][@"md:1"] boolValue]);
    assert(![fresh.state[@"pairs"][@"weebcentral:1"] boolValue]);
    for(int code=-9;code>=-13;code--) assert(![MPMessage(@"pt-br",code) containsString:@"Wi-Fi"]);
    NSLog(@"Per-series direction, two-page mode and alignment survived restart");
    [s record:@"file:Serie/1" page:4 count:5];
    [s record:@"file:Serie/1" page:0 count:5];
    [s record:@"file:Serie 2/1" page:0 count:5];
    [s move:@"Serie" to:@"Book"];
    assert([s.state[@"progress"][@"file:Book/1"][@"read"] boolValue]);
    assert(s.state[@"progress"][@"file:Serie 2/1"]);
    NSDictionary *entry=@{@"kind":@"md",@"mangaId":@"a/b",@"ident":@"10"};
    s.state[@"settings"][@"theme"]=@2; s.state[@"settings"][@"accent"]=@4;
    assert([s saveList:@[entry] key:@"md:a/b"]);
    for(NSString *path in @[@"state/.cache/temp",@"state/Covers/temp",@"state/Downloads/book",@"state/Manga/book"])
        assert([@"data" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    BOOL complete=NO;
    assert([s temporaryBytes:&complete]==8 && complete);
    assert([s.state[@"settings"][@"readerBackground"] intValue]==2);
    s.state[@"backgrounds"][@"md:1"]=@1;
    s.state[@"backgrounds"][@"weebcentral:1"]=@0;
    MPTrackedCache *cache=[MPTrackedCache new]; cache.countLimit=5; cache.totalCostLimit=1024;
    [cache setObject:@"a" forKey:@"k" cost:10];
    [cache setObject:@"b" forKey:@"k" cost:20];
    assert(cache.estimatedBytes==20);
    [cache removeAllObjects]; assert(cache.estimatedBytes==0);
    assert([s flush] && [s clearTemporaryFiles]);
    assert([s temporaryBytes:&complete]==0 && complete);
    for(NSString *path in @[@"state/.cache/temp",@"state/Covers/temp"]) assert(![[NSFileManager defaultManager] fileExistsAtPath:path]);
    for(NSString *path in @[@"state/Downloads/book",@"state/Manga/book"]) assert([[NSFileManager defaultManager] fileExistsAtPath:path]);
    MPStore *restored=[[MPStore alloc] initWithRoot:@"state"];
    assert([restored.state[@"backgrounds"][@"md:1"] isEqual:@1]);
    assert([restored.state[@"backgrounds"][@"weebcentral:1"] isEqual:@0]);
    NSLog(@"Cache sizing and per-series backgrounds passed");
    assert([restored.state[@"settings"][@"theme"] intValue]==2 && [restored.state[@"settings"][@"accent"] intValue]==4);
    assert([restored listForKey:@"md:a/b"] && restored.state[@"progress"][@"file:Book/1"]);
    NSLog(@"Theme, accent and cache isolation passed");
    assert(![s listForKey:@"mangafire:a/b"]);
    assert([s flush]);
    [s move:@"Book" to:nil];
    assert(!s.state[@"progress"][@"file:Book/1"]);
    assert([s flush]);
    [@"oops" writeToFile:@"state/state.json" atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    MPStore *r=[[MPStore alloc] initWithRoot:@"state"];
    assert([[[r listForKey:@"md:a/b"] firstObject] isEqual:entry]);
    assert([r.state[@"progress"][@"file:Book/1"][@"read"] boolValue]);
    assert([MPMessage(@"pt-br",429) containsString:@"minuto"]);
    NSLog(@"State, backup, progress and path checks passed");
}
static void groups(void) {
    NSDictionary *cases=@{@"One Piece v03 (2020) [Group].cbz":@"One Piece",@"One_Piece_Vol._12.pdf":@"One Piece",
        @"Naruto - Capítulo 12 - O começo.cbz":@"Naruto",@"Turma da Mônica Jovem #45.cbz":@"Turma da Mônica Jovem",
        @"20th Century Boys 01.cbz":@"20th Century Boys",@"[Scan] Berserk - 041 - Eclipse.cbz":@"Berserk",
        @"Vagabond.v01.c003.cbz":@"Vagabond",@"Dr. Stone cap 5.5.cbz":@"Dr. Stone",@"Volt 3.cbz":@"Volt",@"Akira.pdf":@"Akira"};
    for(NSString *name in cases) {
        NSLog(@"Grouping %@ -> %@",name,MPSeriesName(name));
        assert([MPSeriesName(name) isEqual:cases[name]]);
    }
    assert(!MPSeriesName(@"001.cbz")&&!MPSeriesName(@"Vol 1.cbz"));
    MPStore *s=[[MPStore alloc] initWithRoot:@"groups"];
    NSString *root=MPGroupRoot(s),*a=@"groups/Manga/Saga 2.pdf",*b=@"groups/Manga/Saga 10.cbz";
    NSData *data=[@"original" dataUsingEncoding:NSUTF8StringEncoding];
    assert([data writeToFile:a atomically:YES]&&[data writeToFile:b atomically:YES]);
    NSArray *plan=MPGroupPlan(MPFolder(root));
    assert(plan.count==1&&[plan[0][@"paths"] count]==2);
    assert(!MPGroupFiles(s,@[a],@"../bad"));
    NSString *key=[@"file:" stringByAppendingString:a];
    [s record:key page:9 count:40]; s.state[@"lastKey"][key]=key;
    s.state[@"backgrounds"][key]=@2; s.state[@"settings"][@"pdfFit"]=@{key:@3};
    [s saveMode:@"rtl2" shifted:YES series:key];
    NSArray *blanks=@[@0,@4];
    assert([s saveBlanks:blanks chapter:key]);
    assert([s saveBlanks:@[@2] chapter:@"md:other"]);
    assert([s saveBlanks:@[] chapter:@"md:other"]);
    assert(MPGroupFiles(s,@[a],@"Saga"));
    assert(MPGroupPlan(MPFolder(root)).count==1);
    assert(MPGroupFiles(s,@[b],@"Saga"));
    NSString *dir=MPRenameLocal(s,@"groups/Manga/Saga",@"Shelf");
    assert(dir);
    NSDictionary *info=MPGroupSummary(dir,MPFolder(dir),s.state[@"progress"]);
    assert([info[@"resume"] isEqual:@"file:groups/Manga/Shelf/Saga 2.pdf"]);
    [s record:info[@"resume"] page:39 count:40];
    info=MPGroupSummary(dir,MPFolder(dir),s.state[@"progress"]);
    assert([info[@"read"] intValue]==1&&[info[@"resume"] isEqual:@"file:groups/Manga/Shelf/Saga 10.cbz"]);
    [s record:@"file:groups/Manga/Shelf/Saga 2.pdf" page:9 count:40];
    assert([@"other" writeToFile:a atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    assert(MPUngroup(s,dir));
    s=[[MPStore alloc] initWithRoot:@"groups"];
    NSString *moved=@"file:groups/Manga/Saga 2 (2).pdf";
    assert([s resumeFile:moved count:40]==9&&[s.state[@"lastKey"][moved] isEqual:moved]);
    assert([s.state[@"recents"] containsObject:moved]&&[s.state[@"modes"][moved] isEqual:@"rtl2"]);
    assert([s.state[@"blankPages"][moved] isEqual:blanks]&&!s.state[@"blankPages"][key]);
    assert(!s.state[@"blankPages"][@"md:other"]);
    assert([s.state[@"pairs"][moved] boolValue]&&[s.state[@"backgrounds"][moved] intValue]==2);
    assert([s.state[@"settings"][@"pdfFit"][moved] intValue]==3);
    assert([[NSData dataWithContentsOfFile:[moved substringFromIndex:5]] isEqual:data]);
    assert(![[NSData dataWithContentsOfFile:a] isEqual:data]);
    assert(MPDeleteLocal(s,a)&&!MPDeleteLocal(s,root));
    assert([data writeToFile:@"groups/Manga/1.jpg" atomically:YES]);
    assert([data writeToFile:@"groups/Manga/2.jpg" atomically:YES]);
    [s record:@"dir:groups/Manga" page:0 count:2];
    NSArray *images=@[@"groups/Manga/1.jpg",@"groups/Manga/2.jpg"];
    assert(MPGroupFiles(s,images,@"Pictures"));
    assert(s.state[@"progress"][@"dir:groups/Manga/Pictures"]);
    assert(MPUngroup(s,@"groups/Manga/Pictures"));
    assert(s.state[@"progress"][@"dir:groups/Manga"]);
    NSLog(@"Group proposals, moves, collision handling, progress and preferences passed");
}
static void local(void) {
    NSData *sample=[@"sample" dataUsingEncoding:NSUTF8StringEncoding];
    assert([sample writeToFile:@"standalone.png" atomically:YES]);
    NSFileManager *fm=NSFileManager.defaultManager;
    assert([fm createDirectoryAtPath:@"personal-books/sub" withIntermediateDirectories:YES attributes:nil error:NULL]);
    for(NSString *name in @[@"10.jpg",@"2.JPG",@".hidden.png",@".Remote.cbz.icloud",@"note.txt"])
        assert([sample writeToFile:[@"personal-books" stringByAppendingPathComponent:name] atomically:YES]);
    assert([fm createSymbolicLinkAtPath:@"personal-books/link.jpg" withDestinationPath:@"2.JPG" error:NULL]);
    NSArray *rows=MPFolder(@"personal-books");
    NSLog(@"Folder fixture %@",rows);
    assert(rows.count==4&&[rows[0][@"dir"] boolValue]);
    assert([rows[1][@"path"] isEqual:@"personal-books/2.JPG"]&&[rows[2][@"path"] isEqual:@"personal-books/10.jpg"]);
    assert([rows[3][@"pending"] boolValue]&&[rows[3][@"path"] isEqual:@"personal-books/Remote.cbz"]);
    assert(!MPFirstPage(@"personal-books/link.jpg")&&!MPImport(@"personal-books/note.txt",@"personal-books"));
    assert([MPFirstPage(@"standalone.png") isEqual:sample]);
    NSString *original=MPImport(@"fixture.cbz",@"personal-books");
    NSString *duplicate=MPImport(@"fixture.cbz",@"personal-books");
    assert([original isEqual:@"personal-books/fixture.cbz"]&&[duplicate isEqual:@"personal-books/fixture (2).cbz"]);
    assert([fm contentsEqualAtPath:original andPath:duplicate]&&[fm fileExistsAtPath:@"fixture.cbz"]);
    assert([MPFirstPage(duplicate) isEqual:[@"two" dataUsingEncoding:NSUTF8StringEncoding]]);
    NSString *longName=[[@"a" stringByPaddingToLength:190 withString:@"x" startingAtIndex:0] stringByAppendingString:@".cbz"];
    assert([fm copyItemAtPath:original toPath:longName error:NULL]);
    NSString *shortName=MPImport(longName,@"personal-books");
    assert(shortName.lastPathComponent.length==180&&[shortName.pathExtension isEqual:@"cbz"]);
    MPPages *folder=[[MPPages alloc] initWithPath:@"personal-books"];
    begin();
    [folder prepare:^(id count,NSInteger error){
        assert(!error&&[count intValue]==2&&[folder indexOfFile:@"10.jpg"]==1);
        [folder page:1 reply:^(id data,NSInteger e){
            assert(!e&&[data isEqual:sample]);
            NSLog(@"Local imports, collision handling, placeholders and image sequence passed");
            done();
        }];
    }];
    assert(MPIsPDF(@"comic.PDF")&&MPBookFile(@"comic.pdf")&&!MPArchive(@"comic.pdf")&&!MPImage(@"comic.pdf"));
    assert(!MPIsPDF(@"comic.pdf.cbz"));
    assert([sample writeToFile:@"comic.PDF" atomically:YES]);
    assert([MPImport(@"comic.PDF",@"personal-books") isEqual:@"personal-books/comic.PDF"]);
    assert([[MPFolder(@"personal-books") valueForKey:@"path"] containsObject:@"personal-books/comic.PDF"]);
    assert([MPMessage(@"pt-br",-15) containsString:@"senha"]);
    MPStore *recent=[[MPStore alloc] initWithRoot:@"file-history"];
    [recent record:@"file:comic.PDF" page:12 count:24];
    [recent record:@"md:keep" page:2 count:15];
    [recent record:@"dir:photos" page:1 count:4];
    [recent record:@"file:Café.cbz" page:19 count:20];
    assert([recent resumeFile:@"file:Café.cbz" count:20]==0);
    [recent record:@"file:Café.cbz" page:7 count:20];
    assert([recent flush]);
    recent=[[MPStore alloc] initWithRoot:@"file-history"];
    assert([recent resumeFile:[@"file:Café.cbz" decomposedStringWithCanonicalMapping] count:20]==7);
    assert([recent resumeFile:@"file:comic.PDF" count:24]==12);
    assert([recent clearFileRecents]);
    recent=[[MPStore alloc] initWithRoot:@"file-history"];
    assert([recent.state[@"recents"] isEqual:@[@"md:keep"]]);
    assert([recent resumeFile:@"file:Café.cbz" count:20]==7);
    assert([recent resumeFile:@"dir:photos" count:4]==1);
    MPPages *single=[[MPPages alloc] initWithPath:@"standalone.png"];
    begin();
    [single prepare:^(id count,NSInteger error){
        assert(!error && [count intValue]==1);
        [single page:0 reply:^(id data,NSInteger e){
            assert(!e && [data isEqual:sample]);
            done();
        }];
    }];
    MPPages *pages=[[MPPages alloc] initWithPath:@"fixture.cbz"];
    begin();
    [pages prepare:^(id count,NSInteger error){
        assert(!error && [count intValue]==2);
        [pages page:0 reply:^(id data,NSInteger e){
            assert(!e && [data isEqual:[@"two" dataUsingEncoding:NSUTF8StringEncoding]]);
            done();
        }];
    }];
}
static void network(NSString *ca) {
    NSString *api=@"https://api.mangadex.org/";
    MPHTTP *normal=[[MPHTTP alloc] initWithCA:ca];
    begin();
    [normal get:api priority:0 jsonBody:nil reply:^(id result,NSInteger e){
        assert(e==-2 && !result);
        NSLog(@"Production roots rejected local server");
        done();
    }];
    MPHTTP *http=[[MPHTTP alloc] initWithCA:@"cert.pem"];
    MPDex *dex=[[MPDex alloc] initWithHTTP:http];
    dex.language=@"pt-br";
    multi(dex);
    offline(dex);
    MPTask *cancel=[http get:api priority:1 jsonBody:nil reply:^(id x,NSInteger e){ abort(); }];
    [cancel cancel];
    begin();
    [dex search:@"A & B" order:nil offset:0 reply:^(id result,NSInteger e){
        assert(!e && [result[@"items"] count]==1);
        NSDictionary *m=result[@"items"][0];
        assert([m[@"title"] isEqual:@"Livro"] && [m[@"desc"] isEqual:@"Oi"] && [m[@"longStrip"] boolValue]);
        done();
    }];
    begin();
    [dex feed:@"book" offset:0 reply:^(id result,NSInteger e){
        NSArray *a=result[@"items"];
        assert(!e && a.count==5);
        assert([a[0][@"number"] isEqual:@""] && [a[1][@"number"] isEqual:@"9.5"]);
        assert([MPNext(a,a[1])[@"ident"] isEqual:@"preferred"]);
        done();
    }];
    begin();
    MPPages *pages=[[MPPages alloc] initWithDex:dex chapter:@"chapter" saver:YES];
    [pages page:0 reply:^(id data,NSInteger e){
        assert(!e && [data length]>12);
        done();
    }];
    begin();
    [http get:@"https://images.example/challenge" priority:1 jsonBody:nil reply:^(id x,NSInteger e){
        assert(e==-3); done();
    }];
    begin();
    [http get:@"https://limit.example/limit" priority:1 jsonBody:nil reply:^(id x,NSInteger e){
        assert(e==429); done();
    }];
}
static void chapterActions(void) {
    NSDictionary *(^row)(NSString *,NSString *,NSString *,NSString *)=^(NSString *key,NSString *n,NSString *v,NSString *lang){
        return @{@"kind":@"md",@"ident":key,@"number":n,@"volume":v,@"lang":lang,@"pages":@20};
    };
    NSDictionary *a=row(@"a",@"1",@"1",@"pt-br"),*b=row(@"b",@"2",@"1",@"pt-br"),
        *en=row(@"en",@"2",@"1",@"en"),*c=row(@"c",@"1",@"2",@"pt-br"),*d=row(@"d",@"2",@"2",@"pt-br");
    NSArray *rows=MPSorted(@[d,c,en,b,a]);
    assert(MPNeighbor(rows,a,YES)==b&&MPNeighbor(rows,c,NO)==b);
    assert(MPNeighbor(rows,b,YES)==c&&!MPNeighbor(rows,d,YES));
    NSMutableDictionary *state=[@{@"progress":[NSMutableDictionary dictionary],@"lastKey":[NSMutableDictionary dictionary]} mutableCopy];
    NSMutableDictionary *history=state[@"progress"];
    history[MPKey(a)]=@{@"read":@YES,@"p":@19,@"c":@20};
    history[MPKey(b)]=@{@"read":@NO,@"p":@6,@"c":@20};
    NSArray *selected=MPMarkRange(rows,b,YES);
    assert(selected.count==2&&MPMarkRange(rows,b,NO).count==1);
    MPMarkChapters(state,@"series",selected,b,YES);
    assert(MPContinue(rows,MPKey(b),history)==c&&!history[MPKey(en)]&&!history[MPKey(c)]);
    MPMarkChapters(state,@"series",selected,b,NO);
    assert(MPContinue(rows,MPKey(b),history)==b&&![history[MPKey(a)][@"read"] boolValue]);
    assert([history[MPKey(a)][@"p"] intValue]==0&&[history[MPKey(b)][@"p"] intValue]==6);
    NSArray *batch=MPUnreadBatch(rows,b,history,[NSSet setWithObject:MPKey(c)],5,NO);
    assert(batch.count==2&&batch[0]==b&&batch[1]==d);
    assert(MPUnreadBatch(rows,b,history,nil,1,YES).firstObject==a);
    NSArray *special=@[row(@"s1",@"",@"",@"en"),row(@"s2",@"",@"",@"en")];
    assert(MPNeighbor(special,special[0],YES)==special[1]);
}

static void diagnostics(void) {
    assert(!MPTestProgress(0,0,NO).length);
    assert([MPTestProgress(0,7,YES) isEqual:@"0% · 0/7 fontes testadas"]);
    assert([MPTestProgress(3,7,YES) isEqual:@"43% · 3/7 fontes testadas"]);
    assert([MPTestProgress(6,7,NO) isEqual:@"86% · 6/7 sources tested"]);
    assert([MPTestProgress(7,7,NO) isEqual:@"100% · 7/7 sources tested"]);
    assert([MPTestProgress(1,1,YES) isEqual:@"100% · 1/1 fonte testada"]);
    assert([MPTestProgress(999,1000,NO) hasPrefix:@"99%"]);
    assert(MPCandidateURLs().count==9);
    for(NSString *sid in MPCandidateURLs()) assert([MPHostSource(MPCandidateURLs()[sid]) isEqual:sid]);
    assert([MPHostSource(@"https://mangadex.org.example/private") isEqual:@"-"]);
    assert(MPCatalogCount([@"<a href='/Manga/demo'>test</a>" dataUsingEncoding:NSUTF8StringEncoding],NO)==1);
    assert(!MPCatalogCount([@"<title>Blocked</title>" dataUsingEncoding:NSUTF8StringEncoding],NO));
    assert(MPCatalogCount([@"{\"data\":[{\"title\":\"demo\"}]}" dataUsingEncoding:NSUTF8StringEncoding],YES)==1);
    assert(!MPCatalogCount([@"[]" dataUsingEncoding:NSUTF8StringEncoding],YES));
    MPLogStart(@"ordered-saves",NO);
    assert(!MPVerbose());
    MPLogDetail(YES); assert(MPVerbose()); MPLogDetail(NO);
    MPEvent(@"private-name.pdf",@"Storage",0,@"Import");
    MPEvent(@"md",@"Test",403,@"Refused");
    MPEvent(@"md",@"Test",0,@"Success");
    MPLogDrain();
    NSString *raw=[NSString stringWithContentsOfFile:@"ordered-saves/.events" encoding:NSUTF8StringEncoding error:NULL];
    assert([raw containsString:@"Import"]&&![raw containsString:@"private-name"]);
    begin();
    MPLogRead(@"md",@"Test",@"ERROR",^(NSString *text){
        assert([text containsString:@"code=403"]&&![text containsString:@"Success"]);
        MPLogClear(^(BOOL ok){assert(ok); done();});
    });
}

// Repeat the real download/reopen path after other fixtures have gone idle.
static void repeatedProbe(MPProbeFixture *fixture,int pass) {
    [fixture compatibility:@"mangahub" book:nil chapter:nil status:nil
        decode:^(NSData *data,dispatch_block_t ok,dispatch_block_t fail){
            if(data.length==19) ok(); else fail();
        } reply:^(id stage,NSInteger e){
            assert(!e&&[stage isEqual:@"offline"]);
            [fixture clearCache:@"mangahub"];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
                NSString *root=[NSTemporaryDirectory() stringByAppendingPathComponent:@"MangaPadPlus-Diagnostics"];
                assert(![[NSFileManager defaultManager] contentsOfDirectoryAtPath:root error:NULL].count);
                NSString *status=[NSString stringWithContentsOfFile:@"/proc/self/status" encoding:NSUTF8StringEncoding error:NULL];
                for(NSString *line in [status componentsSeparatedByString:@"\n"])
                    if([line hasPrefix:@"VmRSS:"]) NSLog(@"Offline round %d temporary files cleared, %@",pass,line);
                if(pass<3) repeatedProbe(fixture,pass+1);
                else { NSLog(@"Core integration checks passed"); exit(0); }
            });
        }];
}

int main(int argc,char **argv) {
    @autoreleasepool {
        group=dispatch_group_create();
        assert(!MPViewRadius(1,0)&&MPViewRadius(1,1)&&MPViewRadius(0,0));
        MPStore *ordered=[[MPStore alloc] initWithRoot:@"ordered-saves"];
        ordered.state[@"settings"][@"test"]=@1;
        assert([ordered persist:NO]);
        ordered.state[@"settings"][@"test"]=@2;
        assert([ordered flush]);
        MPStore *latest=[[MPStore alloc] initWithRoot:@"ordered-saves"];
        assert([latest.state[@"settings"][@"test"] intValue]==2);
        assert([@"invalid" writeToFile:@"ordered-saves/state.json" atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
        MPStore *backup=[[MPStore alloc] initWithRoot:@"ordered-saves"];
        assert([backup.state[@"settings"][@"test"] intValue]==1);
        diagnostics();
        checkUpdateRetry();
        chapterActions();
        [[[MPStressReader alloc] init] exercise];
        storage();
        local();
        groups();
        network([NSString stringWithUTF8String:argv[1]]);
        dispatch_group_notify(group,dispatch_get_main_queue(),^{
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
                MPStore *store=[[MPStore alloc] initWithRoot:@"repeat"];
                MPDex *dex=[[MPDex alloc] initWithHTTP:[[MPHTTP alloc] initWithCA:@"cert.pem"]];
                MPProbeFixture *fixture=[[MPProbeFixture alloc] initWithStore:store dex:dex];
                [fixture configure:@"mangahub" enabled:YES language:nil priority:0];
                repeatedProbe(fixture,1);
            });
        });
    }
    dispatch_main();
}

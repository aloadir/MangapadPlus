#import "MPCore.h"
#include <assert.h>
#include <stdlib.h>

static dispatch_group_t group;
static void begin(void) { dispatch_group_enter(group); }
static void done(void) { dispatch_group_leave(group); }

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
int main(int argc,char **argv) {
    @autoreleasepool {
        group=dispatch_group_create();
        storage();
        local();
        network([NSString stringWithUTF8String:argv[1]]);
        dispatch_group_notify(group,dispatch_get_main_queue(),^{
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
                NSLog(@"Core integration checks passed");
                exit(0);
            });
        });
    }
    dispatch_main();
}

#import "MPOffline.h"
#include "probes.h"

static void waitExtra(MPStore *store,MPSources *sources,MPDownloads *downloads,NSDictionary *chapter,int remaining) {
    NSDictionary *job=[downloads job:chapter];
    assert(remaining>0&&job&&!job[@"error"]);
    if(![job[@"done"] boolValue]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC/10),dispatch_get_main_queue(),^{
            waitExtra(store,sources,downloads,chapter,remaining-1);
        });
        return;
    }
    [sources configure:chapter[@"kind"] enabled:NO language:nil priority:0];
    MPDownloads *restored=[[MPDownloads alloc] initWithStore:store sources:sources];
    MPPages *local=[restored local:chapter];
    assert(local);
    [local prepare:^(id count,NSInteger e){
        assert(!e&&[count intValue]==1);
        [local page:0 reply:^(NSData *data,NSInteger error){
            assert(!error&&data.length==19);
            NSLog(@"Offline fixture passed %@",chapter[@"kind"]);
            done();
        }];
    }];
}
static void exercise(MPDex *dex,MPSources *sources, NSString *sid, NSDictionary *book) {
    id<MPProvider> site=[sources provider:sid];
    NSString *key=book[@"ident"];
    if([sid isEqual:@"mangafox"]||[sid isEqual:@"mangahere"]) {
        assert(!MPRoute(sid,@"",MPDetails,@"/manga/blue/v01/c002/1.html",nil,1,@"en"));
        assert([MPRoute(sid,@"",MPImages,@"/manga/blue/v01/c002/1.html",nil,1,@"en") hasSuffix:@"/roll_manga/blue/v01/c002/"]);
        NSString *url=book[@"coverURL"];
        assert([url hasPrefix:@"https://fmcdn."]&&[url hasSuffix:@"?a=b&ttl=4"]);
        begin();
        [dex.http get:url priority:3 jsonBody:nil reply:^(id response,NSInteger e){
            assert(!e&&[response[@"bytes"] length]==19); done();
        }];
    }
    begin();
    [site request:MPDetails value:key order:nil page:1 language:nil reply:^(id m,NSInteger e) {
        assert(!e && [m[@"title"] isEqual:@"Blue"]);
        [site request:MPChapters value:key order:nil page:1 language:nil reply:^(id feed,NSInteger err) {
            NSDictionary *ch=[feed[@"items"] firstObject];
            assert(!err && [ch[@"number"] isEqual:@"2"] && [ch[@"source"] isEqual:sid]);
            if([@[@"mangafreak",@"mangademon",@"mangahub",@"mangakatana",@"atsumaru",@"mangaball",@"mangapill",@"mangafox",@"mangahere"] containsObject:sid]) {
                assert([feed[@"items"] count]==1&&[book[@"coverURL"] length]);
                MPStore *local=[[MPStore alloc] initWithRoot:[@"offline-" stringByAppendingString:sid]];
                MPSources *copy=[[MPSources alloc] initWithStore:local dex:dex];
                [copy configure:sid enabled:YES language:nil priority:0];
                MPDownloads *downloads=[[MPDownloads alloc] initWithStore:local sources:copy];
                begin();
                assert([downloads add:@[ch] book:book]==1);
                waitExtra(local,copy,downloads,ch,200);
            }
            MPPages *p=[sources pages:ch];
            [p prepare:^(id count,NSInteger error){
                assert(!error && [count intValue]==1);
                assert([sources settings:sid][@"checks"][@"imageList"]);
                [p page:0 reply:^(id bytes,NSInteger code) {
                    assert(!code && [bytes length]==19);
                    NSLog(@"Provider passed %@",sid);
                    done();
                }];
            }];
        }];
    }];
}

// Simulate opening Browse offline, then searching as soon as Wi-Fi returns.
static void searchSequence(MPSources *sources,int step) {
    BOOL direct=step==2;
    __block int hits=0,errors=0;
    [sources search:@"  Dandadan  " order:@"popular" source:direct?@"md":nil page:1 result:^(NSString *sid,NSDictionary *page,NSInteger e){
        if([sid isEqual:@"md"]) {
            assert(!e&&[[page[@"items"] firstObject][@"title"] isEqual:@"Dandadan"]);
            hits++;
        } else {
            assert(!direct&&[sid isEqual:@"mangahere"]&&e==403);
            errors++;
        }
    } complete:^{
        assert(hits==1&&errors==(direct?0:1));
        assert(![sources unavailable:@"md"]);
        if(step<3) searchSequence(sources,step+1);
        else { NSLog(@"Dandadan: All sources, MangaDex, All sources passed with a failing peer"); done(); }
    }];
}
static void multi(MPDex *dex) {
    probeTests(dex);
    for(int server=1;server<=2;server++) {
        MPStore *local=[[MPStore alloc] initWithRoot:[NSString stringWithFormat:@"server-%d",server]];
        MPSources *sites=[[MPSources alloc] initWithStore:local dex:dex];
        [sites configure:@"mangakatana" enabled:YES language:nil priority:0];
        local.state[@"settings"][@"sources"][@"mangakatana"][@"imageServer"]=@(server);
        MPPages *pages=[sites pages:@{@"source":@"mangakatana",@"ident":[NSString stringWithFormat:@"/manga/blue.42/c%d",server+2]}];
        begin();
        [pages prepare:^(NSNumber *n,NSInteger error){
            assert(!error&&n.intValue==1);
            [pages page:0 reply:^(NSData *data,NSInteger e){
                assert(!e&&[MPFormat(data) isEqual:@"AVIF"]);
                done();
            }];
        }];
    }
    MPStore *saved=[[MPStore alloc] initWithRoot:@"search-recovery"];
    MPSources *manager=[[MPSources alloc] initWithStore:saved dex:dex];
    for(NSString *sid in manager.ordered) {
        BOOL enabled=[@[@"md",@"mangahere",@"cubari"] containsObject:sid];
        [manager configure:sid enabled:enabled language:nil priority:0];
        if(enabled) saved.state[@"settings"][@"sources"][sid][@"pauseUntil"]=@(NSDate.date.timeIntervalSince1970+900);
    }
    assert([saved flush]);
    MPStore *restart=[[MPStore alloc] initWithRoot:@"search-recovery"];
    begin();
    searchSequence([[MPSources alloc] initWithStore:restart dex:dex],1);
    for(NSString *order in @[@"popular",@"latest"]) {
        MPStore *state=[[MPStore alloc] initWithRoot:order];
        MPSources *catalogs=[[MPSources alloc] initWithStore:state dex:dex];
        for(NSString *extra in @[@"mangahere",@"mangafreak",@"mangademon",@"mangahub",@"mangakatana",@"atsumaru",@"mangaball"])
            [catalogs configure:extra enabled:YES language:nil priority:0];
        for(NSString *sid in catalogs.ordered)
            state.state[@"settings"][@"sources"][sid][@"pauseUntil"]=@(NSDate.date.timeIntervalSince1970+900);
        NSMutableSet *pending=[NSMutableSet setWithArray:@[@"md",@"mangalivre",@"mangaread",@"weebcentral",@"mangahere",@"mangafreak",@"mangademon",@"mangahub",@"mangakatana",@"atsumaru",@"mangaball"]];
        begin();
        [catalogs search:@"  " order:order source:nil page:1 result:^(NSString *sid,NSDictionary *page,NSInteger e){
            assert([pending containsObject:sid]);
            [pending removeObject:sid];
            if([sid isEqual:@"mangahere"]) assert(e==403);
            else {
                assert(!e&&[page[@"items"] count]>0);
                assert(![catalogs unavailable:sid]);
                if([sid isEqual:@"md"]) assert([[[page[@"items"] firstObject] objectForKey:@"title"] isEqual:order]);
            }
        } complete:^{ assert(!pending.count); done(); }];
    }
    MPStore *s=[[MPStore alloc] initWithRoot:@"multi"];
    s.state[@"settings"][@"sources"]=[@{@"brscans":[@{@"enabled":@YES} mutableCopy]} mutableCopy];
    [s.state[@"library"] addObject:@{@"key":@"brscans:178"}];
    MPSources *sources=[[MPSources alloc] initWithStore:s dex:dex];
    assert(sources.ordered.count==14);
    NSArray *batch=@[@"md",@"weebcentral",@"mangalivre",@"mangaread",@"mangafreak",@"mangademon",@"mangahub",@"mangaball",@"mangakatana",@"atsumaru",@"mangapill",@"mangafox",@"mangahere",@"cubari"];
    for(NSString *sid in batch) if(![@[@"mangafox",@"mangahere",@"cubari"] containsObject:sid])
        s.state[@"settings"][@"sources"][sid][@"verifiedOffline"]=@YES;
    NSArray *pendingSites=@[@"mangafox",@"mangahere"];
    assert([[sources diagnosticSources:batch includeVerified:NO] isEqual:pendingSites]);
    s.state[@"settings"][@"sources"][@"mangafox"][@"verifiedOffline"]=@YES;
    assert([[sources diagnosticSources:batch includeVerified:NO] isEqual:@[@"mangahere"]]);
    [s.state[@"settings"][@"sources"][@"mangafox"] removeObjectForKey:@"verifiedOffline"];
    assert([sources diagnosticSources:batch includeVerified:YES].count==13);
    assert(![sources provider:@"brscans"]);
    assert(!s.state[@"settings"][@"sources"][@"brscans"]);
    assert([s.state[@"library"] containsObject:@{@"key":@"brscans:178"}]);
    assert(![sources provider:@"mangafire"]&&![sources provider:@"mangago"]);
    for(NSString *sid in sources.ordered) {
        BOOL enabled=[@[@"md",@"weebcentral",@"mangalivre",@"mangaread",@"cubari"] containsObject:sid];
        assert([[sources settings:sid][@"enabled"] boolValue]==enabled);
        [sources configure:sid enabled:YES language:nil priority:1];
    }
    for(NSString *sid in @[@"mangafreak",@"mangademon",@"mangahub",@"mangakatana",@"atsumaru",@"mangaball"]) {
        assert(!MPRoute(sid,@"",MPDetails,@"//example.org/a",nil,1,@"en"));
        assert(!MPRoute(sid,@"",MPImages,@"/chapter/%2e%2e/b",nil,1,@"en"));
        begin();
        [sources test:sid full:YES progress:nil decode:^(NSData *bytes,dispatch_block_t pass,dispatch_block_t fail){
            assert(bytes.length==19); pass();
        } reply:^(id stage,NSInteger error){
            NSLog(@"Full fixture %@ stage %@ error %ld",sid,stage,(long)error);
        assert(!error&&[stage isEqual:@"reading"]); done();
        }];
    }
    assert(!MPCubariKey(@"https://cubari.moe.example/read/gist/ABC/"));
    assert(!MPCubariKey(@"http://cubari.moe/read/gist/ABC/"));
    NSString *key=MPCubariKey(@"https://cubari.moe/read/gist/ABC/1/1/");
    assert([key isEqual:@"gist/ABC"]);
    exercise(dex,sources,@"cubari",@{@"ident":key});
    begin();
    [sources test:@"mangapill" decode:^(NSData *bytes,dispatch_block_t pass,dispatch_block_t fail){
        assert(bytes.length==19); pass();
    } reply:^(id stage,NSInteger error){
        assert(!error && [stage isEqual:@"reading"]);
        assert([sources settings:@"mangapill"][@"lastReadTest"]);
        done();
    }];
    begin();
    [sources test:@"mangapill" full:YES progress:^(NSUInteger page,NSUInteger total){
        assert(page==1 && total==1);
    } decode:^(NSData *bytes,dispatch_block_t pass,dispatch_block_t fail){
        assert(bytes.length==19); pass();
    } reply:^(id stage,NSInteger error){
        NSDictionary *stats=[sources settings:@"mangapill"][@"probeStats"];
        assert(!error && [stats[@"full"] boolValue] && [stats[@"decoded"] integerValue]==1);
        assert([stats[@"bytes"] integerValue]==38 && stats[@"ms"]);
        done();
    }];
    [sources configure:@"md" enabled:NO language:nil priority:0];
    [sources select:@{@"source":@"md",@"ident":@"42"} forLibraryKey:@"blue"];
    [sources select:@{@"source":@"mangapill",@"ident":@"42"} forLibraryKey:@"blue"];
    assert([s flush]);
    MPStore *again=[[MPStore alloc] initWithRoot:@"multi"];
    MPSources *restored=[[MPSources alloc] initWithStore:again dex:dex];
    assert(![[restored settings:@"md"][@"enabled"] boolValue]);
    assert([[restored settings:@"mangapill"][@"enabled"] boolValue]);
    assert([[restored editions:@"blue"][@"options"] count]==2);
    assert([[restored editions:@"blue"][@"selected"] isEqual:@"mangapill:42"]);
    [sources configure:@"md" enabled:YES language:nil priority:0];
    NSInteger err=0;
    NSArray *cards=@[
        @[@"mangaread",@"<a href='/manga/blue-2/'><img alt='blue-2'></a><h4><a href='/manga/blue-other/'>Other</a></h4><h4><a href='/manga/blue-2/'>Blue 2!</a></h4>",@"Blue 2!"],
        @[@"weebcentral",@"<article><a href='/series/BLUE/blue'><img alt='Blue 2 cover'></a></article>",@"Blue 2"],
        @[@"mangaread",@"<a href='/manga/blue-2/'><img alt='Read Manhua Blue 2'></a>",@"Blue 2"],
        @[@"mangademon",@"<a href='/manga/Blue-2'>Blu... <span>12345</span></a>",@"Blue 2"],
        @[@"mangapill",@"<a href='/manga/1/blue-2'><img alt='Blue 2 Blue 2'></a>",@"Blue 2"],
        @[@"mangapill",@"<a href='/manga/1/go-go'><img alt='Go Go'></a>",@"Go Go"]
    ];
    for(NSArray *card in cards) {
        NSString *url=[[[sources provider:card[0]] home] stringByAppendingString:@"/search"];
        NSDictionary *page=MPParse(card[0],url,MPCatalog,@"Blue",@"en",[card[1] dataUsingEncoding:NSUTF8StringEncoding],&err);
        NSLog(@"Title fixture %@ -> %@",card[0],page[@"items"][0][@"title"]);
        assert(!err&&[page[@"items"][0][@"title"] isEqual:card[2]]);
    }
    NSData *blocked=[@"<div class='detail-main'><div class='detail-block-content'>Unavailable</div></div>" dataUsingEncoding:NSUTF8StringEncoding];
    NSData *unknown=[@"<div class='detail-main'>Changed markup</div>" dataUsingEncoding:NSUTF8StringEncoding];
    for(NSString *sid in pendingSites) {
        NSString *url=[sources provider:sid].home;
        assert(!MPParse(sid,url,MPChapters,@"/manga/blue",@"en",blocked,&err)&&err==-17);
        assert(!MPParse(sid,url,MPChapters,@"/manga/blue",@"en",unknown,&err)&&err==-5);
    }
    NSData *mixed=[NSJSONSerialization dataWithJSONObject:@{@"data":@[
        @{@"lang":@"en",@"id":@"a",@"number":@1},@{@"lang":@"pt-BR",@"id":@"b",@"number":@2}]} options:0 error:NULL];
    NSDictionary *pt=MPParse(@"mangaball",@"",MPChapters,@"blue",@"pt-br",mixed,&err);
    assert(!err&&[pt[@"items"] count]==1&&[pt[@"items"][0][@"ident"] isEqual:@"b"]);
    NSData *promo=[NSJSONSerialization dataWithJSONObject:@{@"readChapter":@{@"pages":@[@{@"image":@"/static/promo/a.jpg"}]}} options:0 error:NULL];
    assert(!MPParse(@"atsumaru",@"",MPImages,@"blue/b",@"en",promo,&err)&&err==-7);
    NSData *bad=[@"<html><div id='captcha'>check</div></html>" dataUsingEncoding:NSUTF8StringEncoding];
    assert(!MPParse(@"mangahere",@"https://www.mangahere.cc",MPImages,@"x",@"en",bad,&err) && err==-3);
    assert(!MPRoute(@"mangafox",@"https://fanfox.net",MPImages,@"../x",nil,1,@"en"));
    NSData *missing=[@"<html><div id='viewer'></div></html>" dataUsingEncoding:NSUTF8StringEncoding];
    assert(!MPParse(@"mangahere",@"https://www.mangahere.cc",MPImages,@"x",@"en",missing,&err) && err==-7);
    NSData *unsafe=[@"<div id='viewer'><img src='file:///tmp/file'></div>" dataUsingEncoding:NSUTF8StringEncoding];
    assert(!MPParse(@"mangafox",@"https://m.fanfox.net",MPImages,@"x",@"en",unsafe,&err));
    MPTask *cancel=[sources search:@"Cancel" order:nil source:nil page:1 result:^(NSString *sid,NSDictionary *page,NSInteger e){
        abort();
    } complete:^{ abort(); }];
    [cancel cancel];
    begin();
    NSMutableSet *seen=[NSMutableSet set];
    [sources search:@"Blue" order:nil source:nil page:1 result:^(NSString *sid,NSDictionary *page,NSInteger e) {
        NSDictionary *book=[page[@"items"] firstObject];
        assert(!e && [book[@"source"] isEqual:sid] && [book[@"title"] isEqual:@"Blue"]);
        [seen addObject:sid];
        if(![sid isEqual:@"md"]) exercise(dex,sources,sid,book);
    } complete:^{
        assert(seen.count==13);
        for(NSString *sid in restored.ordered)
            if(![sid isEqual:@"mangahere"] && ![sid isEqual:@"mangafox"])
                [restored configure:sid enabled:NO language:nil priority:0];
        __block int success=0, failed=0;
        [restored search:@"Broken" order:nil source:nil page:1 result:^(NSString *sid,NSDictionary *page,NSInteger e){
            if(e==403) failed++; else if(!e) success++;
        } complete:^{
            assert(success==1 && failed==1);
            assert([restored unavailable:@"mangahere"]);
            [sources search:@"Blue" order:nil source:@"mangafox" page:1 result:^(NSString *sid,NSDictionary *page,NSInteger e){
                assert(!e && [sid isEqual:@"mangafox"]);
                success++;
            } complete:^{ assert(success==2); done(); }];
        }];
    }];
}

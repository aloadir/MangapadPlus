#import "MPSources.h"

static void exercise(MPSources *sources, NSString *sid, NSDictionary *book) {
    id<MPProvider> site=[sources provider:sid];
    NSString *key=book[@"ident"];
    begin();
    [site request:MPDetails value:key order:nil page:1 language:nil reply:^(id m,NSInteger e) {
        assert(!e && [m[@"title"] isEqual:@"Blue"]);
        [site request:MPChapters value:key order:nil page:1 language:nil reply:^(id feed,NSInteger err) {
            NSDictionary *ch=[feed[@"items"] firstObject];
            assert(!err && [ch[@"number"] isEqual:@"2"] && [ch[@"source"] isEqual:sid]);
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

static void multi(MPDex *dex) {
    MPStore *s=[[MPStore alloc] initWithRoot:@"multi"];
    MPSources *sources=[[MPSources alloc] initWithStore:s dex:dex];
    assert(sources.ordered.count==11);
    assert(![[sources settings:@"mangafire"][@"enabled"] boolValue]);
    for(NSString *sid in sources.ordered) {
        BOOL enabled=[@[@"md",@"weebcentral",@"mangalivre",@"mangaread",@"cubari"] containsObject:sid];
        assert([[sources settings:sid][@"enabled"] boolValue]==enabled);
        [sources configure:sid enabled:YES language:nil priority:1];
    }
    assert(!MPCubariKey(@"https://cubari.moe.example/read/gist/ABC/"));
    assert(!MPCubariKey(@"http://cubari.moe/read/gist/ABC/"));
    NSString *key=MPCubariKey(@"https://cubari.moe/read/gist/ABC/1/1/");
    assert([key isEqual:@"gist/ABC"]);
    exercise(sources,@"cubari",@{@"ident":key});
    begin();
    [sources test:@"mangapill" decode:^(NSData *bytes,dispatch_block_t pass,dispatch_block_t fail){
        assert(bytes.length==19); pass();
    } reply:^(id stage,NSInteger error){
        assert(!error && [stage isEqual:@"reading"]);
        assert([sources settings:@"mangapill"][@"lastReadTest"]);
        done();
    }];
    [sources configure:@"md" enabled:NO language:nil priority:0];
    [sources select:@{@"source":@"md",@"ident":@"42"} forLibraryKey:@"blue"];
    [sources select:@{@"source":@"brscans",@"ident":@"42"} forLibraryKey:@"blue"];
    assert([s flush]);
    MPStore *again=[[MPStore alloc] initWithRoot:@"multi"];
    MPSources *restored=[[MPSources alloc] initWithStore:again dex:dex];
    assert(![[restored settings:@"md"][@"enabled"] boolValue]);
    assert([[restored settings:@"mangapill"][@"enabled"] boolValue]);
    assert([[restored editions:@"blue"][@"options"] count]==2);
    assert([[restored editions:@"blue"][@"selected"] isEqual:@"brscans:42"]);
    [sources configure:@"md" enabled:YES language:nil priority:0];
    NSInteger err=0;
    NSData *bad=[@"<html><div id='captcha'>check</div></html>" dataUsingEncoding:NSUTF8StringEncoding];
    assert(!MPParse(@"mangago",@"https://www.mangago.me",MPImages,@"x",@"en",bad,&err) && err==-3);
    assert(!MPRoute(@"mangafox",@"https://fanfox.net",MPImages,@"../x",nil,1,@"en"));
    NSData *missing=[@"<html><div id='viewer'></div></html>" dataUsingEncoding:NSUTF8StringEncoding];
    assert(!MPParse(@"mangago",@"https://www.mangago.me",MPImages,@"x",@"en",missing,&err) && err==-7);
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
        if(![sid isEqual:@"md"]) exercise(sources,sid,book);
    } complete:^{
        assert(seen.count==10);
        for(NSString *sid in restored.ordered)
            if(![sid isEqual:@"mangago"] && ![sid isEqual:@"mangafox"])
                [restored configure:sid enabled:NO language:nil priority:0];
        __block int success=0, failed=0;
        [restored search:@"Broken" order:nil source:nil page:1 result:^(NSString *sid,NSDictionary *page,NSInteger e){
            if(e==403) failed++; else if(!e) success++;
        } complete:^{
            assert(success==1 && failed==1);
            assert([restored unavailable:@"mangago"]);
            [sources search:@"Blue" order:nil source:@"mangafox" page:1 result:^(NSString *sid,NSDictionary *page,NSInteger e){
                assert(!e && [sid isEqual:@"mangafox"]);
                success++;
            } complete:^{ assert(success==2); done(); }];
        }];
    }];
}

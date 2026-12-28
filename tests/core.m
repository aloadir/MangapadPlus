#import "MPCore.h"
#include <assert.h>
#include <stdlib.h>

static dispatch_group_t group;
static void begin(void) { dispatch_group_enter(group); }
static void done(void) { dispatch_group_leave(group); }

#include "providers.h"

static void storage(void) {
    MPStore *s=[[MPStore alloc] initWithRoot:@"state"];
    assert(s && [s.state[@"settings"][@"langs"] count]==2);
    [s record:@"file:Serie/1" page:4 count:5];
    [s record:@"file:Serie/1" page:0 count:5];
    [s record:@"file:Serie 2/1" page:0 count:5];
    [s move:@"Serie" to:@"Book"];
    assert([s.state[@"progress"][@"file:Book/1"][@"read"] boolValue]);
    assert(s.state[@"progress"][@"file:Serie 2/1"]);
    NSDictionary *entry=@{@"kind":@"md",@"mangaId":@"a/b",@"ident":@"10"};
    assert([s saveList:@[entry] key:@"md:a/b"]);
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

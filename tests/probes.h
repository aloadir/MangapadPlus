// Replace the search and metadata stages, keep the real image and download pipelines.
@interface MPProbeFixture : MPSources
@property NSInteger failures,searches,lookups,scenario;
@property BOOL duplicate;
@end
@implementation MPProbeFixture
- (NSString *)source { return @"mangahub"; }
- (id<MPProvider>)provider:(NSString *)sid { return (id<MPProvider>)self; }
- (MPTask *)request:(MPOperation)op value:(NSString *)key order:(NSString *)order page:(NSUInteger)p language:(NSString *)lang reply:(MPReply)reply {
    MPTask *task=[MPTask new];
    dispatch_async(dispatch_get_main_queue(),^{
        if(task.cancelled) return;
        if(op==MPCatalog) {
            if(!key.length) {
                NSArray *names=p>1?@[@"Deep"]:[order isEqual:@"popular"]?@[@"Popular A",@"Popular B"]:@[@"Latest"];
                if(self.scenario==7||self.scenario==4) names=@[];
                if(self.scenario==8&&[order isEqual:@"popular"]) names=@[];
                NSMutableArray *pool=[NSMutableArray array];
                for(NSString *name in names) [pool addObject:@{@"ident":name,@"title":name,@"source":@"mangahub"}];
                reply(@{@"items":pool,@"hasMore":@(names.count>0),@"pageCount":@2},0);
                return;
            }
            if(key.length) {
                self.searches++;
                NSArray *queries=@[@"Naruto",@"Dandadan",@"One Piece"];
                if(self.scenario==4||self.scenario==7) assert([key isEqual:queries[self.searches-1]]);
                if(self.scenario==6) { reply(@{@"items":@[]},0); return; }
                if(self.scenario==9) { reply(nil,429); return; }
            }
            NSString *slug=self.duplicate||self.scenario==12?@"same":key;
            reply(@{@"items":@[@{@"source":@"mangahub",@"ident":slug,@"title":key}]},0);
        } else if(op==MPDetails) {
            self.lookups++;
            if(self.scenario==10) reply(@{},0);
            else if(self.lookups<=self.failures) reply(nil,-5);
            else reply(@{@"coverURL":@"https://pages.example/1.jpg"},0);
        } else {
            assert(op==MPChapters);
            NSMutableArray *items=[NSMutableArray array];
            for(int i=1;i<=3;i++) [items addObject:@{@"source":@"mangahub",@"kind":@"mangahub",
                @"mangaId":key,@"ident":[NSString stringWithFormat:@"/chapter/blue/chapter-%d",i],@"number":@(i).stringValue}];
            reply(@{@"items":items},0);
        }
    });
    return task;
}
@end
static void probeTests(MPDex *dex) {
    NSInteger error=0;
    NSString *links=@"<a href='/chapter/naruto_120/chapter-223071.5'>#699 - Sample</a>"
        @"<a href='/chapter/naruto_120/chapter-699'>#699 - Sample</a>"
        @"<a href='/chapter/naruto_120/chapter-700.5'>#700.5 - Special</a>";
    NSDictionary *parsed=MPParse(@"mangahub",@"https://mangahub.io/manga/naruto_120",MPChapters,@"/manga/naruto_120",@"en",
        [links dataUsingEncoding:NSUTF8StringEncoding],&error);
    assert(!error&&[parsed[@"items"] count]==2);
    assert([parsed[@"items"][0][@"number"] isEqual:@"699"]);
    assert([parsed[@"items"][1][@"number"] isEqual:@"700.5"]);
    NSDictionary *book=@{@"source":@"mangahub",@"title":@"Naruto",@"ident":@"/manga/naruto_120"};
    NSDictionary *chapter=parsed[@"items"][0];
    assert(!MPLogContext(@{},book,chapter).length);
    assert([MPLogContext(@{@"logTitles":@YES},book,chapter) containsString:@"Naruto"]);
    void (^decode)(NSData *,dispatch_block_t,dispatch_block_t)=^(NSData *data,dispatch_block_t pass,dispatch_block_t fail){
        assert(data.length==19); pass();
    };
    for(int i=0;i<13;i++) {
        MPStore *store=[[MPStore alloc] initWithRoot:[NSString stringWithFormat:@"retry-%d",i]];
        MPProbeFixture *fixture=[[MPProbeFixture alloc] initWithStore:store dex:dex];
        [fixture configure:@"mangahub" enabled:YES language:nil priority:0];
        fixture.scenario=i;
        if(i==11) store.state[@"settings"][@"sources"][@"mangahub"][@"probeRecent"]=@[@"Popular A",@"a",@"b",@"c",@"d",@"e",@"f",@"g",@"h",@"i"];
        fixture.failures=i<6?i:0; fixture.duplicate=i==4;
        begin();
        __block MPTask *task=nil;
        MPReply finish=^(id stage,NSInteger e){
            NSArray *rows=[fixture settings:@"mangahub"][@"probeRows"];
            NSArray *visible=[fixture displayRowsForProbe:task];
            assert(visible.count==rows.count);
            for(NSDictionary *row in rows) assert(!row[@"seriesTitle"]);
            if(i==2) {
                assert([visible[2][@"seriesTitle"] isEqual:@"Deep"]);
                assert(![visible[0][@"seriesTitle"] isEqual:visible[1][@"seriesTitle"]]);
                assert([[fixture settings:@"mangahub"][@"verifiedOffline"] boolValue]);
            } else assert(![fixture settings:@"mangahub"][@"verifiedOffline"]);
            if(i>=6) {
                NSDictionary *row=rows.lastObject;
                assert(fixture.searches==1&&rows.count==1);
                if(i==9) assert(e==429&&!fixture.lookups&&[row[@"outcome"] isEqual:@"inconclusive"]);
                else assert(!e&&fixture.lookups==1);
                if(i==6) assert([row[@"checks"][@"catalog"] integerValue]==-18);
                if(i==12) assert([row[@"checks"][@"catalog"] integerValue]==-19);
                if(i==6||i==10||i==12) assert([row[@"outcome"] isEqual:@"partial"]&&[row[@"checks"][@"reading"] isEqual:@0]);
                if(i==7) assert([row[@"method"] isEqual:@"fallback"]);
                if(i==8) assert([row[@"method"] isEqual:@"latest"]);
                if(i==11) {
                    NSArray *history=[fixture settings:@"mangahub"][@"probeRecent"];
                    assert(history.count==10&&[history[0] isEqual:@"Popular B"]);
                }
            } else if(i==5) {
                assert(!fixture.searches&&rows.count==1&&e==-7);
            } else {
                assert(fixture.searches==MIN(i+1,3)&&rows.count==fixture.searches);
                assert(fixture.lookups==(i==4?1:fixture.searches));
                assert((e!=0)==(i>=3));
                if(i>0) assert([rows[0][@"error"] integerValue]==-5);
                if(i==2) {
                    assert([rows[0][@"method"] isEqual:@"popular"]&&[rows[1][@"method"] isEqual:@"popular"]);
                    assert([rows[2][@"method"] isEqual:@"directory"]&&[rows[2][@"page"] integerValue]==2);
                    NSArray *history=[fixture settings:@"mangahub"][@"probeRecent"];
                    assert(history.count==3&&[history[0] isEqual:@"Deep"]);
                    NSDictionary *checks=[rows lastObject][@"checks"];
                    for(NSString *step in @[@"popular",@"latest",@"first",@"middle",@"last",@"download",@"offline"])
                        assert([checks[step] isEqual:@0]);
                    assert(![store.state[@"library"] count]&&![store.state[@"progress"] count]);
                }
            }
            NSLog(@"Probe case %d passed with %ld searches",i,(long)fixture.searches);
            done();
        };
        if(i==2||i==5) task=[fixture compatibility:@"mangahub" book:i==5?book:nil chapter:i==5?chapter:nil status:nil decode:decode reply:finish];
        else task=[fixture test:@"mangahub" full:i==1 progress:nil decode:decode reply:finish];
    }
}

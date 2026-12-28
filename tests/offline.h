#import "MPOffline.h"
static void awaitDownload(MPStore *store,MPSources *sources,MPDownloads *manager,NSDictionary *ch,BOOL retried,int remaining) {
    assert(remaining>0&&!manager.diskError);
    NSDictionary *job=[manager job:ch];
    assert(job);
    if(job[@"error"]) {
        assert(!retried&&[job[@"error"] intValue]==503&&[job[@"page"] intValue]==1);
        assert(![manager local:ch]);
        MPDownloads *again=[[MPDownloads alloc] initWithStore:store sources:sources];
        assert([[again job:ch][@"error"] intValue]==503);
        [again retry:nil];
        awaitDownload(store,sources,again,ch,YES,remaining-1);
    } else if([job[@"done"] boolValue]) {
        assert(retried&&[job[@"page"] intValue]==2);
        assert([store clearTemporaryFiles]);
        [sources configure:@"weebcentral" enabled:NO language:nil priority:0];
        MPDownloads *restored=[[MPDownloads alloc] initWithStore:store sources:sources];
        MPPages *pages=[restored local:ch];
        assert(pages&&[restored saved:job[@"book"]].count==1);
        [pages prepare:^(NSNumber *n,NSInteger e){
            assert(!e&&n.intValue==2);
            [pages page:1 reply:^(NSData *bytes,NSInteger error){
                assert(!error&&bytes.length>40&&!memcmp(bytes.bytes,"\211PNG",4));
                assert(restored.downloadBytes==bytes.length*2);
                [restored removeJobs:@[[restored job:ch]] completion:^(NSUInteger failures){
                    assert(!failures&&![restored local:ch]&&!restored.jobs.count&&!restored.downloadBytes);
                    NSLog(@"Offline restart, partial retry, byte counts, cache isolation and deletion passed");
                    done();
                }];
            }];
        }];
    } else dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC/10),dispatch_get_main_queue(),^{
        awaitDownload(store,sources,manager,ch,retried,remaining-1);
    });
}
static void offline(MPDex *dex) {
    MPStore *s=[[MPStore alloc] initWithRoot:@"offline"];
    MPSources *sources=[[MPSources alloc] initWithStore:s dex:dex];
    NSDictionary *book=@{@"source":@"weebcentral",@"ident":@"/series/ABC/blue",@"title":@"Blue"};
    NSDictionary *ch=@{@"kind":@"weebcentral",@"mangaId":book[@"ident"],@"ident":@"/chapters/SAVED",@"number":@"1"};
    MPUpdates *updates=[[MPUpdates alloc] initWithStore:s sources:sources];
    [updates accept:@[ch] book:book];
    assert(![s.state[@"updates"] count]);
    NSMutableDictionary *second=[ch mutableCopy]; second[@"ident"]=@"second"; second[@"number"]=@"2";
    [updates accept:@[ch,second] book:book]; [updates accept:@[ch,second] book:book];
    assert([s.state[@"updates"] count]==1&&[s.state[@"settings"][@"unseen"] intValue]==1);
    [updates clear]; [updates accept:@[ch,second] book:book];
    assert(![s.state[@"updates"] count]);
    NSDictionary *md=@{@"source":@"md",@"ident":book[@"ident"],@"title":@"Blue"};
    NSMutableDictionary *a=[ch mutableCopy]; a[@"kind"]=@"md"; a[@"readableAt"]=@"2026-01-02";
    assert(![MPDownloadKey(ch) isEqual:MPDownloadKey(a)]);
    [updates accept:@[a] book:md];
    NSMutableDictionary *b=[a mutableCopy]; b[@"ident"]=@"backfill"; b[@"readableAt"]=@"2026-01-01";
    [updates accept:@[b] book:md]; assert(![s.state[@"updates"] count]);
    b[@"readableAt"]=@"2026-01-03";
    [updates accept:@[a,b] book:md]; assert([s.state[@"updates"] count]==1);
    NSLog(@"Release baselines, dates, source isolation and update deduplication passed");
    MPDownloads *d=[[MPDownloads alloc] initWithStore:s sources:sources];
    [d pause:YES];
    NSMutableDictionary *third=[ch mutableCopy]; third[@"ident"]=@"third";
    NSArray *batch=@[ch,ch,second,third];
    assert([d add:batch book:book]==3);
    NSArray *selected=@[[d job:second],[d job:third]];
    begin();
    [d removeJobs:selected completion:^(NSUInteger failures){
        MPDownloads *restored=[[MPDownloads alloc] initWithStore:s sources:sources];
        assert(!failures&&restored.paused&&restored.jobs.count==1&&[restored job:ch]);
        NSLog(@"Batch removal preserved the unselected chapter and paused queue");
        [restored pause:NO];
        awaitDownload(s,sources,restored,ch,NO,240);
    }];
}

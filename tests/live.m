#import "MPSources.h"
#include <stdlib.h>
#include "MPAVIF.h"

// A second MangaRead regression case exercises the chapter list and the same
// page provider used by downloads. Keep only the page count and result.
static void sample(MPPages *pages,NSUInteger n,int step) {
    if(step==3) {
        printf("dandadan | chapter 1 (%lu pages, first/middle/last) | 0\n",(unsigned long)n);
        exit(0);
    }
    NSUInteger index=step==0?0:step==1?n/2:n-1;
    [pages page:index reply:^(NSData *bytes,NSInteger error){
        if(error||!bytes.length) {
            printf("dandadan | page %lu | %ld\n",(unsigned long)index+1,(long)(error?:-5)); exit(1);
        }
        sample(pages,n,step+1);
    }];
}
static void dandadan(MPSources *sources) {
    [[sources provider:@"mangaread"] request:MPChapters value:@"/manga/dandadan" order:nil page:1 language:nil reply:^(id feed,NSInteger error){
        NSDictionary *first=nil;
        for(NSDictionary *ch in feed[@"items"]) if([ch[@"ident"] isEqual:@"/manga/dandadan/chapter-1"]) { first=ch; break; }
        if(!first||error) { printf("dandadan | chapters | %ld\n",(long)(error?:-5)); exit(1); }
        MPPages *pages=[sources pages:first]; pages.downloading=YES;
        [pages prepare:^(NSNumber *n,NSInteger e){
            if(e||n.intValue<2) { printf("dandadan | page list | %ld\n",(long)(e?:-5)); exit(1); }
            sample(pages,n.unsignedIntegerValue,0);
        }];
    }];
}

// Exercise the same group search as Browse before any direct lookup.
static void globalSearch(MPSources *sources,MPStore *store) {
    store.state[@"settings"][@"sources"][@"md"][@"pauseUntil"]=@(NSDate.date.timeIntervalSince1970+900);
    __block BOOL hit=NO;
    NSMutableArray *report=[NSMutableArray array];
    [sources search:@"Dandadan" order:@"popular" source:nil page:1 result:^(NSString *sid,NSDictionary *page,NSInteger e){
        BOOL found=NO;
        for(NSDictionary *book in page[@"items"]) {
            NSString *name=[[MPText(book[@"title"]) lowercaseString] stringByReplacingOccurrencesOfString:@" " withString:@""];
            if([name containsString:@"dandadan"]) { found=YES; break; }
        }
        if([sid isEqual:@"md"]) hit=found;
        [report addObject:[NSString stringWithFormat:@"%@=%@",sid,e?@(e).stringValue:found?@"match":@"no match"]];
    } complete:^{
        printf("global | Dandadan (%s) | %d\n",[report componentsJoinedByString:@", "].UTF8String,hit?0:1);
        exit(hit?0:1);
    }];
}

// Separate from loopback fixtures. Never persist returned images in build artifacts.
int main(int argc,char **argv) {
    @autoreleasepool {
        if(argc!=3) return 2;
        NSString *sid=[NSString stringWithUTF8String:argv[1]];
        MPStore *store=[[MPStore alloc] initWithRoot:@"probe"];
        MPHTTP *http=[[MPHTTP alloc] initWithCA:[NSString stringWithUTF8String:argv[2]]];
        MPDex *dex=[[MPDex alloc] initWithHTTP:http];
        dex.language=@"en";
        MPSources *sources=[[MPSources alloc] initWithStore:store dex:dex];
        if([sid isEqual:@"global"]||[sid isEqual:@"popular"]||[sid isEqual:@"latest"]) {
            for(NSString *key in sources.ordered)
                if(![key isEqual:@"cubari"]) [sources configure:key enabled:YES language:nil priority:0];
        }
        if([sid isEqual:@"popular"]||[sid isEqual:@"latest"]) {
            NSMutableArray *report=[NSMutableArray array];
            __block int hits=0;
            for(NSString *key in sources.ordered)
                store.state[@"settings"][@"sources"][key][@"pauseUntil"]=@(NSDate.date.timeIntervalSince1970+900);
            [sources search:@"" order:sid source:nil page:1 result:^(NSString *key,NSDictionary *page,NSInteger e){
                NSUInteger n=[page[@"items"] count];
                if(!e&&n) hits++;
                [report addObject:[NSString stringWithFormat:@"%@=%@",key,e?@((long)e):@(n)]];
            } complete:^{
                printf("%s | combined (%s) | %d\n",sid.UTF8String,[report componentsJoinedByString:@", "].UTF8String,hits==13?0:1);
                exit(hits==13?0:1);
            }];
            dispatch_main();
        }
        if([sid isEqual:@"global"]) {
            globalSearch(sources,store);
            dispatch_main();
        }
        if([sid isEqual:@"dandadan"]) {
            dandadan(sources);
            dispatch_main();
        }
        NSString *label=sid;
        BOOL brazil=[sid isEqual:@"mangaball-pt"];
        if(brazil) sid=@"mangaball";
        if(![sources provider:sid]) return 2;
        [sources configure:sid enabled:YES language:brazil?@"pt-br":nil priority:0];
        [sources test:sid decode:^(NSData *bytes,dispatch_block_t pass,dispatch_block_t fail){
            if([MPFormat(bytes) isEqual:@"AVIF"]) {
                uint32_t w=0,h=0;
                const char *reason=NULL;
                uint8_t *pixels=MPAVIFDecode(bytes.bytes,bytes.length,768,1024,0,0,&w,&h,&reason);
                if(pixels) { free(pixels); pass(); } else fail();
                return;
            }
            if(![bytes writeToFile:@"sample" atomically:YES]) { fail(); return; }
            int status=system("python3 -c 'from PIL import Image; im=Image.open(\"sample\"); assert im.format in (\"JPEG\",\"PNG\",\"GIF\",\"WEBP\"); im.load()'");
            remove("sample");
            if(!status) pass(); else fail();
        } reply:^(id stage,NSInteger e){
            if([sid isEqual:@"mangapill"]&&[stage isEqual:@"reading"])
                fprintf(stderr,"Cover result %ld\n",(long)[[sources settings:sid][@"probeCoverError"] integerValue]);
            NSMutableArray *attempts=[NSMutableArray array];
            for(NSDictionary *row in [sources settings:sid][@"probeRows"])
                [attempts addObject:[NSString stringWithFormat:@"%@=%@",row[@"stage"],row[@"error"]]];
            if(attempts.count>1) stage=[attempts componentsJoinedByString:@", "];
            NSDictionary *last=[[sources settings:sid][@"probeRows"] lastObject];
            stage=[NSString stringWithFormat:@"%@ (%@, search=%@, cover=%@)",stage,last[@"outcome"],
                last[@"checks"][@"catalog"]?:@"-",last[@"checks"][@"cover"]?:@"-"];
            printf("%s | %s | %ld\n",label.UTF8String,[stage UTF8String],(long)e);
            exit(e?1:0);
        }];
    }
    dispatch_main();
}

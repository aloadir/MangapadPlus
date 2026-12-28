#import "MPSources.h"
#include <stdlib.h>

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
        if(![sources provider:sid]) return 2;
        [sources configure:sid enabled:YES language:nil priority:0];
        [sources test:sid decode:^(NSData *bytes,dispatch_block_t pass,dispatch_block_t fail){
            if(![bytes writeToFile:@"sample" atomically:YES]) { fail(); return; }
            int status=system("python3 -c 'from PIL import Image; im=Image.open(\"sample\"); assert im.format in (\"JPEG\",\"PNG\",\"GIF\",\"WEBP\"); im.load()'");
            remove("sample");
            if(!status) pass(); else fail();
        } reply:^(id stage,NSInteger e){
            if([sid isEqual:@"mangapill"]&&[stage isEqual:@"reading"])
                fprintf(stderr,"Cover result %ld\n",(long)[[sources settings:sid][@"probeCoverError"] integerValue]);
            printf("%s | %s | %ld\n",sid.UTF8String,[stage UTF8String],(long)e);
            exit(e?1:0);
        }];
    }
    dispatch_main();
}

#import "MPUI.h"

static NSNumber *modified(NSString *path) {
    NSDate *date=[NSFileManager.defaultManager attributesOfItemAtPath:path error:nil][NSFileModificationDate];
    return @(date.timeIntervalSince1970);
}
static NSDictionary *folderItem(NSString *path,NSDictionary *progress,BOOL pinned) {
    NSArray *rows=MPFolder(path);
    NSDictionary *summary=MPGroupSummary(path,rows,progress);
    NSMutableDictionary *item=[summary mutableCopy];
    item[@"path"]=path; item[@"folder"]=@YES; item[@"title"]=path.lastPathComponent;
    item[@"pinned"]=@(pinned);
    item[@"lastRead"]=summary[@"time"];
    if(![item[@"time"] doubleValue]) item[@"time"]=modified(path);
    if(![item[@"cover"] length]) for(NSDictionary *r in rows) if([r[@"dir"] boolValue]) {
        NSDictionary *child=MPGroupSummary(r[@"path"],MPFolder(r[@"path"]),progress);
        if([child[@"cover"] length]) { item[@"cover"]=child[@"cover"]; break; }
    }
    return item;
}
static NSArray *byRecent(NSArray *items) {
    return [items sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){
        NSComparisonResult r=[b[@"time"] compare:a[@"time"]];
        return r?:MPFileOrder(a[@"title"],b[@"title"]);
    }];
}
void MPScanLibrary(void (^reply)(NSArray *,NSArray *)) {
    NSString *root=MPGroupRoot(Store),*loose=L(@"Loose images",@"Imagens avulsas");
    NSDictionary *progress=[Store.state[@"progress"] copy];
    NSArray *pins=[Prefs()[@"pinnedFolders"] copy];
    NSMutableArray *series=[NSMutableArray array];
    NSMutableDictionary *counts=[NSMutableDictionary dictionary];
    for(NSDictionary *update in Store.state[@"updates"]) {
        NSString *key=BookID(update[@"book"]);
        if(![progress[MPKey(update[@"chapter"])][@"read"] boolValue]) counts[key]=@([counts[key] integerValue]+1);
    }
    for(NSDictionary *row in Store.state[@"library"]) if(row[@"manga"]) {
        NSDictionary *ed=[Sources editions:row[@"key"]];
        NSDictionary *book=ed?ed[@"options"][ed[@"selected"]]:nil;
        if(!book||[BookID(book) isEqual:row[@"key"]]) book=row[@"manga"];
        NSMutableDictionary *item=[book mutableCopy];
        NSString *key=BookID(book),*last=Store.state[@"lastKey"][key];
        item[@"libraryKey"]=row[@"key"]; item[@"badge"]=counts[key];
        if(last) { item[@"resume"]=last; item[@"lastRead"]=progress[last][@"t"]; }
        item[@"time"]=item[@"lastRead"]?:row[@"addedAt"]?:@0;
        [series addObject:item];
    }
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once,^{ queue=dispatch_queue_create("io.github.mangapadplus.library",DISPATCH_QUEUE_SERIAL); });
    dispatch_async(queue,^{ @autoreleasepool {
        NSMutableArray *files=[NSMutableArray array];
        for(NSString *path in pins) if([path hasPrefix:@"/var/mobile/Library/Mobile Documents/"])
            [series addObject:folderItem(path,progress,YES)];
        NSString *first=nil;
        NSUInteger images=0;
        for(NSDictionary *row in MPFolder(root)) {
            if([row[@"pending"] boolValue]) continue;
            NSString *path=row[@"path"];
            if([row[@"dir"] boolValue]) [files addObject:folderItem(path,progress,NO)];
            else if(MPImage(path)) { if(!first) first=path; images++; }
            else {
                NSString *key=[@"file:" stringByAppendingString:path];
                [files addObject:@{@"path":path,@"title":path.lastPathComponent,@"cover":path,@"resume":key,
                    @"lastRead":progress[key][@"t"]?:@0,@"time":progress[key][@"t"]?:modified(path),@"size":row[@"size"]}];
            }
        }
        if(first) {
            NSString *key=[@"dir:" stringByAppendingString:root];
            [files addObject:@{@"path":root,@"title":loose,@"cover":first,@"resume":key,@"images":@(images),
                @"lastRead":progress[key][@"t"]?:@0,@"time":progress[key][@"t"]?:modified(first)}];
        }
        NSArray *books=byRecent(series),*local=byRecent(files);
        dispatch_async(dispatch_get_main_queue(),^{reply(books,local);});
    }});
}

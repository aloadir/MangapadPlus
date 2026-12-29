#import "MPCore.h"
#include <sys/stat.h>
#include <unistd.h>
#include <errno.h>

static NSString *replace(NSString *s,NSString *pattern,NSString *replacement) {
    NSRegularExpression *re=[NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:NULL];
    return [re stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0,s.length) withTemplate:replacement];
}
static NSString *fold(NSString *name) {
    return replace(name.lowercaseString.decomposedStringWithCanonicalMapping,@"[^\\p{L}\\p{N}]+",@"");
}
NSString *MPSeriesName(NSString *filename) {
    NSString *s=[filename.lastPathComponent.stringByDeletingPathExtension stringByReplacingOccurrencesOfString:@"_" withString:@" "];
    if(![s containsString:@" "]) s=[s stringByReplacingOccurrencesOfString:@"." withString:@" "];
    s=replace(s,@"\\[[^\\]]*\\]|\\([^)]*\\)|\\{[^}]*\\}",@" ");
    s=replace(s,@"(?<![\\p{L}\\p{N}])(?:v|vol|volume|t|tomo|c|ch|chapter|cap|capítulo|ed|edição|issue|parte|livro|book|n[°º])\\.?\\s*#?\\s*\\d.*|#\\s*\\d.*",@"");
    s=replace(s,@"(?:^|[\\s–—-]+)\\d+(?:[.,]\\d+)?(?:\\s+[-–—]\\s+.*)?\\s*$",@"");
    s=replace(s,@"\\s+",@" ");
    s=[s stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" \t.-–—:"]];
    return fold(s).length?s:nil;
}
NSArray *MPGroupPlan(NSArray *rows) {
    NSMutableDictionary *folders=[NSMutableDictionary dictionary],*names=[NSMutableDictionary dictionary],*batches=[NSMutableDictionary dictionary];
    NSMutableSet *ambiguous=[NSMutableSet set];
    for(NSDictionary *row in rows) {
        NSString *path=row[@"path"],*name=path.lastPathComponent;
        if([row[@"dir"] boolValue]) {
            NSString *key=fold(name);
            if(folders[key]) [ambiguous addObject:key];
            folders[key]=name;
        } else if(MPBookFile(path)&&![row[@"pending"] boolValue]) {
            NSString *series=MPSeriesName(name);
            if(!series) continue;
            NSString *key=fold(series);
            if(!batches[key]) { batches[key]=[NSMutableArray array]; names[key]=series; }
            [batches[key] addObject:path];
        }
    }
    NSMutableArray *plan=[NSMutableArray array];
    for(NSString *key in [batches.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if([ambiguous containsObject:key]||(!folders[key]&&[batches[key] count]<2)) continue;
        [plan addObject:@{@"name":folders[key]?:names[key],@"paths":batches[key]}];
    }
    return plan;
}

// Images form one reading sequence. Books keep their independent positions.
NSDictionary *MPGroupSummary(NSString *folder,NSArray *rows,NSDictionary *progress) {
    NSMutableArray *keys=[NSMutableArray array];
    NSString *cover=nil,*latest=nil,*first=nil;
    NSUInteger read=0;
    double stamp=0;
    BOOL images=NO;
    for(NSDictionary *r in rows) {
        if([r[@"dir"] boolValue]||[r[@"pending"] boolValue]) continue;
        NSString *file=r[@"path"];
        if(!cover) cover=file;
        if(MPImage(file)) images=YES;
        else [keys addObject:[@"file:" stringByAppendingString:file]];
    }
    if(images) [keys addObject:[@"dir:" stringByAppendingString:folder]];
    for(NSString *key in keys) {
        NSDictionary *p=progress[key];
        if([p[@"read"] boolValue]) read++;
        else if(!first) first=key;
        if([p[@"t"] doubleValue]>stamp) { stamp=[p[@"t"] doubleValue]; latest=key; }
    }
    NSString *resume=latest;
    NSDictionary *p=latest?progress[latest]:nil;
    if(!latest||([p[@"read"] boolValue]&&[p[@"p"] integerValue]+1>=[p[@"c"] integerValue])) {
        resume=first?:latest;
        if(latest&&first) {
            for(NSUInteger i=[keys indexOfObject:latest]+1;i<keys.count;i++)
                if(![progress[keys[i]][@"read"] boolValue]) { resume=keys[i]; break; }
        }
    }
    return @{@"cover":cover?:@"",@"resume":resume?:@"",@"time":@(stamp),@"read":@(read),@"count":@(keys.count)};
}

NSString *MPGroupRoot(MPStore *store) { return [store.root stringByAppendingPathComponent:@"Manga"]; }
static BOOL safeName(NSString *name) {
    return name.length&&![name hasPrefix:@"."]&&![name containsString:@"/"]&&![name containsString:@"\\"]&&
        ![name isEqual:@"__MACOSX"]&&[name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound;
}
static BOOL directory(NSString *path) {
    struct stat st;
    return !lstat(path.fileSystemRepresentation,&st)&&S_ISDIR(st.st_mode);
}
static BOOL child(NSString *parent,NSString *path) {
    if(![path.stringByDeletingLastPathComponent isEqual:parent]||!safeName(path.lastPathComponent)) return NO;
    struct stat st;
    return !lstat(path.fileSystemRepresentation,&st)&&(S_ISDIR(st.st_mode)||
        (S_ISREG(st.st_mode)&&(MPBookFile(path)||MPImage(path))));
}
static NSString *relocate(MPStore *store,NSString *path,NSString *folder,NSString *name) {
    if(!safeName(name)||!directory(folder)) return nil;
    NSString *ext=directory(path)?@"":name.pathExtension;
    NSString *stem=ext.length?name.stringByDeletingPathExtension:name;
    for(int i=1;i<=10000;i++) {
        NSString *next=i==1?name:[NSString stringWithFormat:@"%@ (%d)%@%@",stem,i,ext.length?@".":@"",ext];
        NSString *target=[folder stringByAppendingPathComponent:next];
        struct stat st;
        if(!lstat(target.fileSystemRepresentation,&st)) continue;
        if(errno!=ENOENT||![NSFileManager.defaultManager moveItemAtPath:path toPath:target error:NULL]) return nil;
        [store move:path to:target];
        return target;
    }
    return nil;
}

// Keep the same image selected when files change position in a folder.
static NSArray *images(NSString *parent) {
    NSMutableArray *result=[NSMutableArray array];
    for(NSDictionary *r in MPFolder(parent))
        if(![r[@"dir"] boolValue]&&![r[@"pending"] boolValue]&&MPImage(r[@"path"])) [result addObject:r[@"path"]];
    return result;
}
static NSDictionary *anchor(MPStore *store,NSString *parent) {
    NSString *key=[@"dir:" stringByAppendingString:parent];
    NSDictionary *p=store.state[@"progress"][key];
    if(!p) return nil;
    NSArray *files=images(parent);
    NSUInteger i=[p[@"p"] unsignedIntegerValue];
    return i<files.count?@{@"path":files[i],@"key":key,@"entry":p}:nil;
}
static void restore(MPStore *store,NSDictionary *a,NSDictionary *moves) {
    if(!a) return;
    NSString *file=moves[a[@"path"]]?:a[@"path"],*parent=file.stringByDeletingLastPathComponent;
    NSArray *files=images(parent);
    NSUInteger i=[files indexOfObject:file];
    if(i==NSNotFound) return;
    NSString *key=[@"dir:" stringByAppendingString:parent],*old=a[@"key"];
    NSMutableDictionary *p=[a[@"entry"] mutableCopy];
    if(![key isEqual:old]) {
        if([store.state[@"progress"][key][@"t"] doubleValue]>[p[@"t"] doubleValue]) return;
        for(NSString *bucket in @[@"backgrounds",@"modes",@"pairs",@"blankPages"]) {
            NSMutableDictionary *d=store.state[bucket];
            if(d[old]&&!d[key]) d[key]=d[old];
        }
        NSMutableArray *recent=store.state[@"recents"];
        if([recent containsObject:old]) {
            [recent removeObject:key]; recent[[recent indexOfObject:old]]=key;
        }
        [store.state[@"progress"] removeObjectForKey:old];
        store.state[@"lastKey"][key]=key;
    }
    p[@"p"]=@(i); p[@"c"]=@(files.count);
    store.state[@"progress"][key]=p;
}
static BOOL transfer(MPStore *store,NSArray *paths,NSString *from,NSString *to) {
    NSMutableDictionary *moves=[NSMutableDictionary dictionary];
    NSDictionary *source=anchor(store,from),*target=anchor(store,to);
    for(NSString *path in paths) {
        NSString *dest=relocate(store,path,to,path.lastPathComponent);
        if(!dest) break;
        moves[path]=dest;
    }
    restore(store,target,moves); restore(store,source,moves);
    return moves.count==paths.count;
}
BOOL MPGroupFiles(MPStore *store,NSArray *paths,NSString *name) {
    NSString *root=MPGroupRoot(store);
    if(!safeName(name)||!directory(root)||!paths.count) return NO;
    for(NSString *file in paths) if(!child(root,file)||directory(file)) return NO;
    NSString *dest=[root stringByAppendingPathComponent:name];
    if(!directory(dest)&&![NSFileManager.defaultManager createDirectoryAtPath:dest withIntermediateDirectories:NO attributes:nil error:NULL]) return NO;
    BOOL ok=transfer(store,paths,root,dest);
    return [store flush]&&ok;
}
BOOL MPUngroup(MPStore *store,NSString *path) {
    NSString *root=MPGroupRoot(store);
    if(!directory(root)||!child(root,path)||!directory(path)) return NO;
    NSArray *names=[NSFileManager.defaultManager contentsOfDirectoryAtPath:path error:NULL];
    if(!names) return NO;
    NSMutableArray *files=[NSMutableArray array];
    for(NSString *name in names) {
        NSString *file=[path stringByAppendingPathComponent:name];
        if(!child(path,file)) return NO;
        [files addObject:file];
    }
    BOOL ok=transfer(store,files,path,root)&&!rmdir(path.fileSystemRepresentation);
    if(ok) [store move:path to:nil];
    return [store flush]&&ok;
}
NSString *MPRenameLocal(MPStore *store,NSString *path,NSString *name) {
    NSString *root=MPGroupRoot(store);
    if(!directory(root)||!child(root,path)||!safeName(name)) return nil;
    if(!directory(path)&&![name.pathExtension.lowercaseString isEqual:path.pathExtension.lowercaseString])
        name=[name stringByAppendingPathExtension:path.pathExtension];
    if([name isEqual:path.lastPathComponent]) return path;
    NSString *dest=relocate(store,path,root,name);
    return [store flush]?dest:nil;
}
BOOL MPDeleteLocal(MPStore *store,NSString *path) {
    NSString *root=MPGroupRoot(store);
    if(!directory(root)||!child(root,path)) return NO;
    if(![NSFileManager.defaultManager removeItemAtPath:path error:NULL]) return NO;
    [store move:path to:nil];
    return [store flush];
}

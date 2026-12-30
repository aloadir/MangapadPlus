#import "MPCore.h"
#import "MPZip.h"
#include <sys/stat.h>

static BOOL inspectPath(NSString *path,struct stat *info) {
    const char *name=path.fileSystemRepresentation;
    return name&&lstat(name,info)==0&&!S_ISLNK(info->st_mode);
}

BOOL MPIsPDF(NSString *path) { return [path.pathExtension.lowercaseString isEqual:@"pdf"]; }
BOOL MPBookFile(NSString *path) { return MPArchive(path)||MPIsPDF(path); }
BOOL MPArchive(NSString *path) {
    return [@[@"zip",@"cbz"] containsObject:path.pathExtension.lowercaseString];
}
NSComparisonResult MPFileOrder(NSString *a,NSString *b) {
#ifdef __APPLE__
    NSComparisonResult r=[a localizedStandardCompare:b];
#else
    NSComparisonResult r=[a compare:b options:NSNumericSearch|NSCaseInsensitiveSearch];
#endif
    return r?:[a compare:b options:NSLiteralSearch];
}
// Each row holds the final path even when only an iCloud placeholder exists.
NSArray *MPFolder(NSString *path) {
    NSFileManager *fm=NSFileManager.defaultManager;
    NSArray *names=[fm contentsOfDirectoryAtPath:path error:NULL];
    if(!names) return nil;
    NSMutableArray *rows=[NSMutableArray array];
    for(NSString *raw in names) {
        BOOL pending=[raw hasPrefix:@"."]&&[raw hasSuffix:@".icloud"]&&raw.length>8;
        if([raw hasPrefix:@"."]&&!pending) continue;
        NSString *name=pending?[raw substringWithRange:NSMakeRange(1,raw.length-8)]:raw;
        if([name hasPrefix:@"."]||[name isEqual:@"__MACOSX"]) continue;
        NSString *file=[path stringByAppendingPathComponent:name];
        if(pending&&[fm fileExistsAtPath:file]) continue;
        struct stat info;
        if(!inspectPath([path stringByAppendingPathComponent:raw],&info)) continue;
        BOOL dir=!pending&&S_ISDIR(info.st_mode);
        if(!dir&&(!S_ISREG(info.st_mode)||(!MPImage(name)&&!MPBookFile(name)))) continue;
        [rows addObject:@{@"path":file,@"dir":@(dir),@"pending":@(pending),@"size":@(info.st_size)}];
    }
    [rows sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){
        BOOL left=[a[@"dir"] boolValue],right=[b[@"dir"] boolValue];
        if(left!=right) return left?NSOrderedAscending:NSOrderedDescending;
        return MPFileOrder([a[@"path"] lastPathComponent],[b[@"path"] lastPathComponent]);
    }];
    return rows;
}
NSData *MPFirstPage(NSString *path) {
    struct stat info;
    if(!inspectPath(path,&info)||!S_ISREG(info.st_mode)) return nil;
    if(MPImage(path)) return info.st_size<=100ULL*1024*1024?[NSData dataWithContentsOfFile:path]:nil;
    if(!MPArchive(path)) return nil;
    MPZip *zip=mp_open(path.fileSystemRepresentation);
    NSString *first=nil;
    size_t best=0,length=0;
    for(size_t i=0;i<mp_count(zip);i++) {
        NSString *s=[NSString stringWithUTF8String:mp_name(zip,i)];
        if(s&&(!first||MPFileOrder(s,first)!=NSOrderedDescending)) { first=s; best=i; }
    }
    void *bytes=first?mp_read(zip,best,&length):NULL;
    mp_close(zip);
    return bytes?[NSData dataWithBytesNoCopy:bytes length:length freeWhenDone:YES]:nil;
}
static NSString *importFile(NSString *source,NSString *folder) {
    NSFileManager *fm=NSFileManager.defaultManager;
    NSString *name=source.lastPathComponent;
    if([name hasPrefix:@"."]||(!MPImage(name)&&!MPBookFile(name))) return nil;
    struct stat info;
    if(!inspectPath(source,&info)||!S_ISREG(info.st_mode)) return nil;
    if([source.stringByDeletingLastPathComponent isEqual:folder]) return source;
    NSString *ext=name.pathExtension,*stem=[name.stringByDeletingPathExtension precomposedStringWithCanonicalMapping];
    NSString *tmp=[folder stringByAppendingPathComponent:[@"." stringByAppendingString:NSUUID.UUID.UUIDString]];
    if(![fm copyItemAtPath:source toPath:tmp error:NULL]) {
        [fm removeItemAtPath:tmp error:NULL]; return nil;
    }
    NSString *result=nil;
    for(int i=1;i<=10000;i++) {
        NSString *suffix=[NSString stringWithFormat:@"%@.%@",i==1?@"":[NSString stringWithFormat:@" (%d)",i],ext];
        while(stem.length&&(stem.length+suffix.length>180||[stem lengthOfBytesUsingEncoding:NSUTF8StringEncoding]+suffix.length>255))
            stem=[stem substringToIndex:[stem rangeOfComposedCharacterSequenceAtIndex:stem.length-1].location];
        if(!stem.length) break;
        NSString *file=[folder stringByAppendingPathComponent:[stem stringByAppendingString:suffix]];
        if([fm fileExistsAtPath:file]) continue;
        if([fm moveItemAtPath:tmp toPath:file error:NULL]) result=file;
        break;
    }
    if(!result) [fm removeItemAtPath:tmp error:NULL];
    return result;
}

NSString *MPImport(NSString *source,NSString *folder) {
    NSString *result=importFile(source,folder);
    MPEvent(nil,@"Storage",result?0:-14,@"Import");
    return result;
}

#import "MPCore.h"
#import "MPZip.h"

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
        NSDictionary *attrs=[fm attributesOfItemAtPath:[path stringByAppendingPathComponent:raw] error:NULL];
        BOOL dir=!pending&&[attrs[NSFileType] isEqual:NSFileTypeDirectory];
        if(!dir&&(![attrs[NSFileType] isEqual:NSFileTypeRegular]||(!MPImage(name)&&!MPArchive(name)))) continue;
        [rows addObject:@{@"path":file,@"dir":@(dir),@"pending":@(pending),@"size":attrs[NSFileSize]?:@0}];
    }
    [rows sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){
        NSComparisonResult r=[b[@"dir"] compare:a[@"dir"]];
        return r?:MPFileOrder([a[@"path"] lastPathComponent],[b[@"path"] lastPathComponent]);
    }];
    return rows;
}
NSData *MPFirstPage(NSString *path) {
    NSDictionary *attrs=[NSFileManager.defaultManager attributesOfItemAtPath:path error:NULL];
    if(![attrs[NSFileType] isEqual:NSFileTypeRegular]) return nil;
    if(MPImage(path)) return [attrs[NSFileSize] unsignedLongLongValue]<=100ULL*1024*1024?[NSData dataWithContentsOfFile:path]:nil;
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
NSString *MPImport(NSString *source,NSString *folder) {
    NSFileManager *fm=NSFileManager.defaultManager;
    NSString *name=source.lastPathComponent;
    if([name hasPrefix:@"."]||(!MPImage(name)&&!MPArchive(name))) return nil;
    if(![[fm attributesOfItemAtPath:source error:NULL][NSFileType] isEqual:NSFileTypeRegular]) return nil;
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

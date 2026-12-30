#import "MPLog.h"
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <time.h>

static dispatch_queue_t writer;
static NSString *current,*previous;
static BOOL verbose;
static const long segment=1024*1024;
static NSDictionary *hosts(void) {
    static NSDictionary *names;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        names=@{@"mangadex.org":@"md",@"mangadex.network":@"md",@"weebcentral.com":@"weebcentral",
            @"cdn.readdetectiveconan.com":@"mangapill",
            @"mangalivre.blog":@"mangalivre",@"mangaread.org":@"mangaread",@"mangapill.com":@"mangapill",
            @"fanfox.net":@"mangafox",@"mfcdn.net":@"mangafox",@"mangafox.me":@"mangafox",
            @"mangahere.com":@"mangahere",@"mangahere.org":@"mangahere",
            @"mangahere.cc":@"mangahere",@"cubari.moe":@"cubari",
            @"demonicscans.org":@"mangademon",@"mangahub.io":@"mangahub",@"mangafreak.me":@"mangafreak",
            @"mangakatana.com":@"mangakatana",@"atsu.moe":@"atsumaru",@"mangaball.net":@"mangaball"};
    });
    return names;
}
NSString *MPHostSource(NSString *url) {
    NSString *host=[NSURL URLWithString:url].host.lowercaseString;
    while(host.length) {
        if(hosts()[host]) return hosts()[host];
        NSRange dot=[host rangeOfString:@"."];
        if(dot.location==NSNotFound) break;
        host=[host substringFromIndex:dot.location+1];
    }
    return @"-";
}
NSString *MPFormat(NSData *data) {
    const unsigned char *b=data.bytes;
    if(data.length>=12) {
        if(b[0]==0xff&&b[1]==0xd8) return @"JPEG";
        if(!memcmp(b,"\x89PNG",4)) return @"PNG";
        if(!memcmp(b,"GIF8",4)) return @"GIF";
        if(!memcmp(b,"RIFF",4)&&!memcmp(b+8,"WEBP",4)) return @"WebP";
        if(!memcmp(b+4,"ftyp",4)) {
            uint32_t size=((uint32_t)b[0]<<24)|(b[1]<<16)|(b[2]<<8)|b[3];
            for(NSUInteger i=8;i+4<=MIN(MIN(data.length,size),256);i+=4)
                if(i!=12&&!memcmp(b+i,"avif",4)) return @"AVIF";
        }
        if(!memcmp(b,"BM",2)) return @"BMP";
        if(!memcmp(b,"II*\0",4)||!memcmp(b,"MM\0*",4)) return @"TIFF";
    }
    return @"?";
}
static NSString *safeLabel(id value) {
    if(![value isKindOfClass:NSString.class]||![value length]) return @"-";
    NSString *s=value;
    if([s containsString:@"/"]||[s containsString:@"\\"]||[s containsString:@"?"]||[s containsString:@"@"]) return @"-";
    NSMutableCharacterSet *allowed=[NSCharacterSet.alphanumericCharacterSet mutableCopy];
    [allowed addCharactersInString:@" .,_-()"];
    s=[[s componentsSeparatedByCharactersInSet:allowed.invertedSet] componentsJoinedByString:@" "];
    return [s substringToIndex:MIN(s.length,64)];
}
NSString *MPLogContext(NSDictionary *settings,NSDictionary *book,NSDictionary *chapter) {
    if(![settings[@"logTitles"] boolValue]||![[hosts() allValues] containsObject:book[@"source"]?:@""]) return @"";
    return [NSString stringWithFormat:@" series=%@ chapter=%@",safeLabel(book[@"title"]),safeLabel(chapter[@"number"])];
}
void MPLogDetail(BOOL on) { __atomic_store_n(&verbose,on,__ATOMIC_RELAXED); }
BOOL MPVerbose(void) { return __atomic_load_n(&verbose,__ATOMIC_RELAXED); }
void MPLogStart(NSString *root,BOOL detailed) {
    writer=dispatch_queue_create("io.github.mangapadplus.log",DISPATCH_QUEUE_SERIAL);
    current=[root stringByAppendingPathComponent:@".events"];
    previous=[current stringByAppendingString:@".old"];
    MPLogDetail(detailed);
}
void MPLogDrain(void) { if(writer) dispatch_sync(writer,^{}); }
void MPEvent(NSString *source,NSString *category,NSInteger error,NSString *message) {
    if(!writer) return;
    time_t stamp=time(NULL);
    dispatch_async(writer,^{ @autoreleasepool {
        struct tm t; char date[32];
        localtime_r(&stamp,&t);
        strftime(date,sizeof date,"%Y-%m-%d %H:%M:%S",&t);
        NSString *sid=source&&[[hosts() allValues] containsObject:source]?source:@"-";
        NSString *line=[NSString stringWithFormat:@"%s | %@ | %@ | %@ | %@%@\n",date,error?@"ERROR":@"INFO",
            sid,category,message,error?[NSString stringWithFormat:@" code=%ld",(long)error]:@""];
        NSData *data=[line dataUsingEncoding:NSUTF8StringEncoding];
        if(data.length>1024) return;
        const char *path=current.fileSystemRepresentation;
        FILE *file=fopen(path,"ab");
        if(!file) return;
        fseek(file,0,SEEK_END);
        if(ftell(file)+(long)data.length>segment) {
            fclose(file);
            if(rename(path,previous.fileSystemRepresentation)) return;
            file=fopen(path,"ab");
            if(!file) return;
        }
        fwrite(data.bytes,1,data.length,file);
        fclose(file);
    }});
}
void MPLogRead(NSString *source,NSString *category,NSString *level,void (^reply)(NSString *)) {
    dispatch_async(writer,^{ @autoreleasepool {
        NSMutableString *out=[NSMutableString string];
        for(NSString *path in @[previous,current]) {
            NSString *text=[NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
            if(!text) continue;
            if(!source&&!category&&!level) { [out appendString:text]; continue; }
            for(NSString *line in [text componentsSeparatedByString:@"\n"]) @autoreleasepool {
                NSArray *parts=[line componentsSeparatedByString:@" | "];
                if(parts.count<5||(source&&![parts[2] isEqual:source])||(category&&![parts[3] isEqual:category])||
                    (level&&![parts[1] isEqual:level])) continue;
                [out appendFormat:@"%@\n",line];
            }
        }
        dispatch_async(dispatch_get_main_queue(),^{ reply(out); });
    }});
}
void MPLogClear(void (^reply)(BOOL)) {
    dispatch_async(writer,^{
        BOOL ok=YES;
        for(NSString *path in @[previous,current]) if(remove(path.fileSystemRepresentation)&&errno!=ENOENT) ok=NO;
        dispatch_async(dispatch_get_main_queue(),^{reply(ok);});
    });
}

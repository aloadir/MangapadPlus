#import "MPPDF.h"
#import "../core/MPPDFRules.h"
#import <ImageIO/ImageIO.h>
#import <QuartzCore/QuartzCore.h>
#include <mbedtls/sha256.h>
#import <objc/runtime.h>
static char cropKey;
CGRect MPPDFCrop(UIImage *image) {
    NSValue *value=objc_getAssociatedObject(image,&cropKey);
    return value?value.CGRectValue:CGRectMake(0,0,1,1);
}
static UIImage *trimPaper(UIImage *image) {
    int w=(int)image.size.width,h=(int)image.size.height;
    if(w<32||h<32||(long long)w*h>2500000) return image;
    CGColorSpaceRef rgb=CGColorSpaceCreateDeviceRGB();
    if(!rgb) return image;
    CGContextRef ctx=CGBitmapContextCreate(NULL,w,h,8,w*4,rgb,kCGImageAlphaNoneSkipLast|kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgb);
    if(!ctx) return image;
    CGContextDrawImage(ctx,CGRectMake(0,0,w,h),image.CGImage);
    int crop[4];
    MPTrimPaper(CGBitmapContextGetData(ctx),w,h,4*w,crop);
    CGContextRelease(ctx);
    if(crop[2]==w&&crop[3]==h) return image;
    CGImageRef cut=CGImageCreateWithImageInRect(image.CGImage,CGRectMake(crop[0],crop[1],crop[2],crop[3]));
    if(!cut) return image;
    UIImage *result=[UIImage imageWithCGImage:cut]; CGImageRelease(cut);
    CGRect fraction=CGRectMake((CGFloat)crop[0]/w,(CGFloat)crop[1]/h,(CGFloat)crop[2]/w,(CGFloat)crop[3]/h);
    objc_setAssociatedObject(result,&cropKey,[NSValue valueWithCGRect:fraction],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return result;
}

static dispatch_queue_t pdfQueue(void) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once,^{ q=dispatch_queue_create("io.github.mangapadplus.pdf",DISPATCH_QUEUE_SERIAL); });
    return q;
}
// Serialize Core Graphics access, but let new visible pages jump ahead of lookahead.
@interface MPPDFTask : MPTask
@property(weak) NSOperation *operation;
@end
@implementation MPPDFTask
- (void)cancel { [super cancel]; [_operation cancel]; }
@end
void MPPDFPrioritize(MPTask *task) {
    if([task isKindOfClass:MPPDFTask.class]) ((MPPDFTask *)task).operation.queuePriority=NSOperationQueuePriorityHigh;
}
static void enqueuePDF(MPPDFTask *task,NSOperationQueuePriority priority,dispatch_block_t work) {
    static NSOperationQueue *queue;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        queue=[NSOperationQueue new];
        queue.maxConcurrentOperationCount=1;
        queue.underlyingQueue=pdfQueue();
    });
    NSBlockOperation *op=[NSBlockOperation blockOperationWithBlock:work];
    task.operation=op; op.queuePriority=priority; [queue addOperation:op];
}
static CGPDFDocumentRef openPDF(NSString *path,NSInteger *error) {
    *error=-16;
    NSDictionary *attrs=[NSFileManager.defaultManager attributesOfItemAtPath:path error:NULL];
    if(![attrs[NSFileType] isEqual:NSFileTypeRegular]) { *error=-6; return NULL; }
    CGPDFDocumentRef doc=CGPDFDocumentCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path]);
    if(!doc) return NULL;
    if(CGPDFDocumentIsEncrypted(doc)&&!CGPDFDocumentIsUnlocked(doc)&&
       !CGPDFDocumentUnlockWithPassword(doc,"")) {
        *error=-15; CGPDFDocumentRelease(doc); return NULL;
    }
    size_t count=CGPDFDocumentGetNumberOfPages(doc);
    if(!count||count>100000) { CGPDFDocumentRelease(doc); return NULL; }
    *error=0; return doc;
}
static NSString *cacheBase(NSString *path) {
    NSDictionary *attrs=[NSFileManager.defaultManager attributesOfItemAtPath:path error:NULL];
    if(!attrs[NSFileModificationDate]||!attrs[NSFileSize]) return nil;
    NSString *identity=[NSString stringWithFormat:@"%@|%.9f|%@",path,[attrs[NSFileModificationDate] timeIntervalSince1970],attrs[NSFileSize]];
    NSData *bytes=[identity dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char hash[32];
    if(!bytes||mbedtls_sha256(bytes.bytes,bytes.length,hash,0)) return nil;
    NSMutableString *name=[NSMutableString stringWithString:@".cache/pdf-"];
    for(int i=0;i<20;i++) [name appendFormat:@"%02x",hash[i]];
    return [Store.root stringByAppendingPathComponent:name];
}
static void writePage(UIImage *image,NSString *path) {
    NSFileManager *fm=NSFileManager.defaultManager;
    NSString *folder=path.stringByDeletingLastPathComponent;
    if([[fm attributesOfFileSystemForPath:folder error:NULL][NSFileSystemFreeSize] unsignedLongLongValue]<48ULL*1024*1024) return;
    NSData *data=UIImageJPEGRepresentation(image,.97);
    if(!data.length||![data writeToFile:path atomically:YES]) return;
    static NSUInteger writes;
    if(writes++%16) return;
    NSMutableArray *files=[NSMutableArray array];
    unsigned long long total=0;
    for(NSString *name in [fm contentsOfDirectoryAtPath:folder error:NULL]) {
        if(![name hasPrefix:@"pdf-"]||![name hasSuffix:@".jpg"]) continue;
        NSString *file=[folder stringByAppendingPathComponent:name];
        NSDictionary *attrs=[fm attributesOfItemAtPath:file error:NULL];
        if(![attrs[NSFileType] isEqual:NSFileTypeRegular]||!attrs[NSFileModificationDate]||!attrs[NSFileSize]) continue;
        [files addObject:@[attrs[NSFileModificationDate],file,attrs[NSFileSize]]];
        total+=[attrs[NSFileSize] unsignedLongLongValue];
    }
    if(total<=250ULL*1024*1024) return;
    [files sortUsingComparator:^NSComparisonResult(NSArray *a,NSArray *b){return [a[0] compare:b[0]];}];
    for(NSArray *entry in files) {
        if([fm removeItemAtPath:entry[1] error:NULL]) total-=[entry[2] unsignedLongLongValue];
        if(total<=225ULL*1024*1024) break;
    }
}
// Keep at most one optional disk write in flight outside the rendering queue.
static dispatch_semaphore_t cacheSlot(void) {
    static dispatch_semaphore_t slot;
    static dispatch_once_t once;
    dispatch_once(&once,^{slot=dispatch_semaphore_create(1);});
    return slot;
}
void MPWaitForPDFWrites(void) {
    dispatch_sync(pdfQueue(),^{
        dispatch_semaphore_wait(cacheSlot(),DISPATCH_TIME_FOREVER);
        dispatch_semaphore_signal(cacheSlot());
    });
}
static void savePage(UIImage *image,NSString *path) {
    dispatch_semaphore_t slot=cacheSlot();
    if(dispatch_semaphore_wait(slot,DISPATCH_TIME_NOW)) return;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW,0),^{ @autoreleasepool {
        writePage(image,path);
        dispatch_semaphore_signal(slot);
    }});
}
// Downsample JPEGs without applying EXIF orientation. The PDF transform owns rotation.
UIImage *MPPDFImage(NSData *jpeg,int width,int height,int channels,int limit) {
    if(!jpeg.length) return nil;
    CGImageSourceRef src=CGImageSourceCreateWithData((__bridge CFDataRef)jpeg,NULL);
    if(!src) return nil;
    NSDictionary *p=CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src,0,NULL));
    NSString *model=p[(__bridge NSString *)kCGImagePropertyColorModel];
    if(!width&&!height) {
        width=[p[(__bridge NSString *)kCGImagePropertyPixelWidth] intValue];
        height=[p[(__bridge NSString *)kCGImagePropertyPixelHeight] intValue];
        if(width<1||height<1||width>32768||height>32768||width*height>9000000) { CFRelease(src); return nil; }
        limit=MAX(width,height);
    }
    BOOL valid=[p[(__bridge NSString *)kCGImagePropertyPixelWidth] intValue]==width&&
               [p[(__bridge NSString *)kCGImagePropertyPixelHeight] intValue]==height&&
               [model isEqual:(__bridge NSString *)(channels==1?kCGImagePropertyColorModelGray:kCGImagePropertyColorModelRGB)];
    NSDictionary *options=@{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
        (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform:@NO,
        (__bridge NSString *)kCGImageSourceShouldCacheImmediately:@YES,
        (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@(limit)};
    CGImageRef raw=valid?CGImageSourceCreateThumbnailAtIndex(src,0,(__bridge CFDictionaryRef)options):NULL;
    CFRelease(src);
    if(!raw) return nil;
    UIImage *image=[UIImage imageWithCGImage:raw]; CGImageRelease(raw); return image;
}
static NSString *cachedPage(NSString *base,NSUInteger index,CGFloat width,CGFloat height) {
    return [base stringByAppendingFormat:@"-v4-%lu-%.0fx%.0f.jpg",(unsigned long)index,width,height];
}
static UIImage *drawPDF(CGPDFDocumentRef doc,NSUInteger index,CGFloat width,CGFloat height,NSString *base,BOOL cover) {
    CGPDFPageRef page=CGPDFDocumentGetPage(doc,index+1);
    if(!page) return nil;
    CGRect box=CGRectIntersection(CGPDFPageGetBoxRect(page,kCGPDFCropBox),CGPDFPageGetBoxRect(page,kCGPDFMediaBox));
    int w,h;
    if(CGRectIsEmpty(box)||!isfinite(box.origin.x)||!isfinite(box.origin.y)||
       !MPPDFSize(box.size.width,box.size.height,CGPDFPageGetRotationAngle(page),width,height,&w,&h)) return nil;
    NSString *file=cachedPage(base,index,width,height);
    CFTimeInterval start=CACurrentMediaTime();
    UIImage *image=MPScanPage(page,box,MAX(w,h));
    if(!image) {
        // MangaPad MRPDF drawPage uses one complete bitmap for both passes.
        CGColorSpaceRef color=CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx=color?CGBitmapContextCreate(NULL,w,h,8,0,color,
            kCGBitmapByteOrder32Little|kCGImageAlphaNoneSkipFirst):NULL;
        if(color) CGColorSpaceRelease(color);
        if(!ctx) return nil;
        CGContextSetRGBFillColor(ctx,1,1,1,1);
        CGContextFillRect(ctx,CGRectMake(0,0,w,h));
        CGContextSetInterpolationQuality(ctx,kCGInterpolationMedium);
        CGFloat pw=box.size.width,ph=box.size.height;
        if(CGPDFPageGetRotationAngle(page)%180) { pw=box.size.height; ph=box.size.width; }
        CGContextScaleCTM(ctx,w/pw,h/ph);
        CGContextConcatCTM(ctx,CGPDFPageGetDrawingTransform(page,kCGPDFCropBox,CGRectMake(0,0,pw,ph),0,true));
        CGContextClipToRect(ctx,box);
        CGContextDrawPDFPage(ctx,page);
        CGImageRef bitmap=CGBitmapContextCreateImage(ctx);
        CGContextRelease(ctx);
        if(!bitmap) return nil;
        image=[UIImage imageWithCGImage:bitmap]; CGImageRelease(bitmap);
    }
    if(file&&image&&(cover||CACurrentMediaTime()-start>.10))
        savePage(image,file);
    return image;
}
UIImage *MPPDFCover(NSString *path,NSInteger *error) {
    __block UIImage *result=nil;
    __block NSInteger status=0;
    dispatch_sync(pdfQueue(),^{ @autoreleasepool {
        NSString *base=cacheBase(path);
        NSString *file=cachedPage(base,0,116,152);
        if(file) result=MPPDFImage([NSData dataWithContentsOfFile:file],0,0,3,0);
        if(result) return;
        CGPDFDocumentRef doc=openPDF(path,&status);
        if(doc) {
            result=drawPDF(doc,0,116,152,base,YES);
            if(!result) status=-16;
            CGPDFDocumentRelease(doc);
        }
    }});
    if(error) *error=status;
    return result;
}

@implementation MPPDFPages {
    NSString *_file,*_base;
    CGPDFDocumentRef _doc;
    int _renders;
}
- (instancetype)initWithPath:(NSString *)path {
    if((self=[super initWithPath:path])) _file=[path copy];
    return self;
}
- (void)dealloc {
    CGPDFDocumentRef doc=_doc;
    if(doc) dispatch_async(pdfQueue(),^{CGPDFDocumentRelease(doc);});
}
- (MPTask *)prepare:(MPReply)reply {
    MPTask *task=[MPTask new];
    dispatch_async(pdfQueue(),^{ @autoreleasepool {
        if(task.cancelled) return;
        if(self->_doc) CGPDFDocumentRelease(self->_doc);
        NSInteger status=0;
        self->_doc=openPDF(self->_file,&status);
        self->_base=cacheBase(self->_file); self->_renders=0;
        NSUInteger count=self->_doc?CGPDFDocumentGetNumberOfPages(self->_doc):0;
        dispatch_async(dispatch_get_main_queue(),^{ if(!task.cancelled) reply(@(count),status); });
    }});
    return task;
}
- (void)recycle {
    if(_doc&&++_renders>=12) {
        CGPDFDocumentRelease(_doc); _doc=NULL; _renders=0;
    }
}
- (MPTask *)highResolution:(NSUInteger)index crop:(CGRect)crop reply:(void (^)(UIImage *))reply {
    MPPDFTask *task=[MPPDFTask new];
    enqueuePDF(task,NSOperationQueuePriorityVeryHigh,^{ @autoreleasepool {
        if(task.cancelled) return;
        NSInteger status=0;
        if(!self->_doc) self->_doc=openPDF(self->_file,&status);
        UIImage *image=self->_doc?drawPDF(self->_doc,index,2048,2048,nil,NO):nil;
        [self recycle];
        if(task.cancelled) return;
        if(image&&!CGRectEqualToRect(crop,CGRectMake(0,0,1,1))) {
            int rect[4];
            MPScaleCrop(image.size.width,image.size.height,crop.origin.x,crop.origin.y,
                        crop.size.width,crop.size.height,rect);
            CGImageRef cut=CGImageCreateWithImageInRect(image.CGImage,CGRectMake(rect[0],rect[1],rect[2],rect[3]));
            image=cut?[UIImage imageWithCGImage:cut]:nil;
            if(cut) CGImageRelease(cut);
        }
        dispatch_async(dispatch_get_main_queue(),^{ if(!task.cancelled) reply(image); });
    }});
    return task;
}
- (MPTask *)render:(NSUInteger)index width:(CGFloat)width height:(CGFloat)height visible:(BOOL)visible trim:(BOOL)trim reply:(MPReply)reply {
    MPPDFTask *task=[MPPDFTask new];
    // Reserve enough pixels before removing paper, including prefetched pages.
    CGFloat density=MPBaseDensity(width,height,trim);
    width=floor(width*density); height=floor(height*density);
    enqueuePDF(task,visible?NSOperationQueuePriorityHigh:NSOperationQueuePriorityLow,^{ @autoreleasepool {
        if(task.cancelled) return;
        NSString *file=cachedPage(self->_base,index,width,height);
        UIImage *cached=file?MPPDFImage([NSData dataWithContentsOfFile:file],0,0,3,0):nil;
        if(task.cancelled) return;
        if(cached) {
            if(trim) cached=trimPaper(cached);
            MPMarkEdges(cached);
            dispatch_async(dispatch_get_main_queue(),^{if(!task.cancelled) reply(cached,0);});
            return;
        }
        NSInteger status=0;
        if(!self->_doc) {
            self->_doc=openPDF(self->_file,&status);
            self->_base=cacheBase(self->_file);
        }
        UIImage *image=self->_doc?drawPDF(self->_doc,index,width,height,self->_base,NO):nil;
        [self recycle];
        if(task.cancelled) return;
        if(image&&trim) image=trimPaper(image);
        if(image) MPMarkEdges(image);
        dispatch_async(dispatch_get_main_queue(),^{ if(!task.cancelled) reply(image,image?0:(status?:-16)); });
    }});
    return task;
}
@end

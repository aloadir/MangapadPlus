#import "MPPDF.h"
#import "../core/MPLayout.h"
#import <ImageIO/ImageIO.h>
#import <objc/runtime.h>
#include <webp/decode.h>
#include "../core/MPAVIF.h"
#include <math.h>

static void releasePixels(void *ctx,const void *data,size_t length) { free((void *)data); }

static UIImage *thumbnail(NSData *data,CGFloat width,CGFloat height,BOOL zoom,BOOL cover) {
    if(!data.length) return nil;
    if([MPFormat(data) isEqual:@"AVIF"]) {
        uint32_t x,y;
        const char *status;
        uint8_t *pixels=MPAVIFDecode(data.bytes,data.length,width,height,zoom,cover,&x,&y,&status);
        if(!pixels) {
            MPEvent(nil,@"Image",-5,[NSString stringWithFormat:@"AVIF %s",status]);
            return nil;
        }
        CGDataProviderRef provider=CGDataProviderCreateWithData(NULL,pixels,(size_t)x*y*4,releasePixels);
        if(!provider) { free(pixels); return nil; }
        CGColorSpaceRef rgb=CGColorSpaceCreateDeviceRGB();
        CGImageRef bitmap=rgb?CGImageCreate(x,y,8,32,x*4,rgb,kCGBitmapByteOrder32Little|kCGImageAlphaPremultipliedFirst,provider,NULL,false,kCGRenderingIntentDefault):NULL;
        if(rgb) CGColorSpaceRelease(rgb);
        CGDataProviderRelease(provider);
        if(!bitmap) return nil;
        UIImage *result=[UIImage imageWithCGImage:bitmap];
        CGImageRelease(bitmap);
        return result;
    }
    WebPDecoderConfig config;
    BOOL webp=WebPInitDecoderConfig(&config) && WebPGetFeatures(data.bytes,data.length,&config.input)==VP8_STATUS_OK;
    CGImageSourceRef source=NULL;
    double w=0,h=0;
    if(webp) {w=config.input.width; h=config.input.height;}
    else {
        source=CGImageSourceCreateWithData((__bridge CFDataRef)data,NULL);
        if(!source) return nil;
        NSDictionary *props=CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source,0,NULL));
        w=[props[(__bridge NSString *)kCGImagePropertyPixelWidth] doubleValue];
        h=[props[(__bridge NSString *)kCGImagePropertyPixelHeight] doubleValue];
    }
    if(w<=0||h<=0||w>1000000||h>1000000) {if(source) CFRelease(source);return nil;}
    double scale=MIN(1.,width/w);
    if(height>0) scale=MIN(scale,height/h);
    if(zoom) scale=MIN(1.,2048./MAX(w,h));
    scale=MIN(scale,sqrt((cover?160000.:9000000.)/(w*h)));
    scale=MIN(scale,32768./MAX(w,h));
    int x=MAX(1,(int)(w*scale)),y=MAX(1,(int)(h*scale));
    CGImageRef bitmap=NULL;
    if(source) {
        NSDictionary *options=@{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
            (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform:@YES,
            (__bridge NSString *)kCGImageSourceShouldCacheImmediately:@YES,
            (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@(MAX(x,y))};
        bitmap=CGImageSourceCreateThumbnailAtIndex(source,0,(__bridge CFDictionaryRef)options);
        CFRelease(source);
    } else {
        config.options.use_scaling=1; config.options.scaled_width=x; config.options.scaled_height=y;
        config.output.colorspace=MODE_bgrA;
        config.output.is_external_memory=1;
        config.output.u.RGBA.stride=x*4;
        config.output.u.RGBA.size=(size_t)x*y*4;
        void *pixels=malloc(config.output.u.RGBA.size);
        if(!pixels) return nil;
        config.output.u.RGBA.rgba=pixels;
        if(WebPDecode(data.bytes,data.length,&config)!=VP8_STATUS_OK) {free(pixels); return nil;}
        WebPRGBABuffer b=config.output.u.RGBA;
        CGDataProviderRef provider=CGDataProviderCreateWithData(NULL,b.rgba,b.size,releasePixels);
        if(!provider) { free(pixels); return nil; }
        CGColorSpaceRef rgb=CGColorSpaceCreateDeviceRGB();
        bitmap=CGImageCreate(x,y,8,32,b.stride,rgb,kCGBitmapByteOrder32Little|kCGImageAlphaPremultipliedFirst,provider,NULL,false,kCGRenderingIntentDefault);
        CGColorSpaceRelease(rgb); CGDataProviderRelease(provider);
    }
    if(!bitmap) return nil;
    UIImage *image=[UIImage imageWithCGImage:bitmap]; CGImageRelease(bitmap);
    return image;
}
UIImage *FileThumbnail(NSString *path) {
    if(MPIsPDF(path)) return MPPDFCover(path,NULL);
    return thumbnail(MPFirstPage(path),116,152,NO,YES);
}
static char edgeKey;
int EdgeMask(UIImage *image) { return [objc_getAssociatedObject(image,&edgeKey) intValue]; }

// Render only four one-pixel strips of the already oriented thumbnail.
// No full-page pixel buffer, image download or UI-thread scan is needed.
static int sampleEdges(CGImageRef image) {
    CGFloat w=CGImageGetWidth(image),h=CGImageGetHeight(image);
    CGRect strips[]={CGRectMake(0,0,1,h),CGRectMake(w-1,0,1,h),
                     CGRectMake(0,0,w,1),CGRectMake(0,h-1,w,1)};
    CGColorSpaceRef gray=CGColorSpaceCreateDeviceGray();
    if(!gray) return 0;
    int mask=0;
    for(int side=0;side<4;side++) {
        CGImageRef strip=CGImageCreateWithImageInRect(image,strips[side]);
        if(!strip) continue;
        unsigned char samples[64]={0};
        size_t x=side<2?1:64,y=side<2?64:1;
        CGContextRef c=CGBitmapContextCreate(samples,x,y,8,x,gray,kCGImageAlphaNone);
        if(c) {
            CGContextSetInterpolationQuality(c,kCGInterpolationNone);
            CGContextDrawImage(c,CGRectMake(0,0,x,y),strip);
            CGContextRelease(c);
            mask|=MPWhiteEdge(samples)<<side;
        }
        CGImageRelease(strip);
    }
    CGColorSpaceRelease(gray);
    return mask;
}
void MPMarkEdges(UIImage *image) {
    objc_setAssociatedObject(image,&edgeKey,@(sampleEdges(image.CGImage)),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
void Decode(NSData *data,CGFloat width,CGFloat height,BOOL zoom,BOOL cover,void (^done)(UIImage *)) {
    MPDecodeWanted(data,width,height,zoom,cover,nil,done);
}
void MPDecodeWanted(NSData *data,CGFloat width,CGFloat height,BOOL zoom,BOOL cover,BOOL (^wanted)(void),void (^done)(UIImage *)) {
    static dispatch_once_t once;
    static dispatch_queue_t queue;
    dispatch_once(&once,^{queue=dispatch_queue_create("io.github.mangapadplus.decode",DISPATCH_QUEUE_SERIAL);});
    dispatch_async(queue,^{ @autoreleasepool {
        if(wanted) {
            __block BOOL current=NO;
            dispatch_sync(dispatch_get_main_queue(),^{current=wanted();});
            if(!current) return;
        }
        UIImage *image=thumbnail(data,width,height,zoom,cover);
        if(!image||MPVerbose()) MPEvent(nil,@"Image",image?0:-5,[NSString stringWithFormat:@"%@ %@ bytes=%@ decoded=%.0fx%.0f",
            cover?@"Cover":@"Page",MPFormat(data),@(data.length),image.size.width,image.size.height]);
        if(image&&!cover&&!zoom) MPMarkEdges(image);
        dispatch_async(dispatch_get_main_queue(),^{done(image);});
    }});
}
void SetPicture(UIView *view,UIImage *image) {
    for(UIView *v in view.subviews) [v removeFromSuperview];
    CGFloat w=image.size.width,h=image.size.height;
    if(h<=2048) {
        UIImageView *page=[[UIImageView alloc] initWithImage:image];
        page.frame=view.bounds; [view addSubview:page];
        return;
    }
    int step=1024;
    for(int y=0;y<h;y+=step) {
        CGFloat slice=MIN(step,h-y);
        CGImageRef part=CGImageCreateWithImageInRect(image.CGImage,CGRectMake(0,y,w,slice));
        if(!part) continue;
        UIImageView *tile=[[UIImageView alloc] initWithImage:[UIImage imageWithCGImage:part]];
        CGImageRelease(part);
        CGFloat scale=view.bounds.size.height/h;
        tile.frame=CGRectMake(0,round(y*scale),view.bounds.size.width,round((y+slice)*scale)-round(y*scale));
        [view addSubview:tile];
    }
}
static MPTrackedCache *covers;
unsigned long long CoverBytes(void) { return [covers estimatedBytes]; }
static NSUInteger coverGeneration;
static char requestKey;
void ClearCovers(void) { coverGeneration++; [covers removeAllObjects]; }
static dispatch_queue_t coverQueue(void) {
    static dispatch_queue_t q; static dispatch_once_t once;
    dispatch_once(&once,^{ q=dispatch_queue_create("io.github.mangapadplus.librarycovers",DISPATCH_QUEUE_SERIAL); });
    return q;
}
static BOOL savedEdition(NSString *key) {
    for(NSDictionary *row in Store.state[@"library"]) {
        NSString *parent=row[@"key"];
        if([key isEqual:parent]||[Sources editions:parent][@"options"][key]) return YES;
    }
    return NO;
}
void ForgetCovers(NSArray *keys) {
    for(NSString *key in keys) if(!savedEdition(key))
        dispatch_async(coverQueue(),^{ [Store deleteCover:key]; });
}
void PinCover(NSDictionary *book,UIImage *image) {
    if(!image) return;
    NSString *key=BookID(book);
    if(!savedEdition(key)) return;
    dispatch_async(coverQueue(),^{ @autoreleasepool {
        [Store saveCover:UIImageJPEGRepresentation(image,.88) key:key];
    }});
}
@interface MPCoverRequest : MPTask
@property(strong) MPTask *transfer;
@end
@implementation MPCoverRequest
- (void)cancel { [super cancel]; [_transfer cancel]; }
@end
void Cover(UIImageView *view,NSDictionary *book) {
    MPTask *previous=objc_getAssociatedObject(view,&requestKey);
    [previous cancel]; view.image=nil;
    if(!book) return;
    NSString *url=MPText(book[@"coverURL"]),*key=BookID(book);
    BOOL saved=savedEdition(key);
    if(!covers) {covers=[MPTrackedCache new]; covers.countLimit=128;covers.totalCostLimit=8*1024*1024;}
    NSString *cacheKey=saved?key:url;
    view.image=[covers objectForKey:cacheKey];
    if(view.image) return;
    NSUInteger generation=coverGeneration;
    __weak UIImageView *weak=view;
    MPCoverRequest *ticket=[MPCoverRequest new];
    objc_setAssociatedObject(view,&requestKey,ticket,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    void (^present)(UIImage *)=^(UIImage *image){
        if(!image||ticket.cancelled) return;
        if(generation==coverGeneration) [covers setObject:image forKey:cacheKey cost:(NSUInteger)(image.size.width*image.size.height*4)];
        if(weak&&objc_getAssociatedObject(weak,&requestKey)==ticket) weak.image=image;
    };
    dispatch_block_t online=^{
        if(ticket.cancelled||![url hasPrefix:@"https://"]) return;
        UIImage *cached=[covers objectForKey:url];
        if(cached) { if(saved) PinCover(book,cached); present(cached); return; }
        ticket.transfer=[Dex.http get:url priority:3 jsonBody:nil reply:^(id response,NSInteger e){
            ticket.transfer=nil;
            if(e||ticket.cancelled) return;
            Decode(response[@"bytes"],224,334,NO,YES,^(UIImage *image){
                if(saved&&image) PinCover(book,image);
                present(image);
            });
        }];
    };
    if(!saved) { online(); return; }
    dispatch_async(coverQueue(),^{ @autoreleasepool {
        NSData *bytes=[Store coverForKey:key];
        if(ticket.cancelled) return;
        if(!bytes) { dispatch_async(dispatch_get_main_queue(),online); return; }
        Decode(bytes,224,334,NO,YES,^(UIImage *image){
            if(image) present(image); else online();
        });
    }});
}

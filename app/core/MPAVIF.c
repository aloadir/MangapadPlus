#include "MPAVIF.h"
#include <avif/avif.h>
#include <math.h>
#include <pthread.h>
#include <stdlib.h>

// File thumbnails can arrive outside the reader's serial queue.
static pthread_mutex_t lock=PTHREAD_MUTEX_INITIALIZER;
uint8_t *MPAVIFDecode(const void *data,size_t length,double width,double height,
                      int zoom,int cover,uint32_t *outW,uint32_t *outH,const char **status) {
    *outW=*outH=0;
    *status="invalid input";
    if(!data||length<16||length>24u*1024*1024||!(width>0)) return NULL;
    pthread_mutex_lock(&lock);
    uint8_t *pixels=NULL;
    avifDecoder *d=avifDecoderCreate();
    avifResult rc=AVIF_RESULT_OUT_OF_MEMORY;
    if(!d) goto done;
    d->maxThreads=1;
    d->ignoreExif=d->ignoreXMP=AVIF_TRUE;
    d->imageDimensionLimit=16384;
    d->imageSizeLimit=6000000;
    d->imageCountLimit=1;
    rc=avifDecoderSetSource(d,AVIF_DECODER_SOURCE_PRIMARY_ITEM);
    if(rc!=AVIF_RESULT_OK) goto done;
    rc=avifDecoderSetIOMemory(d,data,length);
    if(rc!=AVIF_RESULT_OK) goto done;
    rc=avifDecoderParse(d);
    if(rc!=AVIF_RESULT_OK) goto done;
    avifImage *image=d->image;
    double w=image->width,h=image->height;
    // Reduce the accepted area for high bit depth and separate alpha planes.
    if(!w||!h||w*h*(image->depth>8?2:1)*(d->alphaPresent?1.5:1)>6000000) {
        *status="AVIF pixel limit"; goto cleanup;
    }
    double scale=zoom?2048./fmax(w,h):width/w;
    if(!zoom&&height>0) scale=fmin(scale,height/h);
    scale=fmin(1.,fmin(scale,sqrt((cover?160000.:3000000.)/(w*h))));
    uint32_t x=(uint32_t)fmax(1.,w*scale),y=(uint32_t)fmax(1.,h*scale);
    rc=avifDecoderNextImage(d);
    if(rc!=AVIF_RESULT_OK) goto done;
    if(image->width!=x||image->height!=y) {
        rc=avifImageScale(image,x,y,&d->diag);
        if(rc!=AVIF_RESULT_OK) goto done;
    }
    avifRGBImage rgb;
    avifRGBImageSetDefaults(&rgb,image);
    rgb.depth=8; rgb.format=AVIF_RGB_FORMAT_BGRA; rgb.alphaPremultiplied=AVIF_TRUE;
    rgb.rowBytes=x*4;
    rgb.pixels=malloc((size_t)y*rgb.rowBytes);
    if(!rgb.pixels) { rc=AVIF_RESULT_OUT_OF_MEMORY; goto done; }
    rc=avifImageYUVToRGB(image,&rgb);
    if(rc!=AVIF_RESULT_OK) { free(rgb.pixels); goto done; }
    *outW=x; *outH=y; pixels=rgb.pixels;
done:
    *status=avifResultToString(rc);
cleanup:
    if(d) avifDecoderDestroy(d);
    pthread_mutex_unlock(&lock);
    return pixels;
}

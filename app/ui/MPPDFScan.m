#import "MPPDF.h"
#import "../core/MPPDFRules.h"
#import <CoreGraphics/CoreGraphics.h>

typedef struct {
    MPScan rules;
    CGPDFStreamRef stream;
    int width,height,channels;
} ScanInfo;

static void rejectOp(CGPDFScannerRef scanner,void *ctx) { ((ScanInfo *)ctx)->rules.invalid=1; }
#define SIMPLE(fn,op) static void fn(CGPDFScannerRef scanner,void *ctx) { MPDrawOp(&((ScanInfo *)ctx)->rules,op,NULL); }
SIMPLE(pushState,"q")
SIMPLE(popState,"Q")
SIMPLE(beginText,"BT")
SIMPLE(endText,"ET")
SIMPLE(showText,"Tj")
static void renderMode(CGPDFScannerRef scanner,void *ctx) {
    CGPDFInteger mode;
    if(!CGPDFScannerPopInteger(scanner,&mode)) { rejectOp(scanner,ctx); return; }
    double value=mode;
    MPDrawOp(&((ScanInfo *)ctx)->rules,"Tr",&value);
}
static void transformOp(CGPDFScannerRef scanner,void *ctx) {
    double m[6];
    for(int i=5;i>=0;i--) {
        CGPDFReal number;
        if(!CGPDFScannerPopNumber(scanner,&number)) { rejectOp(scanner,ctx); return; }
        m[i]=number;
    }
    MPDrawOp(&((ScanInfo *)ctx)->rules,"cm",m);
}
static BOOL named(CGPDFDictionaryRef d,const char *key,const char *value) {
    const char *name=NULL;
    return CGPDFDictionaryGetName(d,key,&name)&&name&&!strcmp(name,value);
}
static void drawObject(CGPDFScannerRef scanner,void *ctx) {
    ScanInfo *info=ctx;
    if(info->rules.invalid) return;
    const char *name=NULL;
    if(!CGPDFScannerPopName(scanner,&name)||!name) { rejectOp(scanner,ctx); return; }
    CGPDFObjectRef obj=CGPDFContentStreamGetResource(CGPDFScannerGetContentStream(scanner),"XObject",name);
    CGPDFStreamRef stream=NULL;
    if(!obj||!CGPDFObjectGetValue(obj,kCGPDFObjectTypeStream,&stream)||!stream) { rejectOp(scanner,ctx); return; }
    CGPDFDictionaryRef d=CGPDFStreamGetDictionary(stream);
    CGPDFInteger w=0,h=0,bits=0,length=0;
    if(!d||!named(d,"Subtype","Image")||!named(d,"Filter","DCTDecode")||
       !CGPDFDictionaryGetInteger(d,"Length",&length)||length<1||length>24*1024*1024||
       !CGPDFDictionaryGetInteger(d,"Width",&w)||!CGPDFDictionaryGetInteger(d,"Height",&h)||
       !CGPDFDictionaryGetInteger(d,"BitsPerComponent",&bits)) { rejectOp(scanner,ctx); return; }
    const char *unsafe[]={"Mask","SMask","SMaskInData","ImageMask","Decode","DecodeParms","BM","Matte","OC","Alternates","F","TR","OPI",NULL};
    for(int i=0;unsafe[i];i++) if(CGPDFDictionaryGetObject(d,unsafe[i],NULL)) { rejectOp(scanner,ctx); return; }
    int channels=named(d,"ColorSpace","DeviceRGB")?3:named(d,"ColorSpace","DeviceGray")?1:0;
    MPDrawJPEG(&info->rules,w,h,channels,bits,1);
    info->stream=stream; info->width=w; info->height=h; info->channels=channels;
}
UIImage *MPScanPage(CGPDFPageRef page,CGRect box,int limit) {
    CGPDFDictionaryRef dict=CGPDFPageGetDictionary(page);
    if(!dict||CGPDFPageGetRotationAngle(page)||CGPDFDictionaryGetObject(dict,"Group",NULL)||
       CGPDFDictionaryGetObject(dict,"Annots",NULL)||CGPDFDictionaryGetObject(dict,"UserUnit",NULL)) return nil;
    CGPDFContentStreamRef content=CGPDFContentStreamCreateWithPage(page);
    if(!content) return nil;
    CGPDFOperatorTableRef ops=CGPDFOperatorTableCreate();
    if(!ops) { CGPDFContentStreamRelease(content); return nil; }
    // Any paint, clip, blend, optional content or inline image forces full drawing.
    const char *unsafe[]={"gs","W","W*","S","s","f","F","f*","B","B*","b","b*","sh","BI","ID","EI","BDC","BMC","EMC","BX","EX",NULL};
    for(int i=0;unsafe[i];i++) CGPDFOperatorTableSetCallback(ops,unsafe[i],rejectOp);
    CGPDFOperatorTableSetCallback(ops,"q",pushState);
    CGPDFOperatorTableSetCallback(ops,"Q",popState);
    CGPDFOperatorTableSetCallback(ops,"cm",transformOp);
    CGPDFOperatorTableSetCallback(ops,"Do",drawObject);
    CGPDFOperatorTableSetCallback(ops,"BT",beginText);
    CGPDFOperatorTableSetCallback(ops,"ET",endText);
    CGPDFOperatorTableSetCallback(ops,"Tr",renderMode);
    const char *textOps[]={"Tj","TJ","'","\""};
    for(int i=0;i<4;i++) CGPDFOperatorTableSetCallback(ops,textOps[i],showText);
    ScanInfo info={0};
    MPBeginScan(&info.rules,box.origin.x,box.origin.y,box.size.width,box.size.height,0);
    CGPDFScannerRef scanner=CGPDFScannerCreate(content,ops,&info);
    UIImage *image=nil;
    if(scanner&&CGPDFScannerScan(scanner)&&MPDirect(&info.rules)&&info.stream) {
        CGPDFDataFormat format=CGPDFDataFormatRaw;
        NSData *data=CFBridgingRelease(CGPDFStreamCopyData(info.stream,&format));
        if(format==CGPDFDataFormatJPEGEncoded&&data.length)
            image=MPPDFImage(data,info.width,info.height,info.channels,limit);
    }
    if(scanner) CGPDFScannerRelease(scanner);
    CGPDFOperatorTableRelease(ops); CGPDFContentStreamRelease(content);
    return image;
}

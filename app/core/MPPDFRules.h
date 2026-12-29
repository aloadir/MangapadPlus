#pragma once
#include <math.h>
#include <string.h>

// Shared by the Core Graphics scanner and the qpdf fixture adapter.
typedef struct { double sx,sy,x,y; int invisible; } MPGraphics;
typedef struct {
    double x,y,w,h;
    MPGraphics g,stack[32];
    int depth,images,invalid,text;
} MPScan;

static inline int MPPDFSize(double width,double height,int angle,double fitW,double fitH,int *w,int *h) {
    if(!isfinite(width)||!isfinite(height)||width<1||height<1||width>1000000||height>1000000||
       angle%90||!isfinite(fitW)||!isfinite(fitH)||fitW<1||fitH<0) return 0;
    if(angle%180) { double t=width; width=height; height=t; }
    double scale=fitW/width;
    if(fitH>0) scale=fmin(scale,fitH/height);
    scale=fmin(scale,32768./fmax(width,height));
    scale=fmin(scale,sqrt(9000000./(width*height)));
    *w=(int)fmax(1.,floor(width*scale+.00001));
    *h=(int)fmax(1.,floor(height*scale+.00001));
    return 1;
}
// Only strip contiguous, uniform paper from the outside. Inspect every
// pixel, including isolated marks near the edge, and leave a safety margin.
static inline void MPTrimPaper(const unsigned char *rgbx,int w,int h,int stride,int out[4]) {
    out[0]=out[1]=0; out[2]=w; out[3]=h;
    if(!rgbx||w<32||h<32||stride<w*4) return;
    int left=w,right=-1,top=h,bottom=-1;
    for(int y=0;y<h;y++) {
        const unsigned char *p=rgbx+y*stride;
        for(int x=0;x<w;x++,p+=4) {
            if(p[0]>=250&&p[1]>=250&&p[2]>=250) continue;
            if(x<left) left=x;
            if(x>right) right=x;
            if(y<top) top=y;
            bottom=y;
        }
    }
    if(right<0||right-left<w/3||bottom-top<h/3) return;
    int pad=3+(w<h?w:h)/200;
    int l=left>pad?left-pad:0,t=top>pad?top-pad:0;
    int r=w-1-right>pad?w-1-right-pad:0,b=h-1-bottom>pad?h-1-bottom-pad:0;
    if(l>w/4) l=w/4;
    if(r>w/4) r=w/4;
    if(t>h/4) t=h/4;
    if(b>h/4) b=h/4;
    out[0]=l; out[1]=t; out[2]=w-l-r; out[3]=h-t-b;
}
static inline double MPFitZoom(int mode,double vw,double vh,double w,double h) {
    if(mode<2||w<=0||h<=0) return 1;
    double scale=mode==2?vw/w:fmax(vw/w,vh/h);
    return fmax(1,fmin(4,scale));
}
// Zero follows the selected fit. Manual 1x must override fit-width too.
static inline double MPDocumentScale(double manual,double fit) {
    return isfinite(manual)&&manual>=1?fmin(4,manual):fit;
}
static inline int MPPDFNeedsHires(int active,double scale) {
    return active&&scale>1.2;
}
// Use the same normalized paper edges for both resolutions.
static inline void MPScaleCrop(int w,int h,double x,double y,double width,double height,int out[4]) {
    out[0]=(int)fmax(0,fmin(w-1,round(x*w)));
    out[1]=(int)fmax(0,fmin(h-1,round(y*h)));
    out[2]=(int)fmax(1,fmin(w,round((x+width)*w))-out[0]);
    out[3]=(int)fmax(1,fmin(h,round((y+height)*h))-out[1]);
}
static inline double MPBaseDensity(double width,double height,int trim) {
    if(height<=0||width<=0) return 1;
    return fmax(1,fmin(trim?1.5:1.25,sqrt(1800000./(width*height))));
}
static inline void MPBeginScan(MPScan *s,double x,double y,double w,double h,int rotation) {
    memset(s,0,sizeof(*s)); s->x=x; s->y=y; s->w=w; s->h=h;
    s->g.sx=s->g.sy=1;
    s->invalid=rotation||!(w>0&&h>0)||!isfinite(x+y+w+h);
}
static inline void MPDrawOp(MPScan *s,const char *op,const double *v) {
    if(s->invalid) return;
    if(!strcmp(op,"q")) {
        if(s->depth>=32||s->text) s->invalid=1;
        else s->stack[s->depth++]=s->g;
    } else if(!strcmp(op,"Q")) {
        if(s->depth<1||s->text) s->invalid=1;
        else s->g=s->stack[--s->depth];
    } else if(!strcmp(op,"cm")) {
        if(!v||s->text||v[1]||v[2]||!(v[0]>0&&v[3]>0)) { s->invalid=1; return; }
        s->g.x+=v[4]*s->g.sx; s->g.y+=v[5]*s->g.sy;
        s->g.sx*=v[0]; s->g.sy*=v[3];
        if(!isfinite(s->g.x+s->g.y+s->g.sx+s->g.sy)) s->invalid=1;
    } else if(!strcmp(op,"BT")) { if(s->text) s->invalid=1; s->text=1; }
    else if(!strcmp(op,"ET")) { if(!s->text) s->invalid=1; s->text=0; }
    else if(!strcmp(op,"Tr")) { if(!v||*v!=3) s->invalid=1; else s->g.invisible=1; }
    else if(!strcmp(op,"Tj")||!strcmp(op,"TJ")||!strcmp(op,"'")||!strcmp(op,"\"")) {
        if(!s->text||!s->g.invisible) s->invalid=1;
    } else s->invalid=1;
}
static inline void MPDrawJPEG(MPScan *s,double iw,double ih,int channels,int bits,int plain) {
    MPGraphics g=s->g;
    if(++s->images!=1||s->text||!plain||bits!=8||(channels!=1&&channels!=3)||
       !(iw>0&&ih>0&&iw<=100000&&ih<=100000)||
       fabs(iw*s->h/(ih*s->w)-1)>.03||
       fabs(g.x-s->x)>.02*s->w||fabs(g.y-s->y)>.02*s->h||
       fabs(g.x+g.sx-s->x-s->w)>.02*s->w||fabs(g.y+g.sy-s->y-s->h)>.02*s->h||
       g.sx>1.03*s->w||g.sy>1.03*s->h||g.sx<.98*s->w||g.sy<.98*s->h) s->invalid=1;
}
static inline int MPDirect(const MPScan *s) {
    return !s->invalid&&s->images==1&&!s->depth&&!s->text;
}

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
// Top-left viewport to bottom-left bitmap, padded for panning.
static inline int MPDetailRect(double x,double y,double w,double h,double vx,double vy,double vw,double vh,double out[8]) {
    if(!isfinite(x+y+w+h+vx+vy+vw+vh)||w<1||h<1||vw<1||vh<1||
       x>=vx+vw||y>=vy+vh||x+w<=vx||y+h<=vy) return 0;
    double left=floor(fmax(x,vx-64)),top=floor(fmax(y,vy-64));
    double right=ceil(fmin(x+w,vx+vw+64)),bottom=ceil(fmin(y+h,vy+vh+64));
    if(right-left>2048||bottom-top>2048||right<=left||bottom<=top) return 0;
    out[0]=left; out[1]=top; out[2]=right-left; out[3]=bottom-top;
    out[4]=x-left; out[5]=bottom-(y+h); out[6]=w; out[7]=h;
    return 1;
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

#pragma once
#include <math.h>
// Edge bits follow image coordinates, independent of reading order.
enum { MPLeft=0, MPRight=1, MPTop=2, MPBottom=3 };
static inline int MPWhiteEdge(const unsigned char *samples) {
    int light=0;
    for(int i=0;i<64;i++) light+=samples[i]>=128;
    return light>32;
}
static inline int MPWhiteMargin(int mode,int mask,int side) {
    return mode==1 || (mode==2 && ((mask>>side)&1));
}
// The end card is a real slot after the last numbered page.
static inline int MPSlot(int page, int count, int rtl) {
    return rtl ? count-page : page;
}
static inline int MPNearest(double x, double width, int count, int rtl) {
    int n=(int)floor(x/width+.5);
    return MPSlot(n<0?0:n>count?count:n,count,rtl);
}
static inline double MPHeight(double width,double ratio) {
    return ceil(fmin(768,width)/(ratio>0?ratio:0.7));
}
static inline int MPAt(double y,const double *tops,int count) {
    int low=0,high=count;
    while(low<high) {
        int mid=(low+high+1)/2;
        if(tops[mid]<=y) low=mid; else high=mid-1;
    }
    return low;
}
static inline int MPZone(double x,double width) {
    return x<width*.24?-1:x>width*.76?1:0;
}
static inline int MPResume(int saved,int count,int read) {
    return read||saved<0||saved>=count?0:saved;
}

// All page and spread indices are in reading order. The final sentinel
// maps the end card, so it cannot accidentally become part of a pair.
static inline int MPSpreads(int n,const double *ratio,int two,int shift,int *first,int *slot) {
    int s=0;
    for(int i=0;i<n;s++) {
        first[s]=i;
        int pair=two && (i!=0||shift) && i+1<n && ratio[i]<=1.05 && ratio[i+1]<=1.05;
        slot[i++]=s;
        if(pair) slot[i++]=s;
    }
    first[s]=n; slot[n]=s;
    return s;
}
// Fit inside one half of the viewport and keep the spine at the center.
static inline void MPFitHalf(double w,double h,double iw,double ih,int left,double rect[4]) {
    double scale=fmin(w/iw,h/ih);
    rect[2]=fmax(1,round(iw*scale));
    rect[3]=fmax(1,round(ih*scale));
    rect[0]=left?w-rect[2]:0;
    rect[1]=round((h-rect[3])/2);
}
static inline int MPLeftHalf(int second,int rtl) {
    return second==rtl;
}

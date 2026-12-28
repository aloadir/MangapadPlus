#pragma once
#include <math.h>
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

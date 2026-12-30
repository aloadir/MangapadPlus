#include "MPAVIF.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc,char **argv) {
    assert(argc==2);
    FILE *f=fopen(argv[1],"rb"); assert(f);
    fseek(f,0,SEEK_END);
    size_t n=ftell(f); rewind(f);
    unsigned char *bytes=malloc(n); assert(bytes&&fread(bytes,1,n,f)==n);
    fclose(f);
    const char *message;
    uint32_t w,h;
    unsigned char *p=MPAVIFDecode(bytes,n,384,512,0,0,&w,&h,&message);
    if(!p) fprintf(stderr,"AVIF decode failed: %s\n",message);
    assert(p&&w==384&&h==512&&p[3]==255);
    assert(p[2]>200&&p[0]<40&&p[1]<40);
    free(p);
    p=MPAVIFDecode(bytes,n,768,1024,0,1,&w,&h,&message);
    assert(p&&w*h<=160000); free(p);
    p=MPAVIFDecode(bytes,n,384,512,1,0,&w,&h,&message);
    assert(p&&w==768&&h==1024); free(p);
    assert(!MPAVIFDecode(bytes,24,384,512,0,0,&w,&h,&message)&&!w&&!h);
    free(bytes);
    puts("AVIF page, cover, zoom, BGRA and truncated input passed");
}

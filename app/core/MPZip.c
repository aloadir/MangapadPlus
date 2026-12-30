#define _FILE_OFFSET_BITS 64
#define _POSIX_C_SOURCE 200809L
#include "MPZip.h"
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <zlib.h>

typedef unsigned char Byte8;
typedef struct {
    char *name;
    uint64_t pos, packed, size;
    unsigned crc, method;
} Entry;
struct MPZip { FILE *f; Entry *entries; size_t count; uint64_t end; };
static unsigned u16(const Byte8 *p) { return p[0] | p[1]<<8; }
static uint32_t u32(const Byte8 *p) { return u16(p) | (uint32_t)u16(p+2)<<16; }
static uint64_t u64(const Byte8 *p) { return u32(p) | (uint64_t)u32(p+4)<<32; }
static int at(FILE *f,uint64_t pos,void *out,size_t n) {
    return pos<=INT64_MAX && !fseeko(f,(off_t)pos,SEEK_SET) && fread(out,1,n,f)==n;
}
static int image(const char *name) {
    const char *p=strrchr(name,'/');
    p=p?p+1:name;
    if (*p=='.'||strstr(name,"__MACOSX/")||strstr(name,"../")) return 0;
    const char *ext=strrchr(p,'.');
    const char *types[]={"jpg","jpeg","jfif","png","gif","webp","avif","bmp","tif","tiff",NULL};
    for (int i=0;ext&&types[i];i++) if (!strcasecmp(ext+1,types[i])) return 1;
    return 0;
}
void mp_close(MPZip *z) {
    if (!z) return;
    if (z->f) fclose(z->f);
    for(size_t i=0;i<z->count;i++) free(z->entries[i].name);
    free(z->entries); free(z);
}
size_t mp_count(MPZip *z) { return z?z->count:0; }
const char *mp_name(MPZip *z,size_t i) { return i<mp_count(z)?z->entries[i].name:NULL; }

static int extended(Entry *e,const Byte8 *p,size_t n) {
    if(e->size!=UINT32_MAX && e->packed!=UINT32_MAX && e->pos!=UINT32_MAX) return 1;
    while(n>=4) {
        unsigned tag=u16(p), len=u16(p+2);
        if(len>n-4) return 0;
        p+=4;
        if(tag==1) {
            uint64_t *fields[]={&e->size,&e->packed,&e->pos};
            for(int i=0;i<3;i++) if(*fields[i]==UINT32_MAX) {
                if(len<8) return 0;
                *fields[i]=u64(p); len-=8; p+=8;
            }
            return 1;
        }
        p+=len; n-=4+len;
    }
    return 0;
}

MPZip *mp_open(const char *path) {
    MPZip *z=calloc(1,sizeof(*z));
    Byte8 *tail=NULL, *buf=NULL, h[56];
    if(!z) return NULL;
    FILE *f=z->f=fopen(path,"rb");
    if(!f||fseeko(f,0,SEEK_END)) goto bad;
    off_t size=ftello(f);
    if(size<22) goto bad;
    int n=size>65557?65557:(int)size;
    tail=malloc(n);
    if(!tail||!at(f,size-n,tail,n)) goto bad;
    int i=n-22;
    while(i>=0 && (u32(tail+i)!=0x06054b50 || i+22+u16(tail+i+20)!=(unsigned)n)) i--;
    if(i<0) goto bad;
    Byte8 *p=tail+i;
    if(u32(p+4)||u16(p+8)!=u16(p+10)) goto bad;
    uint64_t count=u16(p+10), bytes=u32(p+12), offset=u32(p+16), end=size-n+i;
    if((end>=20&&at(f,end-20,h,4)&&u32(h)==0x07064b50)||count==65535||bytes==UINT32_MAX||offset==UINT32_MAX) {
        if(end<76||!at(f,end-20,h,20)||u32(h)!=0x07064b50||u32(h+4)||u32(h+16)!=1) goto bad;
        uint64_t record=u64(h+8);
        if(record>end-76 || !at(f,record,h,56)||u32(h)!=0x06064b50) record=end-76;
        if(!at(f,record,h,56)||u32(h)!=0x06064b50||u64(h+4)!=end-record-32||
           u64(h+16)||u64(h+24)!=u64(h+32)) goto bad;
        count=u64(h+32); bytes=u64(h+40); offset=u64(h+48); end=record;
    }
    if(bytes>end||offset>end-bytes||count>100000||count>bytes/46) goto bad;
    uint64_t pos=z->end=end-bytes, base=pos-offset;
    z->entries=calloc(count,sizeof(Entry));
    if(!z->entries) goto bad;
    size_t names=0;
    for(uint64_t j=0;j<count;j++) {
        if(end-pos<46||!at(f,pos,h,46)||u32(h)!=0x02014b50||u16(h+34)||(u16(h+8)&1)) goto bad;
        unsigned len=u16(h+28), extra=u16(h+30), span=46+len+extra+u16(h+32);
        if(!len||span>end-pos) goto bad;
        buf=malloc(len+extra+1);
        if(!buf||!at(f,pos+46,buf,len+extra)||memchr(buf,0,len)) goto bad;
        Entry e={NULL,u32(h+42),u32(h+20),u32(h+24),u32(h+16),u16(h+10)};
        if(!extended(&e,buf+len,extra)||e.pos>=offset) goto bad;
        buf[len]=0;
        if(image((char *)buf)) {
            if(!e.size||e.size>100*1024*1024||e.packed>101*1024*1024||
               (e.method!=0&&e.method!=8)||(names+=len)>8*1024*1024) goto bad;
            e.name=strdup((char *)buf);
            if(!e.name) goto bad;
            e.pos+=base;
            z->entries[z->count++]=e;
        }
        free(buf); buf=NULL; pos+=span;
    }
    if(pos!=end||!z->count) goto bad;
    free(tail); return z;
bad:
    free(tail); free(buf); mp_close(z); return NULL;
}

void *mp_read(MPZip *z,size_t i,size_t *length) {
    if(!length||i>=mp_count(z)) return NULL;
    *length=0;
    Entry e=z->entries[i];
    Byte8 h[30], chunk[16384];
    if(!at(z->f,e.pos,h,30)||u32(h)!=0x04034b50||(u16(h+6)&1)||
       u16(h+8)!=e.method||u16(h+26)!=strlen(e.name)) return NULL;
    uint64_t pos=e.pos+30+u16(h+26)+u16(h+28);
    if(pos>z->end||e.packed>z->end-pos) return NULL;
    for(size_t off=0;off<strlen(e.name);) {
        size_t k=strlen(e.name)-off;
        if(k>sizeof(chunk)) k=sizeof(chunk);
        if(!at(z->f,e.pos+30+off,chunk,k)||memcmp(chunk,e.name+off,k)) return NULL;
        off+=k;
    }
    Byte8 *out=malloc(e.size+1);
    if(!out) return NULL;
    int ok=0;
    if(!e.method) ok=e.size==e.packed && at(z->f,pos,out,e.size);
    else {
        z_stream s={0};
        s.next_out=out; s.avail_out=e.size+1;
        if(inflateInit2(&s,-MAX_WBITS)==Z_OK) {
            int rc=Z_OK;
            while(rc==Z_OK && s.total_in<e.packed && s.avail_out) {
                size_t k=e.packed-s.total_in;
                if(k>sizeof(chunk)) k=sizeof(chunk);
                if(!at(z->f,pos+s.total_in,chunk,k)) break;
                s.next_in=chunk; s.avail_in=k;
                rc=inflate(&s,Z_NO_FLUSH);
            }
            ok=rc==Z_STREAM_END && s.total_out==e.size && s.total_in==e.packed;
            inflateEnd(&s);
        }
    }
    if(!ok||crc32(0,out,e.size)!=e.crc) { free(out); return NULL; }
    *length=e.size; return out;
}

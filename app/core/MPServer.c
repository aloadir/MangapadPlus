#define _FILE_OFFSET_BITS 64
#include "MPServer.h"
#include "MPZip.h"
#include <arpa/inet.h>
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/socket.h>
#include <sys/stat.h>
#ifdef __APPLE__
#include <sys/param.h>
#include <sys/mount.h>
#else
#include <sys/statvfs.h>
#endif
#include <sys/time.h>
#include <unistd.h>

#define CLIENTS 32
#define BLOCK 65536
#define RESERVE (30ULL*1024*1024)
typedef unsigned long long Bytes;
typedef struct { MPServer *s; int fd; } Client;
struct MPServer {
    char root[PATH_MAX],ip[INET_ADDRSTRLEN],name[256],*html;
    char *report;
    MPUploadEvent event;
    int listener,wake[2],port,pt,stopping;
    pthread_t thread;
    pthread_mutex_t lock,files;
    pthread_cond_t idle;
    Client clients[CLIENTS];
    Bytes done,total;
};
Bytes mp_space(MPServer *s) {
#ifdef __APPLE__
    struct statfs v;
    return statfs(s->root,&v)?0:(Bytes)v.f_bavail*v.f_bsize;
#else
    struct statvfs v;
    return statvfs(s->root,&v)?0:(Bytes)v.f_bavail*v.f_frsize;
#endif
}
void mp_status(MPServer *s,char name[256],Bytes *done,Bytes *total) {
    pthread_mutex_lock(&s->lock);
    strcpy(name,s->name); *done=s->done; *total=s->total;
    pthread_mutex_unlock(&s->lock);
}
static void sendAll(int fd,const char *p,size_t n) {
    while(n) {
#ifdef SO_NOSIGPIPE
        ssize_t sent=send(fd,p,n,0);
#else
        ssize_t sent=send(fd,p,n,MSG_NOSIGNAL);
#endif
        if(sent<=0) break;
        p+=sent; n-=sent;
    }
}
static void reply(Client *c,int code,const char *body,int html) {
    char h[512],err[256];
    if(!body) {
        const char *en="Invalid name or empty file",*pt="Nome inválido ou arquivo vazio";
        switch(code) {
            case 403: en="Access denied"; pt="Acesso negado"; break;
            case 404: en="Not found"; pt="Não encontrado"; break;
            case 409: en="Already exists"; pt="Já existe"; break;
            case 415: en="Unsupported type"; pt="Formato incompatível"; break;
            case 422: en="Damaged or empty book"; pt="Livro danificado ou vazio"; break;
            case 503: en="Transfer busy"; pt="Transferência em andamento"; break;
            case 507: en="Insufficient space"; pt="Espaço insuficiente"; break;
        }
        snprintf(err,sizeof err,"{\"error\":%d,\"message\":\"%s\"}",code,c->s->pt?pt:en);
        body=err;
    }
    snprintf(h,sizeof h,"HTTP/1.1 %d %s\r\nConnection: close\r\nContent-Type: %s\r\nContent-Length: %zu\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nContent-Security-Policy: default-src 'none'; connect-src 'self'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; frame-ancestors 'none'\r\n\r\n",
             code,code==200?"OK":"Error",html==2?"text/plain; charset=utf-8\r\nContent-Disposition: attachment; filename=MangaPad-report.txt":html?"text/html; charset=utf-8":"application/json; charset=utf-8",strlen(body));
    sendAll(c->fd,h,strlen(h)); sendAll(c->fd,body,strlen(body));
}
static int number(const char *p,Bytes *out) {
    if(!p||!*p||strspn(p,"0123456789")!=strlen(p)) return 0;
    errno=0; *out=strtoull(p,NULL,10);
    return !errno&&*out<=INT64_MAX;
}
static int hostOK(MPServer *s,char *host) {
    char *port=strchr(host,':');
    Bytes n;
    if(port) { *port++=0; if(!number(port,&n)||n!=(Bytes)s->port) return 0; }
    size_t len=strlen(host);
    return !strcmp(host,s->ip)||!strcasecmp(host,"localhost")||
        (len>6&&!strcasecmp(host+len-6,".local")&&strspn(host,"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-.")==len);
}
static int decode(char *p) {
    char *out=p;
    while(*p) {
        int ch=(unsigned char)*p++;
        if(ch=='%') {
            if(!isxdigit((unsigned char)p[0])||!isxdigit((unsigned char)p[1])) return 0;
            char hex[]={p[0],p[1],0}; ch=strtol(hex,NULL,16); p+=2;
        } else if(ch=='+') ch=' ';
        if(ch<32||ch==127||ch=='\\') return 0;
        *out++=ch;
    }
    *out=0; return 1;
}
static int supported(const char *name) {
    const char *ext=strrchr(name,'.');
    const char *types[]={"pdf","zip","cbz","jpg","jpeg","jfif","png","gif","webp","avif","bmp","tif","tiff",NULL};
    for(int i=0;ext&&types[i];i++) if(!strcasecmp(ext+1,types[i])) return 1;
    return 0;
}
static int valid(const char *name) {
    return *name&&*name!='.'&&!strpbrk(name,"/\\")&&strlen(name)<256;
}
static int join(char *dest,const char *parent,const char *name) {
    return valid(name)&&snprintf(dest,PATH_MAX,"%s/%s",parent,name)<PATH_MAX;
}
// Resolve each existing component independently, including the root. Never follow links.
static int resolve(MPServer *s,char *path,char *dest,struct stat *st) {
    char actual[PATH_MAX];
    strcpy(dest,s->root);
    for(;;) {
        if(lstat(dest,st)) return errno==ENOENT?404:403;
        if(S_ISLNK(st->st_mode)||!realpath(dest,actual)) return 403;
        size_t rootLen=strlen(s->root);
        if(strncmp(actual,s->root,rootLen)||(actual[rootLen]&&actual[rootLen]!='/')) return 403;
        strcpy(dest,actual);
        if(!path||!*path) return S_ISDIR(st->st_mode)||S_ISREG(st->st_mode)?0:403;
        char *piece=strsep(&path,"/");
        if(!S_ISDIR(st->st_mode)||!join(dest,actual,piece)) return 403;
    }
}
static int exists(const char *dest) {
    struct stat st;
    if(lstat(dest,&st)) return errno==ENOENT?0:403;
    return S_ISLNK(st.st_mode)?403:409;
}
static int listing(Client *c,const char *path,char **result) {
    DIR *dir=opendir(path);
    if(!dir) return 403;
    size_t cap=4096,len=0;
    char *buf=malloc(cap);
    int error=0;
    if(!buf) { closedir(dir); return 503; }
    len=snprintf(buf,cap,"{\"free\":%llu,\"entries\":[",mp_space(c->s));
    struct dirent *entry;
    int first=1;
    while((entry=readdir(dir))) {
        char file[PATH_MAX],escaped[512],*p=escaped;
        const char *name=entry->d_name;
        struct stat st;
        if(!join(file,path,name)||lstat(file,&st)||
           !(S_ISDIR(st.st_mode)||(S_ISREG(st.st_mode)&&supported(name)))) continue;
        for(;*name;name++) {
            if(*name=='"'||*name=='\\') *p++='\\';
            *p++=(unsigned char)*name<32?' ':*name;
        }
        *p=0;
        if(len+640>cap) {
            char *more=cap>=4*1024*1024?NULL:realloc(buf,cap*2);
            if(!more) { error=503; break; }
            buf=more; cap*=2;
        }
        len+=snprintf(buf+len,cap-len,"%s{\"name\":\"%s\",\"dir\":%s,\"size\":%llu}",
                      first?"":",",escaped,S_ISDIR(st.st_mode)?"true":"false",(Bytes)st.st_size);
        first=0;
    }
    closedir(dir);
    if(error) free(buf);
    else { strcpy(buf+len,"]}"); *result=buf; }
    return error;
}
static int erase(const char *path,int depth,int apply) {
    struct stat st;
    if(depth>48||lstat(path,&st)) return 403;
    if(S_ISREG(st.st_mode)) return !supported(path)||(apply&&unlink(path))?403:0;
    if(!S_ISDIR(st.st_mode)) return 403;
    DIR *dir=opendir(path);
    if(!dir) return 403;
    int error=0;
    struct dirent *e;
    while(!error&&(e=readdir(dir))) {
        if(!strcmp(e->d_name,".")||!strcmp(e->d_name,"..")) continue;
        char child[PATH_MAX];
        if(!join(child,path,e->d_name)) error=403;
        else error=erase(child,depth+1,apply);
    }
    closedir(dir);
    return error||(apply&&rmdir(path))?403:0;
}
typedef struct {
    char *path,*name,*mode,*size,*body;
    size_t buffered;
    Bytes remaining;
} Request;
static int receiveFile(Client *c,Request *q,const char *dest,int replace) {
    MPServer *s=c->s;
    char temp[PATH_MAX];
    if(snprintf(temp,sizeof temp,"%s/.mp-upload-XXXXXX",s->root)>=PATH_MAX) return 400;
    int fd=mkstemp(temp);
    if(fd<0) return 507;
    pthread_mutex_lock(&s->lock);
    strcpy(s->name,q->name); s->total=q->remaining; s->done=0;
    pthread_mutex_unlock(&s->lock);
    int error=0;
    char *buf=malloc(BLOCK);
    if(!buf) error=503;
    while(!error&&q->remaining) {
        size_t want=q->remaining>BLOCK?BLOCK:(size_t)q->remaining;
        ssize_t n=q->buffered?(ssize_t)q->buffered:recv(c->fd,buf,want,0);
        if(n<=0) { error=400; break; }
        const char *data=q->buffered?q->body:buf;
        q->buffered=0; q->remaining-=n;
        if(write(fd,data,n)!=n) { error=507; break; }
        pthread_mutex_lock(&s->lock);
        s->done+=n;
        if(s->stopping) error=403;
        pthread_mutex_unlock(&s->lock);
    }
    free(buf);
    if(close(fd)||mp_space(s)<RESERVE) error=507;
    const char *ext=strrchr(q->name,'.');
    if(!error&&(!strcasecmp(ext,".zip")||!strcasecmp(ext,".cbz"))) {
        MPZip *z=mp_open(temp);
        if(!mp_count(z)) error=422;
        mp_close(z);
    } else if(!error&&!strcasecmp(ext,".pdf")) {
        FILE *f=fopen(temp,"rb"); char magic[5];
        if(!f||fread(magic,1,5,f)!=5||memcmp(magic,"%PDF-",5)) error=422;
        if(f) fclose(f);
    }
    // A local file manager may have moved the destination during a long upload.
    char parent[PATH_MAX],actual[PATH_MAX];
    strcpy(parent,dest); *strrchr(parent,'/')=0;
    if(!realpath(parent,actual)||strcmp(parent,actual)) error=403;
    pthread_mutex_lock(&s->lock);
    if(s->stopping) error=403;
    s->name[0]=0; s->done=s->total=0;
    if(!error) {
        int conflict=exists(dest);
        if(!replace||conflict==403) error=conflict;
        if(!error&&rename(temp,dest)) error=403;
    }
    pthread_mutex_unlock(&s->lock);
    if(error) unlink(temp);
    return error;
}
static int route(Client *c,Request *q,const char *op,char **result) {
    MPServer *s=c->s;
    char path[PATH_MAX],dest[PATH_MAX];
    struct stat st;
    int error=resolve(s,q->path,path,&st);
    if(error) return error;
    if(!strcmp(op,"delete")||!strcmp(op,"rename")) {
        if(!strcmp(path,s->root)||(S_ISREG(st.st_mode)&&!supported(path))) return 403;
        if(!strcmp(op,"delete")) return erase(path,0,0)?403:erase(path,0,1);
        if(!valid(q->name)) return 400;
        char parent[PATH_MAX],name[256];
        strcpy(parent,path); *strrchr(parent,'/')=0;
        const char *ext=strrchr(strrchr(path,'/'),'.'),*suffix=strrchr(q->name,'.');
        if(S_ISREG(st.st_mode)&&ext&&(!suffix||strcasecmp(suffix,ext))) {
            if(snprintf(name,sizeof name,"%s%s",q->name,ext)>=(int)sizeof name) return 400;
            q->name=name;
        }
        if(!join(dest,parent,q->name)) return 400;
        if((error=exists(dest))) return error;
        return rename(path,dest)?403:0;
    }
    if(!S_ISDIR(st.st_mode)) return 409;
    if(!strcmp(op,"list")) return listing(c,path,result);
    if(!join(dest,path,q->name)) return 400;
    error=exists(dest);
    if(error==403) return error;
    if(!strcmp(op,"mkdir")) return error?error:mkdir(dest,0755)?403:0;
    int check=!strcmp(op,"check");
    if(!check&&strcmp(op,"upload")) return 404;
    Bytes size=q->remaining;
    if(check&&!number(q->size,&size)) return 400;
    if(!size) return 400;
    if(!supported(q->name)) return 415;
    if(size+RESERVE>mp_space(s)) return 507;
    if(check) return error;
    int replace=!strcmp(q->mode,"replace"),keep=!strcmp(q->mode,"keep");
    if(*q->mode&&!replace&&!keep) return 400;
    if(error&&keep) {
        char name[256]; const char *dot=strrchr(q->name,'.');
        for(int i=2;i<10000&&error==409;i++) {
            if(snprintf(name,sizeof name,"%.*s (%d)%s",(int)(dot-q->name),q->name,i,dot)>=(int)sizeof name||
               !join(dest,path,name)) return 400;
            error=exists(dest);
        }
    }
    if(error&&(!replace||lstat(dest,&st)||!S_ISREG(st.st_mode))) return error;
    return receiveFile(c,q,dest,replace);
}
static int request(Client *c,char *buf,Request *q,char **answer) {
    size_t used=0;
    char *end=NULL;
    while(!end&&used<16384) {
        ssize_t n=recv(c->fd,buf+used,16384-used,0);
        if(n<=0) return 400;
        used+=n; buf[used]=0;
        end=strstr(buf,"\r\n\r\n");
    }
    if(!end) return 400;
    *end=0; q->body=end+4; q->buffered=used-(q->body-buf);
    char *save=NULL,*line=strtok_r(buf,"\r\n",&save);
    if(!line) return 400;
    char *verb=strsep(&line," "),*url=strsep(&line," ");
    if(!url||!line||strncmp(line,"HTTP/1.",7)) return 400;
    int host=0,token=0,length=0;
    while((line=strtok_r(NULL,"\r\n",&save))) {
        char *key=strsep(&line,":");
        if(!line||strpbrk(key," \t")) return 400;
        line+=strspn(line," \t");
        if(!strcasecmp(key,"Host")) { if(host++||!hostOK(c->s,line)) return 403; }
        if(!strcasecmp(key,"X-MangaPad")) { if(token++||strcmp(line,"1")) return 403; }
        if(!strcasecmp(key,"Content-Length")) { if(length++||!number(line,&q->remaining)) return 400; }
        if(!strcasecmp(key,"Transfer-Encoding")) return 400;
    }
    if(!host) return 403;
    if(q->buffered>q->remaining) return 400;
    if(!strcmp(verb,"GET")&&!strcmp(url,"/")) return 200;
    if(c->s->report) return !strcmp(verb,"GET")&&!strcmp(url,"/report.txt")?201:403;
    if(!token||strncmp(url,"/api/",5)) return 403;
    char *args=url+5,*op=strsep(&args,"?");
    if(strcmp(verb,!strcmp(op,"list")?"GET":"POST")) return 403;
    q->path=q->name=q->mode="";
    while(args&&*args) {
        char *value=strsep(&args,"&"),*key=strsep(&value,"=");
        if(!value||!decode(value)) return 400;
        if(!strcmp(key,"path")) q->path=value;
        else if(!strcmp(key,"name")) q->name=value;
        else if(!strcmp(key,"mode")) q->mode=value;
        else if(!strcmp(key,"size")) q->size=value;
        else return 400;
    }
    // Serialize filesystem changes including final validation and publication.
    pthread_mutex_lock(&c->s->files);
    pthread_mutex_lock(&c->s->lock);
    int stopped=c->s->stopping;
    pthread_mutex_unlock(&c->s->lock);
    int code=stopped?403:route(c,q,op,answer);
    pthread_mutex_unlock(&c->s->files);
    if(c->s->event&&!strcmp(op,"upload")) c->s->event(code);
    return code;
}
static void *serve(void *arg) {
    Client *c=arg;
    MPServer *s=c->s;
    char buf[16385],*answer=NULL;
    Request q={0};
    int code=request(c,buf,&q,&answer);
    if(code==200) reply(c,200,s->html,1);
    else if(code==201) reply(c,200,s->report,2);
    else if(!code) reply(c,200,answer?answer:"{}",0);
    else {
        reply(c,code,NULL,0);
        shutdown(c->fd,SHUT_WR);
        size_t limit=4*1024*1024;
        struct pollfd p={c->fd,POLLIN,0};
        while(limit&&poll(&p,1,100)>0) {
            ssize_t n=recv(c->fd,buf,limit>16384?16384:limit,0);
            if(n<=0) break;
            limit-=n;
        }
    }
    free(answer);
    pthread_mutex_lock(&s->lock);
    close(c->fd); c->fd=-1;
    pthread_cond_signal(&s->idle);
    pthread_mutex_unlock(&s->lock);
    return NULL;
}
static void *listenLoop(void *arg) {
    MPServer *s=arg;
    struct pollfd p[]={{s->listener,POLLIN,0},{s->wake[0],POLLIN,0}};
    for(;;) {
        int n=poll(p,2,-1);
        if(n<0&&errno==EINTR) continue;
        if(n<0||p[1].revents||!(p[0].revents&POLLIN)) break;
        int fd=accept(s->listener,NULL,NULL);
        if(fd<0) continue;
        fcntl(fd,F_SETFL,0);
        struct timeval tv={30,0};
        setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&tv,sizeof tv);
        setsockopt(fd,SOL_SOCKET,SO_SNDTIMEO,&tv,sizeof tv);
#ifdef SO_NOSIGPIPE
        int yes=1;
        setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&yes,sizeof yes);
#endif
        pthread_mutex_lock(&s->lock);
        int i=0;
        while(i<CLIENTS&&s->clients[i].fd>=0) i++;
        if(i==CLIENTS||s->stopping) close(fd);
        else {
            Client *c=&s->clients[i]; c->fd=fd; c->s=s;
            pthread_t thread;
            if(pthread_create(&thread,NULL,serve,c)) { close(fd); c->fd=-1; }
            else pthread_detach(thread);
        }
        pthread_mutex_unlock(&s->lock);
    }
    return NULL;
}
MPServer *mp_start(const char *root,const char *ip,const char *html,int pt,int *port) {
    return mp_session(root,ip,html,pt,port,NULL,NULL);
}
MPServer *mp_session(const char *root,const char *ip,const char *html,int pt,int *port,const char *report,MPUploadEvent event) {
    MPServer *s=calloc(1,sizeof *s);
    struct sockaddr_in a={0};
    struct stat st;
    a.sin_family=AF_INET;
    if(!s) return NULL;
    s->listener=s->wake[0]=s->wake[1]=-1;
    if(lstat(root,&st)||!S_ISDIR(st.st_mode)||!realpath(root,s->root)||
       inet_pton(AF_INET,ip,&a.sin_addr)!=1||!a.sin_addr.s_addr||!html||!strlen(html)) goto bad;
    s->event=event;
    if(report&&!(s->report=strdup(report))) goto bad;
    strcpy(s->ip,ip); s->pt=pt; s->html=strdup(html);
    if(!s->html||pipe(s->wake)||(s->listener=socket(AF_INET,SOCK_STREAM,0))<0) goto bad;
    int yes=1;
    setsockopt(s->listener,SOL_SOCKET,SO_REUSEADDR,&yes,sizeof yes);
    for(int i=8080;i<=8089;i++) {
        a.sin_port=htons(i);
        if(!bind(s->listener,(struct sockaddr *)&a,sizeof a)) { s->port=i; break; }
    }
    if(!s->port||listen(s->listener,64)||fcntl(s->listener,F_SETFL,O_NONBLOCK)) goto bad;
    for(int i=0;i<CLIENTS;i++) s->clients[i].fd=-1;
    pthread_mutex_init(&s->lock,NULL); pthread_mutex_init(&s->files,NULL); pthread_cond_init(&s->idle,NULL);
    if(pthread_create(&s->thread,NULL,listenLoop,s)) {
        pthread_cond_destroy(&s->idle); pthread_mutex_destroy(&s->lock); pthread_mutex_destroy(&s->files);
        goto bad;
    }
    *port=s->port; return s;
bad:
    if(s->listener>=0) close(s->listener);
    if(s->wake[0]>=0) { close(s->wake[0]); close(s->wake[1]); }
    free(s->html); free(s->report); free(s); return NULL;
}
void mp_stop(MPServer *s) {
    if(!s) return;
    pthread_mutex_lock(&s->lock);
    s->stopping=1;
    for(int i=0;i<CLIENTS;i++) if(s->clients[i].fd>=0) shutdown(s->clients[i].fd,SHUT_RDWR);
    pthread_mutex_unlock(&s->lock);
    close(s->wake[1]); // POLLHUP wakes the listener even when no client connects.
    pthread_join(s->thread,NULL);
    close(s->listener); close(s->wake[0]);
    pthread_mutex_lock(&s->lock);
    for(int i=0;i<CLIENTS;i++) while(s->clients[i].fd>=0) pthread_cond_wait(&s->idle,&s->lock);
    pthread_mutex_unlock(&s->lock);
    pthread_cond_destroy(&s->idle); pthread_mutex_destroy(&s->lock); pthread_mutex_destroy(&s->files);
    free(s->html); free(s->report); free(s);
}

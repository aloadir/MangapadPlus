#pragma once
typedef struct MPServer MPServer;
MPServer *mp_start(const char *root,const char *ip,const char *html,int pt,int *port);
void mp_stop(MPServer *s);
unsigned long long mp_space(MPServer *s);
void mp_status(MPServer *s,char name[256],unsigned long long *done,unsigned long long *total);

typedef void (*MPUploadEvent)(int code);
MPServer *mp_session(const char *root,const char *ip,const char *html,int pt,int *port,const char *report,MPUploadEvent event);

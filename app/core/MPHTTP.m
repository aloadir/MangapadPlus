#import "MPCore.h"
#include <curl/curl.h>
#include <mbedtls/ssl.h>
#include <mbedtls/x509_crt.h>
#include <string.h>
#include <sys/time.h>

@implementation MPTask
- (void)cancel { self.cancelled=YES; }
@end

@interface MPTransfer : MPTask {
@public
    CURL *easy;
    struct curl_slist *headers, *route;
    NSString *url;
    NSData *body;
    NSMutableData *bytes;
    MPReply reply;
    NSInteger priority, failure;
    double started, sent;
    BOOL cached;
}
@end
@implementation MPTransfer
@end

static size_t receive(char *p,size_t size,size_t n,void *context) {
    MPTransfer *t=(__bridge MPTransfer *)context;
    if(size*n>(t->priority<2?8:120)*1024*1024-t->bytes.length) { t->failure=-4; return 0; }
    [t->bytes appendBytes:p length:size*n];
    return size*n;
}
static size_t header(char *p,size_t size,size_t n,void *context) {
    MPTransfer *t=(__bridge MPTransfer *)context;
    NSString *line=[[[NSString alloc] initWithBytes:p length:size*n encoding:NSISOLatin1StringEncoding] lowercaseString];
    if([line hasPrefix:@"http/"]) { t->cached=NO; [t->bytes setLength:0]; }
    if([line hasPrefix:@"location:"] && [line containsString:@"/edge/challenge"]) { t->failure=-3; return 0; }
    if([line hasPrefix:@"x-cache:"]) t->cached=[line containsString:@"hit"];
    return size*n;
}
static CURLcode trust(CURL *easy,void *ssl,void *chain) {
    mbedtls_ssl_conf_ca_chain(ssl,chain,NULL);
    return CURLE_OK;
}
static double now(void) { return [NSDate date].timeIntervalSince1970; }

@implementation MPHTTP {
    CURLM *_multi;
    mbedtls_x509_crt _roots;
    NSMutableArray *_waiting, *_active;
    double _api, _home;
    NSMutableDictionary *_next;
    BOOL _running, _trusted;
}
- (instancetype)initWithCA:(NSString *)path {
    if(!(self=[super init])) return nil;
    static dispatch_once_t token;
    dispatch_once(&token, ^{ curl_global_init(CURL_GLOBAL_DEFAULT); });
    _multi=curl_multi_init();
    if(!_multi) return nil;
    mbedtls_x509_crt_init(&_roots);
    NSMutableData *pem=[[NSData dataWithContentsOfFile:path] mutableCopy];
    [pem appendBytes:"" length:1];
    _trusted=pem.length>1 && mbedtls_x509_crt_parse(&_roots,pem.bytes,pem.length)>=0 && _roots.raw.p;
    _next=[NSMutableDictionary dictionary]; _waiting=[NSMutableArray array]; _active=[NSMutableArray array];
    return self;
}
- (void)dealloc {
    if(_multi) curl_multi_cleanup(_multi);
    mbedtls_x509_crt_free(&_roots);
}
- (MPTask *)get:(NSString *)url priority:(NSInteger)priority jsonBody:(NSDictionary *)body reply:(MPReply)reply {
    MPTransfer *t=[MPTransfer new];
    t->started=now(); t->url=[url copy]; t->reply=[reply copy]; t->priority=priority;
    if(body) t->body=[NSJSONSerialization dataWithJSONObject:body options:0 error:NULL];
    @synchronized(self) {
        NSUInteger i=0;
        for(MPTransfer *other in _waiting) { if(other->priority>priority) break; i++; }
        [_waiting insertObject:t atIndex:i];
        if(!_running) {
            _running=YES;
            [NSThread detachNewThreadSelector:@selector(worker:) toTarget:self withObject:nil];
        } else curl_multi_wakeup(_multi);
    }
    return t;
}
- (void)finish:(MPTransfer *)t code:(CURLcode)code {
    long status=0;
    if(t->easy) {
        curl_easy_getinfo(t->easy,CURLINFO_RESPONSE_CODE,&status);
        curl_multi_remove_handle(_multi,t->easy);
        curl_easy_cleanup(t->easy);
        curl_slist_free_all(t->headers); curl_slist_free_all(t->route);
    }
    [_active removeObject:t];
    NSInteger error=t->failure;
    if(!error && code) {
        switch(code) {
            case CURLE_PEER_FAILED_VERIFICATION: case CURLE_SSL_CACERT_BADFILE: error=-2; break;
            case CURLE_COULDNT_RESOLVE_HOST: error=-9; break;
            case CURLE_COULDNT_CONNECT: error=-10; break;
            case CURLE_OPERATION_TIMEDOUT: error=-11; break;
            case CURLE_SSL_CONNECT_ERROR: error=-12; break;
            case CURLE_TOO_MANY_REDIRECTS: case CURLE_UNSUPPORTED_PROTOCOL: error=-13; break;
            default: error=-1; break;
        }
    }
    if(!error && (status<200||status>=300)) error=status?:-1;
    if(status==429) {
        NSString *host=[NSURL URLWithString:t->url].host;
        if(host) _next[host]=@(now()+60);
    }
    if(status==429 && [t->url hasPrefix:@"https://api.mangadex.org/"]) _api=now()+60;
    if(!t.cancelled&&(error||MPVerbose())) {
        NSString *reason=@{@(-2):@"certificate",@(-9):@"DNS",@(-10):@"connect",@(-11):@"timeout",@(-12):@"TLS",@(-13):@"redirect"}[@(error)]?:@"request";
        NSString *role=t->priority==5?@"report":t->priority==4?@"download":t->priority==3?@"cover":t->priority==2?@"image":@"metadata";
        MPEvent(MPHostSource(t->url),@"Network",error,[NSString stringWithFormat:@"%@ %@ HTTP=%ld queue=%.0fms transfer=%.0fms bytes=%@",role,reason,status,1000*(t->sent-t->started),1000*(now()-t->sent),@(t->bytes.length)]);
    }
    if(!t.cancelled&&!error&&t->priority<2&&MPVerbose()) {
        const unsigned char *p=t->bytes.bytes;
        NSUInteger i=0;
        while(i<t->bytes.length&&p[i]<=32) i++;
        NSString *kind=i==t->bytes.length?@"empty":p[i]=='<'?@"HTML":(p[i]=='{'||p[i]=='[')?@"JSON":@"other";
        MPEvent(MPHostSource(t->url),@"Network",0,[NSString stringWithFormat:@"Response type=%@",kind]);
    }
    NSDictionary *response=error?nil:@{@"bytes":t->bytes,@"cached":@(t->cached)};
    dispatch_async(dispatch_get_main_queue(), ^{
        if(!t.cancelled && t->reply) t->reply(response,error);
        t->reply=nil; t->bytes=nil;
    });
}
- (void)start:(MPTransfer *)t {
    t->sent=now();
    if(!_trusted) { t->failure=-2; [self finish:t code:CURLE_FAILED_INIT]; return; }
    CURL *e=t->easy=curl_easy_init();
    if(!e) { [self finish:t code:CURLE_FAILED_INIT]; return; }
    t->bytes=[NSMutableData data];
#define SET(key,value) do { CURLcode err=curl_easy_setopt(e,CURLOPT_##key,value); if(err) { [self finish:t code:err]; return; } } while(0)
    SET(URL,t->url.UTF8String);
    // Only advertise the public site origin to its own HTTPS image hosts.
    if(t->priority>=2&&[t->url hasPrefix:@"https://"]&&[MPHostSource(t->url) isEqual:@"mangakatana"])
        SET(REFERER,"https://mangakatana.com/");
    if(t->priority>=2&&[t->url hasPrefix:@"https://"]) {
        NSString *host=[NSURL URLWithString:t->url].host.lowercaseString;
        if([host isEqual:@"fmcdn.mfcdn.net"]) SET(REFERER,"https://fanfox.net/");
        if([host isEqual:@"fmcdn.mangahere.com"]) SET(REFERER,"https://www.mangahere.cc/");
        if([host hasSuffix:@".mangafox.me"]) SET(REFERER,"https://m.fanfox.net/");
        if([host hasSuffix:@".mangahere.org"]) SET(REFERER,"https://m.mangahere.cc/");
        if([host isEqual:@"cdn.readdetectiveconan.com"]) SET(REFERER,"https://mangapill.com/");
    }
    SET(PROTOCOLS_STR,"http,https"); SET(REDIR_PROTOCOLS_STR,"https");
    SET(FOLLOWLOCATION,1L); SET(MAXREDIRS,5L);
    if(t->priority==5) SET(TIMEOUT_MS,5000L);
    SET(CONNECTTIMEOUT,25L); SET(LOW_SPEED_LIMIT,30L); SET(LOW_SPEED_TIME,30L);
    SET(USERAGENT,"MangaPadPlus/1.1.0-rc.3 (iPad; iOS 9; personal manga reader)");
    SET(NOSIGNAL,1L); SET(SSL_VERIFYPEER,1L); SET(SSL_VERIFYHOST,2L);
    SET(SSL_CTX_FUNCTION,trust); SET(SSL_CTX_DATA,&_roots);
    SET(WRITEFUNCTION,receive); SET(WRITEDATA,(__bridge void *)t);
    SET(HEADERFUNCTION,header); SET(HEADERDATA,(__bridge void *)t);
#ifdef MP_TEST
    SET(PROXY,"");
    t->route=curl_slist_append(NULL,"::127.0.0.1:18443");
    SET(CONNECT_TO,t->route);
#endif
    if(t->body) {
        t->headers=curl_slist_append(NULL,"Content-Type: application/json");
        SET(HTTPHEADER,t->headers);
        SET(POSTFIELDSIZE,(long)t->body.length); SET(POSTFIELDS,t->body.bytes);
    }
#undef SET
    [_active addObject:t];
    if(curl_multi_add_handle(_multi,e)!=CURLM_OK) [self finish:t code:CURLE_FAILED_INIT];
}
- (void)worker:(id)unused {
    while(YES) @autoreleasepool {
        for(MPTransfer *t in [_active copy]) if(t.cancelled) [self finish:t code:CURLE_ABORTED_BY_CALLBACK];
        @synchronized(self) {
            for(MPTransfer *t in [_waiting copy]) {
                if(t.cancelled) { [_waiting removeObject:t]; continue; }
                if(_active.count>=5) break;
                // Background MangaDex reports must leave capacity for actual pages.
                if(t->priority==5) {
                    NSUInteger reporting=0;
                    for(MPTransfer *running in _active) if(running->priority==5) reporting++;
                    if(reporting>=2) continue;
                }
                BOOL api=[t->url hasPrefix:@"https://api.mangadex.org/"];
                BOOL home=[t->url hasPrefix:@"https://api.mangadex.org/at-home/"];
                double tick=now();
                NSString *host=[NSURL URLWithString:t->url].host?:@"";
                if(tick<[_next[host] doubleValue]) continue;
                if(!api && t->priority<2) {
                    double interval=[host isEqual:@"weebcentral.com"]?2.0:0.5;
                    _next[host]=@(tick+interval);
                }
                if((api && tick<_api)||(home && tick<_home)) continue;
                if(api) _api=tick+0.25;
                if(home) _home=tick+1.5;
                [_waiting removeObject:t]; [self start:t];
            }
            if(!_waiting.count && !_active.count) { _running=NO; return; }
        }
        int running,left;
        CURLMcode result=curl_multi_perform(_multi,&running);
        if(result!=CURLM_OK) {
            for(MPTransfer *t in [_active copy]) [self finish:t code:CURLE_FAILED_INIT];
            continue;
        }
        CURLMsg *msg;
        while((msg=curl_multi_info_read(_multi,&left))) {
            if(msg->msg!=CURLMSG_DONE) continue;
            for(MPTransfer *t in [_active copy]) if(t->easy==msg->easy_handle) {
                [self finish:t code:msg->data.result]; break;
            }
        }
        curl_multi_poll(_multi,NULL,0,100,NULL);
    }
}
@end

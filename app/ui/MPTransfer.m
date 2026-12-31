#import "MPUI.h"
#import "../core/MPServer.h"
#include <ifaddrs.h>
#include <arpa/inet.h>
#include <net/if.h>

static NSString *wifiIP(void) {
    struct ifaddrs *all=NULL;
    if(getifaddrs(&all)) return nil;
    NSString *ip=nil;
    for(struct ifaddrs *p=all;p;p=p->ifa_next) {
        if(!p->ifa_addr||p->ifa_addr->sa_family!=AF_INET||strcmp(p->ifa_name,"en0")||!(p->ifa_flags&IFF_UP)) continue;
        char addr[INET_ADDRSTRLEN];
        if(inet_ntop(AF_INET,&((struct sockaddr_in *)p->ifa_addr)->sin_addr,addr,sizeof addr))
            ip=[NSString stringWithUTF8String:addr];
    }
    freeifaddrs(all);
    return ip;
}

static void uploadEvent(int code) {
    @autoreleasepool { MPEvent(nil,@"WiFi",code,@"Upload"); }
}
@interface MPWiFiController : UIViewController
@property(copy) NSString *root,*report;
@end
@implementation MPWiFiController {
    MPServer *_server;
    NSString *_ip;
    BOOL _visible,_oldIdle;
    UILabel *_address,*_help,*_file,*_space,*_warning;
    UIProgressView *_progress;
    UIButton *_close;
    NSTimer *_timer;
}
- (UILabel *)line:(CGFloat)size bold:(BOOL)bold {
    UILabel *l=[UILabel new];
    l.font=bold?[UIFont boldSystemFontOfSize:size]:[UIFont systemFontOfSize:size];
    l.textColor=bold?Ink():Muted(); l.textAlignment=NSTextAlignmentCenter;
    l.numberOfLines=2; [self.view addSubview:l]; return l;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    // Recover partial files left by a process kill during a previous session.
    NSFileManager *fm=NSFileManager.defaultManager;
    if(!self.report) for(NSString *name in [fm contentsOfDirectoryAtPath:self.root error:nil]) {
        if([name hasPrefix:@".mp-upload-"]&&name.length==17) {
            NSString *path=[self.root stringByAppendingPathComponent:name];
            if([[[fm attributesOfItemAtPath:path error:nil] fileType] isEqual:NSFileTypeRegular])
                [fm removeItemAtPath:path error:nil];
        }
    }
    self.title=L(@"Wi-Fi transfer",@"Transferência por Wi-Fi");
    self.view.backgroundColor=Canvas();
    _help=[self line:19 bold:NO];
    _help.text=L(@"On a PC connected to the same Wi-Fi, open this address in your browser.",@"No PC conectado ao mesmo Wi-Fi, abra este endereço no navegador.");
    _address=[self line:38 bold:YES]; _address.textColor=Accent();
    _address.adjustsFontSizeToFitWidth=YES; _address.numberOfLines=1;
    _file=[self line:20 bold:YES]; _space=[self line:16 bold:NO];
    _progress=[[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    [self.view addSubview:_progress];
    _warning=[self line:17 bold:NO]; _warning.numberOfLines=4;
    _warning.text=L(@"Use trusted Wi-Fi only. Anyone on this network can add, rename or delete files without a password. Leaving this screen stops transfers.",
        @"Use apenas uma rede confiável. Qualquer pessoa na rede pode adicionar, renomear ou apagar arquivos sem senha. Sair desta tela interrompe as transferências.");
    if(self.report) {
        self.title=L(@"Share report",@"Compartilhar relatório");
        _warning.text=L(@"Anyone on this Wi-Fi can download this report while this screen is open. Use a trusted network. Book access is disabled.",
            @"Qualquer pessoa nesta rede Wi-Fi pode baixar este relatório enquanto a tela estiver aberta. Use uma rede confiável. O acesso aos livros está desativado.");
        _progress.hidden=YES;
    }
    _close=Button(L(@"Stop and return",@"Parar e voltar"),self,@selector(finishTransfer));
    [self.view addSubview:_close];
    NSNotificationCenter *nc=NSNotificationCenter.defaultCenter;
    [nc addObserver:self selector:@selector(pause:) name:UIApplicationWillResignActiveNotification object:nil];
    [nc addObserver:self selector:@selector(resume:) name:UIApplicationDidBecomeActiveNotification object:nil];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w=MIN(680,self.view.bounds.size.width-60),x=(self.view.bounds.size.width-w)/2;
    CGFloat y=MAX(0,(self.view.bounds.size.height-490)/2);
    _help.frame=CGRectMake(x,y,w,60); _address.frame=CGRectMake(x,y+62,w,64);
    _file.frame=CGRectMake(x,y+158,w,56); _progress.frame=CGRectMake(x,y+226,w,6);
    _space.frame=CGRectMake(x,y+244,w,48); _warning.frame=CGRectMake(x,y+310,w,104);
    _close.frame=CGRectMake(x,y+426,w,54);
}
- (void)finishTransfer { [self.navigationController popViewControllerAnimated:YES]; }
- (void)stopServer {
    mp_stop(_server); _server=NULL; _ip=nil;
    _progress.progress=0; _file.text=_space.text=_address.text=@"";
}
- (void)tick:(NSTimer *)timer {
    NSString *ip=wifiIP();
    if(_server&&![_ip isEqual:ip]) [self stopServer];
    if(!ip) { _address.text=L(@"Connect to Wi-Fi",@"Conecte-se ao Wi-Fi"); return; }
    if(!_server) {
        NSString *path=[NSBundle.mainBundle pathForResource:@"transfer" ofType:@"html"];
        NSString *page=[NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
        page=[page stringByReplacingOccurrencesOfString:@"__LANG__" withString:L(@"en",@"pt-BR")];
        NSDictionary *strings=MPStrings(Prefs()[@"uiLang"]);
        if(strings.count&&!self.report) {
            NSData *data=[NSJSONSerialization dataWithJSONObject:strings options:0 error:NULL];
            NSString *json=[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            page=[page stringByReplacingOccurrencesOfString:@"/*__UI__*/{}"
                withString:[json stringByReplacingOccurrencesOfString:@"<" withString:@"\\u003c"]];
        }
        int port=0;
        if(self.report) page=[NSString stringWithFormat:@"<!doctype html><meta charset=utf-8><title>MangaPad+</title><h1>MangaPad+</h1><a href='/report.txt' download>%@</a>",
            L(@"Download report (.txt)",@"Baixar relatório (.txt)")];
        _server=mp_session(self.root.fileSystemRepresentation,ip.UTF8String,page.UTF8String,[Prefs()[@"uiLang"] isEqual:@"pt-br"],&port,self.report.UTF8String,uploadEvent);
        if(!_server) { _address.text=L(@"Cannot start transfer",@"Não foi possível iniciar"); return; }
        _ip=ip;
        _address.text=[NSString stringWithFormat:@"http://%@:%d",ip,port];
    }
    if(self.report) { _file.text=L(@"Report ready to download",@"Relatório pronto para baixar"); return; }
    char name[256]; unsigned long long done,total;
    mp_status(_server,name,&done,&total);
    _file.text=total?[NSString stringWithFormat:@"%@  ·  %.0f%%",[NSString stringWithUTF8String:name],100.*done/total]:
        L(@"Waiting for files…",@"Aguardando arquivos…");
    _progress.progress=total?(float)done/total:0;
    _space.text=[NSString stringWithFormat:L(@"%@ available",@"%@ disponíveis"),MPSize(mp_space(_server))];
}
- (void)resume:(NSNotification *)note {
    if(!_visible||_timer||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive) return;
    _oldIdle=UIApplication.sharedApplication.idleTimerDisabled;
    UIApplication.sharedApplication.idleTimerDisabled=YES;
    [self tick:nil];
    _timer=[NSTimer scheduledTimerWithTimeInterval:.5 target:self selector:@selector(tick:) userInfo:nil repeats:YES];
}
- (void)pause:(NSNotification *)note {
    if(!_timer) return;
    [_timer invalidate]; _timer=nil;
    UIApplication.sharedApplication.idleTimerDisabled=_oldIdle;
    [self stopServer];
}
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; _visible=YES; [self resume:nil]; }
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated]; _visible=NO; [self pause:nil]; }
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; mp_stop(_server); }
@end
UIViewController *MPTransferScreen(NSString *root) {
    MPWiFiController *screen=[MPWiFiController new]; screen.root=root; return screen;
}

UIViewController *MPShareReport(NSString *report) {
    MPWiFiController *screen=[MPWiFiController new]; screen.root=Store.root; screen.report=report; return screen;
}

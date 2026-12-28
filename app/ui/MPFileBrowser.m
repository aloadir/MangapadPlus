#import "MPUI.h"

static NSString *localRoot(void) { return [Store.root stringByAppendingPathComponent:@"Manga"]; }
static NSString *cloudRoot(void) { return @"/var/mobile/Library/Mobile Documents/com~apple~CloudDocs"; }
static dispatch_queue_t fileWork(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once,^{queue=dispatch_queue_create("io.github.mangapadplus.browser",DISPATCH_QUEUE_SERIAL);});
    return queue;
}
static NSString *progress(NSString *path,BOOL directory) {
    NSString *key=[(directory?@"dir:":@"file:") stringByAppendingString:path];
    NSDictionary *p=Store.state[@"progress"][key];
    if(!p) return @"";
    return [NSString stringWithFormat:@"   ·   %@%ld / %@",[p[@"read"] boolValue]?@"✓  ":@"",(long)[p[@"p"] integerValue]+1,p[@"c"]];
}

@interface MPFileCell : UITableViewCell
@property(strong) NSOperation *work;
@property(strong) UIImageView *preview;
@end
@implementation MPFileCell
- (void)layoutSubviews {
    [super layoutSubviews];
    if(!_preview) return;
    _preview.frame=CGRectMake(16,6,52,68);
    CGFloat width=self.contentView.bounds.size.width-100;
    self.textLabel.frame=CGRectMake(84,8,width,36);
    self.detailTextLabel.frame=CGRectMake(84,44,width,24);
}
- (void)prepareForReuse {
    [super prepareForReuse]; [_work cancel]; _work=nil; _preview.image=nil;
}
@end

@interface MPBrowser : MPTable <UIDocumentPickerDelegate>
@property(copy) NSString *folder;
- (void)receive:(NSURL *)url;
@end

@implementation MPBrowser {
    NSArray *_rows,*_recent;
    NSUInteger _images,_generation,_download;
    NSOperationQueue *_covers;
    BOOL _importing;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    _covers=[NSOperationQueue new]; _covers.maxConcurrentOperationCount=1;
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(refresh)];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(active:) name:UIApplicationDidBecomeActiveNotification object:nil];
}
- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [_covers cancelAllOperations];
}
- (void)active:(NSNotification *)note { if(self.view.window&&!_importing) [self refresh]; }
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self refresh]; }
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated]; _download++; [_covers cancelAllOperations];
    if(!_importing) self.navigationItem.prompt=nil;
}
- (void)message:(NSString *)text {
    UILabel *label=[UILabel new]; label.text=text; label.textAlignment=NSTextAlignmentCenter;
    label.numberOfLines=0; label.textColor=Muted(); self.tableView.backgroundView=label;
}
- (void)refresh {
    NSUInteger token=++_generation;
    [_covers cancelAllOperations];
    if(!_folder) {
        NSMutableArray *recent=[NSMutableArray array];
        for(NSString *key in Store.state[@"recents"]) {
            BOOL dir=[key hasPrefix:@"dir:"];
            if(!dir&&![key hasPrefix:@"file:"]) continue;
            NSString *path=[key substringFromIndex:dir?4:5];
            if(![path isEqual:localRoot()]&&![path isEqual:cloudRoot()]&&
               ![path hasPrefix:[localRoot() stringByAppendingString:@"/"]]&&![path hasPrefix:[cloudRoot() stringByAppendingString:@"/"]]) continue;
            [recent addObject:@{@"path":path,@"sequence":@(dir)}];
        }
        _recent=recent; [self.tableView reloadData]; return;
    }
    if(!_rows.count) [self message:L(@"Loading…",@"Carregando…")];
    NSString *path=_folder;
    __weak MPBrowser *weak=self;
    dispatch_async(fileWork(),^{ @autoreleasepool {
        NSArray *rows=MPFolder(path);
        NSUInteger count=0;
        for(NSDictionary *row in rows)
            if(![row[@"dir"] boolValue]&&![row[@"pending"] boolValue]&&MPImage(row[@"path"])) count++;
        dispatch_async(dispatch_get_main_queue(),^{
            MPBrowser *vc=weak; if(!vc||token!=vc->_generation) return;
            vc->_rows=rows; vc->_images=count;
            [vc message:rows.count?@"":rows?L(@"No supported files here.",@"Nenhum arquivo compatível aqui."):
                L(@"Folder unavailable. For iCloud, check your account or try Import file.",@"Pasta indisponível. Para o iCloud, confira sua conta ou use Importar arquivo.")];
            [vc.tableView reloadData];
        });
    }});
}
- (void)browse:(NSString *)path title:(NSString *)title {
    MPBrowser *next=[[MPBrowser alloc] initWithStyle:UITableViewStyleGrouped];
    next.folder=path; next.title=title;
    [self.navigationController pushViewController:next animated:YES];
}
- (void)read:(NSString *)path sequence:(BOOL)sequence start:(NSString *)name {
    NSString *kind=sequence?@"dir":@"file";
    NSString *title=path.lastPathComponent;
    NSMutableDictionary *ch=[@{@"kind":kind,@"ident":path,@"title":title} mutableCopy];
    if(name) ch[@"startFile"]=name;
    NSDictionary *book=@{@"source":kind,@"ident":path,@"title":title};
    [self presentViewController:Reader(book,@[ch],ch) animated:YES completion:nil];
}
- (void)pick {
    NSArray *types=@[@"io.github.mangapadplus.cbz",@"public.zip-archive",@"public.image",@"public.data"];
    UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc] initWithDocumentTypes:types inMode:UIDocumentPickerModeImport];
    picker.delegate=self;
    picker.modalPresentationStyle=UIModalPresentationFormSheet;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)picker didPickDocumentAtURL:(NSURL *)url {
    [self receive:url];
}
- (void)finishImport:(NSString *)file error:(NSString *)message {
    if(self.presentedViewController.isBeingDismissed||[self.presentedViewController isKindOfClass:UIDocumentPickerViewController.class]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC/5),dispatch_get_main_queue(),^{[self finishImport:file error:message];});
        return;
    }
    _importing=NO; self.navigationItem.prompt=nil;
    [self refresh];
    if(!self.view.window||self.presentedViewController) return;
    if(file) [self read:file sequence:NO start:nil];
    else Alert(self,L(@"Import file",@"Importar arquivo"),message);
}
- (void)receive:(NSURL *)url {
    if(_importing) return;
    _importing=YES;
    self.navigationItem.prompt=L(@"Importing…",@"Importando…");
    NSString *folder=localRoot(),*path=url.path;
    BOOL valid=url.isFileURL&&(MPArchive(path)||MPImage(path));
    NSString *bad=L(@"Choose a CBZ, ZIP or supported image. The first page must be readable.",@"Escolha um CBZ, ZIP ou imagem compatível. A primeira página precisa estar legível.");
    NSString *failed=L(@"Could not copy the file. Check permissions and free space.",@"Não foi possível copiar o arquivo. Confira as permissões e o espaço livre.");
    __weak MPBrowser *weak=self;
    dispatch_async(fileWork(),^{ @autoreleasepool {
        BOOL scoped=[url startAccessingSecurityScopedResource];
        BOOL readable=valid&&FileThumbnail(path)!=nil;
        NSString *dest=readable?MPImport(path,folder):nil;
        if(scoped) [url stopAccessingSecurityScopedResource];
        dispatch_async(dispatch_get_main_queue(),^{[weak finishImport:dest error:readable?failed:bad];});
    }});
}
- (void)download:(NSString *)path token:(NSUInteger)token attempt:(int)n {
    __weak MPBrowser *weak=self;
    dispatch_async(fileWork(),^{
        NSFileManager *fm=NSFileManager.defaultManager;
        BOOL ready=[fm fileExistsAtPath:path];
        BOOL ok=ready||n||[fm startDownloadingUbiquitousItemAtURL:[NSURL fileURLWithPath:path] error:NULL];
        dispatch_async(dispatch_get_main_queue(),^{
            MPBrowser *vc=weak; if(!vc||token!=vc->_download) return;
            if(!ready&&ok&&n<120) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
                    MPBrowser *owner=weak;
                    if(owner&&token==owner->_download) [owner download:path token:token attempt:n+1];
                });
                return;
            }
            vc.navigationItem.prompt=nil;
            if(!ready) { Alert(vc,@"iCloud Drive",L(@"Download unavailable. Check Wi-Fi and try again.",@"Download indisponível. Confira o Wi-Fi e tente de novo.")); return; }
            [vc refresh]; [vc openEntry:path];
        });
    });
}
- (void)openEntry:(NSString *)path {
    if(_folder&&MPImage(path)) [self read:_folder sequence:YES start:path.lastPathComponent];
    else [self read:path sequence:NO start:nil];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return _folder?2:(_recent.count?2:1); }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return _folder?(s?_rows.count:(_images?1:0)):(s?_recent.count:3);
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    if(_folder) return nil;
    return s?L(@"Recently read",@"Lidos recentemente"):L(@"Locations",@"Locais");
}
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip { return ip.section?80:60; }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *row=ip.section?(_folder?_rows:_recent)[ip.row]:nil;
    NSString *path=row[@"path"];
    BOOL directory=[row[@"dir"] boolValue],sequence=[row[@"sequence"] boolValue],pending=[row[@"pending"] boolValue];
    BOOL preview=path&&!directory&&!sequence&&!pending;
    NSString *reuse=preview?@"preview":@"action";
    MPFileCell *c=[tv dequeueReusableCellWithIdentifier:reuse];
    if(!c) c=[[MPFileCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuse];
    StyleCell(c); c.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    c.textLabel.lineBreakMode=NSLineBreakByTruncatingMiddle;
    c.detailTextLabel.text=nil;
    if(!path) {
        c.textLabel.textColor=Accent();
        if(!_folder) {
            c.textLabel.text=@[L(@"On this iPad",@"Neste iPad"),@"iCloud Drive",L(@"Import file…",@"Importar arquivo…")][ip.row];
            c.detailTextLabel.text=@[localRoot(),L(@"Browse iCloud folders",@"Explorar pastas do iCloud"),L(@"Copy a CBZ, ZIP or image to this iPad",@"Copiar CBZ, ZIP ou imagem para este iPad")][ip.row];
        } else {
            c.textLabel.text=[NSString stringWithFormat:L(@"Read images in this folder (%lu)",@"Ler imagens desta pasta (%lu)"),(unsigned long)_images];
            c.detailTextLabel.text=[_folder.lastPathComponent stringByAppendingString:progress(_folder,YES)];
        }
        return c;
    }
    c.textLabel.text=path.lastPathComponent;
    if(directory) { c.detailTextLabel.text=L(@"Folder",@"Pasta"); return c; }
    if(pending) { c.detailTextLabel.text=L(@"↓  Download from iCloud",@"↓  Baixar do iCloud"); return c; }
    NSString *detail=_folder?[NSByteCountFormatter stringFromByteCount:[row[@"size"] longLongValue] countStyle:NSByteCountFormatterCountStyleFile]:path.stringByDeletingLastPathComponent.lastPathComponent;
    c.detailTextLabel.text=[detail stringByAppendingString:progress(path,sequence)];
    if(preview) {
        if(!c.preview) {
            c.preview=[UIImageView new]; c.preview.contentMode=UIViewContentModeScaleAspectFit;
            c.preview.backgroundColor=Canvas(); [c.contentView addSubview:c.preview];
        }
        __weak MPFileCell *weak=c;
        NSBlockOperation *work=[NSBlockOperation new];
        __weak NSOperation *ticket=work;
        [work addExecutionBlock:^{ @autoreleasepool {
            if(ticket.cancelled) return;
            UIImage *image=FileThumbnail(path);
            dispatch_async(dispatch_get_main_queue(),^{
                MPFileCell *cell=weak;
                if(ticket&&cell.work==ticket&&!ticket.cancelled) cell.preview.image=image;
            });
        }}];
        c.work=work; [_covers addOperation:work];
    }
    return c;
}
- (void)tableView:(UITableView *)tv didEndDisplayingCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)ip {
    [((MPFileCell *)cell).work cancel];
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if(_importing) return;
    _download++; self.navigationItem.prompt=nil;
    if(!ip.section) {
        if(_folder) [self read:_folder sequence:YES start:nil];
        else if(ip.row==2) [self pick];
        else [self browse:ip.row?cloudRoot():localRoot() title:ip.row?@"iCloud Drive":L(@"On this iPad",@"Neste iPad")];
        return;
    }
    NSDictionary *row=(_folder?_rows:_recent)[ip.row];
    NSString *path=row[@"path"];
    if([row[@"dir"] boolValue]) [self browse:path title:path.lastPathComponent];
    else if([row[@"pending"] boolValue]) {
        self.navigationItem.prompt=L(@"Downloading from iCloud…",@"Baixando do iCloud…");
        [self download:path token:_download attempt:0];
    } else if([row[@"sequence"] boolValue]) [self read:path sequence:YES start:nil];
    else [self openEntry:path];
}
@end

UIViewController *FilesScreen(void) { return [[MPBrowser alloc] initWithStyle:UITableViewStyleGrouped]; }
BOOL ReceiveFile(UIWindow *window,NSURL *url) {
    if(!url.isFileURL||![window.rootViewController isKindOfClass:UITabBarController.class]) return NO;
    UITabBarController *tabs=(id)window.rootViewController;
    UINavigationController *nav=tabs.viewControllers[2];
    MPBrowser *browser=nav.viewControllers.firstObject;
    void (^open)(void)=^{
        tabs.selectedIndex=2; [nav popToRootViewControllerAnimated:NO];
        [browser receive:url];
    };
    if(tabs.presentedViewController) [tabs dismissViewControllerAnimated:NO completion:open];
    else open();
    return YES;
}

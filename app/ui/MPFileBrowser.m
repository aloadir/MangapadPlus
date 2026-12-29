#import "MPPDF.h"

UIViewController *MPTransferScreen(NSString *root);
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

// Combine the on-disk CloudDocs listing with the iCloud index. Some
// providers keep documents in separate containers or have no local stub.
static NSString *cloudPath(NSString *path) {
    return [path hasPrefix:@"/private/var/"]?[path substringFromIndex:8]:path;
}
static NSArray *cloudRows(NSString *folder,NSArray *indexed) {
    NSFileManager *fm=NSFileManager.defaultManager;
    NSMutableDictionary *byPath=[NSMutableDictionary dictionary];
    for(NSDictionary *row in MPFolder(folder)) byPath[row[@"path"]]=row;
    NSString *base=cloudRoot().stringByDeletingLastPathComponent;
    if([folder isEqual:cloudRoot()]) {
        NSURL *container=[fm URLForUbiquityContainerIdentifier:@"com.apple.CloudDocs"];
        NSString *resolved=cloudPath(container.path);
        if(resolved.length&&![resolved isEqual:folder]&&[resolved hasPrefix:[base stringByAppendingString:@"/"]])
            byPath[resolved]=@{@"path":resolved,@"dir":@YES};
        for(NSString *name in [fm contentsOfDirectoryAtPath:base error:NULL]) {
            if([name hasPrefix:@"."]||[name isEqual:folder.lastPathComponent]) continue;
            NSString *parent=[base stringByAppendingPathComponent:name];
            NSString *docs=[parent stringByAppendingPathComponent:@"Documents"];
            if(![[fm attributesOfItemAtPath:docs error:NULL][NSFileType] isEqual:NSFileTypeDirectory]) continue;
            if(MPFolder(docs).count) byPath[docs]=@{@"path":docs,@"dir":@YES,@"label":name};
        }
    }
    for(NSString *file in indexed) {
        if(![file hasPrefix:[base stringByAppendingString:@"/"]]||(!MPImage(file)&&!MPBookFile(file))) continue;
        NSString *path=file;
        NSString *prefix=[folder stringByAppendingString:@"/"];
        if([file hasPrefix:prefix]) {
            NSString *first=[file substringFromIndex:prefix.length].pathComponents.firstObject;
            if(!first.length||[first hasPrefix:@"."]) continue;
            path=[folder stringByAppendingPathComponent:first];
        } else if([folder isEqual:cloudRoot()]) {
            NSString *parent=file.stringByDeletingLastPathComponent;
            if([parent isEqual:base]) continue;
            BOOL listed=NO;
            for(NSString *p in parent.pathComponents) {
                if([p hasPrefix:@"."]) { listed=YES; break; }
            }
            if(listed) continue;
            path=parent;
        } else continue;
        if(byPath[path]) continue;
        if(![path isEqual:file]) byPath[path]=@{@"path":path,@"dir":@YES};
        else {
            NSDictionary *attrs=[fm attributesOfItemAtPath:file error:NULL];
            if(attrs&&![attrs[NSFileType] isEqual:NSFileTypeRegular]) continue;
            byPath[file]=@{@"path":file,@"pending":@(!attrs),@"size":attrs[NSFileSize]?:@0};
        }
    }
    return [byPath.allValues sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){
        BOOL left=[a[@"dir"] boolValue],right=[b[@"dir"] boolValue];
        if(left!=right) return left?NSOrderedAscending:NSOrderedDescending;
        return MPFileOrder(a[@"label"]?:[a[@"path"] lastPathComponent],b[@"label"]?:[b[@"path"] lastPathComponent]);
    }];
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
    NSString *_resumeKey;
    NSUInteger _images,_generation,_download;
    NSOperationQueue *_covers;
    BOOL _importing;
    NSMetadataQuery *_query;
    NSMutableDictionary *_access;
    NSMutableSet *_selected;
    NSArray *_batch;
    NSMutableArray *_failed;
    NSUInteger _cursor;
}
- (BOOL)cloud { return _folder&& ![_folder hasPrefix:localRoot()]; }
- (void)pinFolder {
    MPPinFolder(_folder,![Prefs()[@"pinnedFolders"] containsObject:_folder]); [self buttons];
}
- (void)editGroup {
    MPEditLocal(self,_folder,YES,^{ [self.navigationController popViewControllerAnimated:YES]; });
}
- (void)continueGroup { if(_resumeKey.length) MPReadLocal(self,_resumeKey); }
- (void)groupHeader {
    if(!_folder||self.cloud||[_folder isEqual:localRoot()]) return;
    NSDictionary *summary=MPGroupSummary(_folder,_rows,Store.state[@"progress"]);
    _resumeKey=summary[@"resume"];
    if(!_resumeKey.length) { self.tableView.tableHeaderView=nil; return; }
    UIView *box=[[UIView alloc] initWithFrame:CGRectMake(0,0,self.tableView.bounds.size.width,104)];
    UIButton *resume=Button(L(@"Continue reading",@"Continuar lendo"),self,@selector(continueGroup));
    resume.frame=CGRectMake(28,18,212,58); resume.backgroundColor=Accent(); resume.layer.cornerRadius=9;
    [resume setTitleColor:Dark()?UIColor.blackColor:UIColor.whiteColor forState:UIControlStateNormal];
    UILabel *label=[[UILabel alloc] initWithFrame:CGRectMake(260,16,MAX(40,box.bounds.size.width-290),66)];
    label.autoresizingMask=UIViewAutoresizingFlexibleWidth; label.textColor=Ink(); label.numberOfLines=2;
    label.text=[NSString stringWithFormat:L(@"%@ of %@ read\n%@",@"%@ de %@ lidos\n%@"),summary[@"read"],summary[@"count"],
        [_resumeKey hasPrefix:@"dir:"]?L(@"Images",@"Imagens"):_resumeKey.lastPathComponent];
    [box addSubview:resume]; [box addSubview:label]; self.tableView.tableHeaderView=box;
}
- (void)buttons {
    NSMutableArray *items=[NSMutableArray array];
    if(_batch) {
        UIBarButtonItem *stop=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancelBatch)];
        [items addObject:stop];
    } else if(_selected) {
        NSString *title=[NSString stringWithFormat:L(@"Import (%lu)",@"Importar (%lu)"),(unsigned long)_selected.count];
        UIBarButtonItem *go=[[UIBarButtonItem alloc] initWithTitle:title style:UIBarButtonItemStyleDone target:self action:@selector(importSelected)];
        go.enabled=_selected.count>0;
        [items addObject:go];
        [items addObject:[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(selectFiles)]];
    } else {
        [items addObject:[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(refresh)]];
        if(self.cloud) {
            [items addObject:[[UIBarButtonItem alloc] initWithTitle:L(@"Select",@"Selecionar") style:UIBarButtonItemStylePlain target:self action:@selector(selectFiles)]];
            [items addObject:[[UIBarButtonItem alloc] initWithTitle:L(@"Import file…",@"Importar arquivo…") style:UIBarButtonItemStylePlain target:self action:@selector(pick)]];
            if(![_folder isEqual:cloudRoot()]) {
                NSString *pin=[Prefs()[@"pinnedFolders"] containsObject:_folder]?L(@"Unpin",@"Desafixar"):L(@"Pin to Library",@"Fixar na Biblioteca");
                [items addObject:[[UIBarButtonItem alloc] initWithTitle:pin style:UIBarButtonItemStylePlain target:self action:@selector(pinFolder)]];
            }
        } else if([_folder.stringByDeletingLastPathComponent isEqual:localRoot()]) {
            [items addObject:[[UIBarButtonItem alloc] initWithTitle:L(@"Edit group",@"Editar grupo") style:UIBarButtonItemStylePlain target:self action:@selector(editGroup)]];
        } else if(!_folder&&_recent.count) {
            [items addObject:[[UIBarButtonItem alloc] initWithTitle:L(@"Clear recents",@"Limpar recentes") style:UIBarButtonItemStylePlain target:self action:@selector(clearHistory)]];
        }
    }
    self.navigationItem.rightBarButtonItems=items;
}
- (void)clearHistory {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:L(@"Clear recent files?",@"Limpar arquivos recentes?") message:L(@"Your files and reading positions will be kept.",@"Seus arquivos e posições de leitura serão mantidos.") preferredStyle:UIAlertControllerStyleAlert];
    a.view.tintColor=Swatch([Prefs()[@"accent"] unsignedIntegerValue],NO);
    [a addAction:[UIAlertAction actionWithTitle:L(@"Cancel",@"Cancelar") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"Clear",@"Limpar") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action){
        if(![Store clearFileRecents]) Alert(self,self.title,Reason(-14));
        [self refresh];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)selectFiles {
    _download++; self.navigationItem.prompt=nil;
    _selected=_selected?nil:[NSMutableSet set];
    [self buttons]; [self.tableView reloadData];
}
- (void)importSelected {
    NSMutableArray *files=[NSMutableArray array];
    for(NSDictionary *row in _rows) if([_selected containsObject:row[@"path"]]&&![row[@"dir"] boolValue]) [files addObject:row];
    if(!files.count) { [self selectFiles]; return; }
    _batch=files; _failed=[NSMutableArray array]; _cursor=0; _importing=YES;
    [self buttons]; [self advance];
}
- (void)cancelBatch {
    if(!_batch) return;
    _download++;
    _batch=nil; _selected=nil; _importing=NO;
    self.navigationItem.prompt=nil;
    [self buttons]; [self refresh];
}
- (void)advance {
    if(_cursor>=_batch.count) {
        NSString *summary=[NSString stringWithFormat:L(@"Copied to On this iPad: %lu of %lu",@"Copiados para Neste iPad: %lu de %lu"),(unsigned long)(_cursor-_failed.count),(unsigned long)_cursor];
        if(_failed.count) summary=[summary stringByAppendingFormat:L(@"\n\nFailed:\n%@",@"\n\nFalhas:\n%@"),[_failed componentsJoinedByString:@"\n"]];
        [self cancelBatch];
        Alert(self,L(@"Import",@"Importação"),summary); return;
    }
    NSDictionary *row=_batch[_cursor];
    self.navigationItem.prompt=[NSString stringWithFormat:@"%lu / %lu  ·  %@",(unsigned long)_cursor+1,(unsigned long)_batch.count,[row[@"path"] lastPathComponent]];
    NSUInteger token=++_download;
    if([row[@"pending"] boolValue]) [self download:row[@"path"] token:token attempt:0];
    else [self copyNext:row[@"path"] token:token];
}
- (void)copyNext:(NSString *)path token:(NSUInteger)token {
    NSString *folder=localRoot();
    __weak MPBrowser *weak=self;
    dispatch_async(fileWork(),^{ @autoreleasepool {
        NSInteger status=0;
        BOOL success=(MPIsPDF(path)?MPPDFCover(path,&status):FileThumbnail(path))&&MPImport(path,folder)!=nil;
        dispatch_async(dispatch_get_main_queue(),^{
            MPBrowser *vc=weak;
            if(!vc||token!=vc->_download||!vc->_batch) return;
            if(!success) [vc->_failed addObject:status?[NSString stringWithFormat:@"%@ — %@",path.lastPathComponent,Reason(status)]:path.lastPathComponent];
            vc->_cursor++; [vc advance];
        });
    }});
}
- (void)discover {
    if(!self.cloud||_query) return;
    if(!_access) _access=[NSMutableDictionary dictionary];
    _query=[NSMetadataQuery new];
    _query.searchScopes=@[NSMetadataQueryUbiquitousDocumentsScope,NSMetadataQueryUbiquitousDataScope,NSMetadataQueryAccessibleUbiquitousExternalDocumentsScope];
    _query.predicate=[NSPredicate predicateWithFormat:@"%K LIKE %@",NSMetadataItemFSNameKey,@"*"];
    for(NSString *notification in @[NSMetadataQueryDidFinishGatheringNotification,NSMetadataQueryDidUpdateNotification])
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(metadata:) name:notification object:_query];
    [_query startQuery];
}
- (void)metadata:(NSNotification *)note {
    if(_importing||_selected||!self.view.window) return;
    [self refresh];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _covers=[NSOperationQueue new]; _covers.maxConcurrentOperationCount=1;
    [self buttons];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(active:) name:UIApplicationDidBecomeActiveNotification object:nil];
}
- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self]; [_query stopQuery];
    for(NSURL *url in _access.allValues) [url stopAccessingSecurityScopedResource];
    [_covers cancelAllOperations];
}
- (void)active:(NSNotification *)note { if(self.view.window&&!_importing) [self refresh]; }
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self buttons]; [self discover]; [self refresh]; }
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if(_query) {
        [NSNotificationCenter.defaultCenter removeObserver:self name:nil object:_query];
        [_query stopQuery]; _query=nil;
    }
    if(_batch) [self cancelBatch];
    _download++; [_covers cancelAllOperations];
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
               ![path hasPrefix:[localRoot() stringByAppendingString:@"/"]]&&![path hasPrefix:[cloudRoot().stringByDeletingLastPathComponent stringByAppendingString:@"/"]]) continue;
            [recent addObject:@{@"path":path,@"sequence":@(dir)}];
        }
        _recent=recent; [self buttons]; [self.tableView reloadData]; return;
    }
    if(!_rows.count) [self message:L(@"Loading…",@"Carregando…")];
    NSString *path=_folder;
    BOOL cloud=self.cloud;
    NSMutableArray *indexed=[NSMutableArray array];
    if(_query) {
        [_query disableUpdates];
        NSUInteger total=_query.resultCount;
        for(NSUInteger index=0;index<total;index++) {
            NSMetadataItem *item=[_query resultAtIndex:index];
            NSURL *url=[item valueForAttribute:NSMetadataItemURLKey];
            if(!url.isFileURL||(!MPImage(url.path)&&!MPBookFile(url.path))) continue;
            NSString *key=cloudPath(url.path);
            if(![key hasPrefix:[cloudRoot().stringByDeletingLastPathComponent stringByAppendingString:@"/"]]) continue;
            if(!_access[key]&&[url startAccessingSecurityScopedResource]) _access[key]=url;
            [indexed addObject:key];
        }
        [_query enableUpdates];
    }
    __weak MPBrowser *weak=self;
    dispatch_async(fileWork(),^{ @autoreleasepool {
        NSArray *rows=cloud?cloudRows(path,indexed):MPFolder(path);
        NSUInteger count=0;
        for(NSDictionary *row in rows)
            if(![row[@"dir"] boolValue]&&![row[@"pending"] boolValue]&&MPImage(row[@"path"])) count++;
        dispatch_async(dispatch_get_main_queue(),^{
            MPBrowser *vc=weak; if(!vc||token!=vc->_generation) return;
            vc->_rows=rows; vc->_images=count; [vc groupHeader];
            [vc message:rows.count?@"":cloud?L(@"No iCloud files visible. Try Import file… above.",@"Nenhum arquivo visível no iCloud. Tente Importar arquivo… acima."):rows?L(@"No supported files here.",@"Nenhum arquivo compatível aqui."):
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
    NSArray *types=@[@"io.github.mangapadplus.cbz",@"public.zip-archive",@"com.adobe.pdf",@"public.image",@"public.data"];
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
    BOOL valid=url.isFileURL&&(MPBookFile(path)||MPImage(path));
    NSString *bad=L(@"Choose a CBZ, ZIP, PDF or supported image. The first page must be readable.",@"Escolha um CBZ, ZIP, PDF ou imagem compatível. A primeira página precisa estar legível.");
    NSString *failed=L(@"Could not copy the file. Check permissions and free space.",@"Não foi possível copiar o arquivo. Confira as permissões e o espaço livre.");
    __weak MPBrowser *weak=self;
    dispatch_async(fileWork(),^{ @autoreleasepool {
        BOOL scoped=[url startAccessingSecurityScopedResource];
        NSInteger status=0;
        BOOL readable=valid&&(MPIsPDF(path)?MPPDFCover(path,&status):FileThumbnail(path))!=nil;
        NSString *dest=readable?MPImport(path,folder):nil;
        if(scoped) [url stopAccessingSecurityScopedResource];
        dispatch_async(dispatch_get_main_queue(),^{[weak finishImport:dest error:readable?failed:status?Reason(status):bad];});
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
            if(vc->_batch) {
                if(ready) [vc copyNext:path token:token];
                else { [vc->_failed addObject:path.lastPathComponent]; vc->_cursor++; [vc advance]; }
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
    return _folder?(s?_rows.count:(_images&&!_selected?1:0)):(s?_recent.count:4);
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
            c.textLabel.text=@[L(@"On this iPad",@"Neste iPad"),@"iCloud Drive",L(@"Import file…",@"Importar arquivo…"),L(@"Send files from your PC",@"Enviar arquivos do PC")][ip.row];
            c.detailTextLabel.text=@[localRoot(),L(@"Browse iCloud folders",@"Explorar pastas do iCloud"),L(@"Copy a CBZ, ZIP, PDF or image to this iPad",@"Copiar CBZ, ZIP, PDF ou imagem para este iPad"),L(@"Transfer over Wi-Fi using a browser",@"Transferir por Wi-Fi usando o navegador")][ip.row];
        } else {
            c.textLabel.text=[NSString stringWithFormat:L(@"Read images in this folder (%lu)",@"Ler imagens desta pasta (%lu)"),(unsigned long)_images];
            c.detailTextLabel.text=[_folder.lastPathComponent stringByAppendingString:progress(_folder,YES)];
        }
        return c;
    }
    c.textLabel.text=row[@"label"]?:path.lastPathComponent;
    if(_selected) {
        c.accessoryType=[_selected containsObject:path]?UITableViewCellAccessoryCheckmark:UITableViewCellAccessoryNone;
        if(directory) c.textLabel.textColor=Muted();
    }
    if(directory) { c.detailTextLabel.text=L(@"Folder",@"Pasta"); return c; }
    if(pending) { c.detailTextLabel.text=L(@"↓  Download from iCloud",@"↓  Baixar do iCloud"); return c; }
    NSString *detail=_folder?MPSize([row[@"size"] unsignedLongLongValue]):path.stringByDeletingLastPathComponent.lastPathComponent;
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
        else if(ip.row==3) [self.navigationController pushViewController:MPTransferScreen(localRoot()) animated:YES];
        else [self browse:ip.row?cloudRoot():localRoot() title:ip.row?@"iCloud Drive":L(@"On this iPad",@"Neste iPad")];
        return;
    }
    NSDictionary *row=(_folder?_rows:_recent)[ip.row];
    NSString *path=row[@"path"];
    if(_selected) {
        if([row[@"dir"] boolValue]) return;
        if([_selected containsObject:path]) [_selected removeObject:path]; else [_selected addObject:path];
        [self buttons];
        [tv cellForRowAtIndexPath:ip].accessoryType=[_selected containsObject:path]?UITableViewCellAccessoryCheckmark:UITableViewCellAccessoryNone;
        return;
    }
    if([row[@"dir"] boolValue]) [self browse:path title:row[@"label"]?:path.lastPathComponent];
    else if([row[@"pending"] boolValue]) {
        self.navigationItem.prompt=L(@"Downloading from iCloud…",@"Baixando do iCloud…");
        [self download:path token:_download attempt:0];
    } else if([row[@"sequence"] boolValue]) [self read:path sequence:YES start:nil];
    else [self openEntry:path];
}
@end

UIViewController *MPFolderScreen(NSString *path) {
    MPBrowser *vc=[[MPBrowser alloc] initWithStyle:UITableViewStyleGrouped];
    vc.folder=path; vc.title=path.lastPathComponent;
    return vc;
}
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

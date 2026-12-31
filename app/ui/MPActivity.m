#import "MPUI.h"

NSString *DownloadStatus(NSDictionary *job) {
    if([job[@"done"] boolValue]) return L(@"↓ Saved",@"↓ Baixado");
    if(job[@"error"]) return L(@"Failed",@"Falhou");
    if(Downloads.paused) return L(@"Paused",@"Pausado");
    if([job[@"active"] boolValue]) return job[@"total"]?[NSString stringWithFormat:@"↓ %@ / %@",job[@"page"],job[@"total"]]:L(@"Starting…",@"Iniciando…");
    return L(@"Queued",@"Na fila");
}
static UIBarButtonItem *action(NSString *name,id target,SEL selector) {
    return [[UIBarButtonItem alloc] initWithTitle:name style:UIBarButtonItemStylePlain target:target action:selector];
}
static NSString *byline(NSDictionary *row) {
    NSDictionary *ch=row[@"chapter"];
    return [NSString stringWithFormat:@"%@  ·  %@  %@  %@",Site(ch[@"kind"]),[MPText(ch[@"lang"]) uppercaseString],MPText(ch[@"group"]),MPDay(MPText(ch[@"readableAt"]))];
}
static UITableViewCell *cell(UITableView *tv) {
    UITableViewCell *c=[tv dequeueReusableCellWithIdentifier:@"activity"];
    if(!c) c=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"activity"];
    StyleCell(c); c.accessoryView=nil; c.accessoryType=0; c.detailTextLabel.numberOfLines=2;
    return c;
}

@interface MPDownloadScreen : MPTable
@end
@implementation MPDownloadScreen {
    NSMutableArray *_groups,*_names;
    NSMutableSet *_selected;
    UILongPressGestureRecognizer *_hold;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.title=L(@"Downloads",@"Downloads"); self.tableView.rowHeight=76;
    _hold=[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(held:)];
    [self.tableView addGestureRecognizer:_hold];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(changed:) name:@"MPDownloadsChanged" object:Downloads];
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [Downloads recount]; [self refresh]; }
- (void)changed:(NSNotification *)note { if(self.view.window&&!self.tableView.editing) [self refresh]; }
- (void)refresh {
    NSMutableArray *waiting=[NSMutableArray array],*failed=[NSMutableArray array];
    _groups=[NSMutableArray arrayWithObjects:waiting,failed,nil];
    _names=[NSMutableArray arrayWithObjects:L(@"Queue",@"Fila"),L(@"Failed",@"Falhas"),nil];
    NSMutableDictionary *stored=[NSMutableDictionary dictionary];
    for(NSDictionary *job in Downloads.jobs) {
        if(![job[@"done"] boolValue]) { [(job[@"error"]?failed:waiting) addObject:job]; continue; }
        NSDictionary *book=job[@"book"];
        NSString *key=MPEdition(book);
        if(!stored[key]) {
            stored[key]=[NSMutableArray array]; [_groups addObject:stored[key]];
            [_names addObject:[NSString stringWithFormat:@"%@ · %@",book[@"title"],Site(book[@"source"])]];
        }
        [stored[key] addObject:job];
    }
    for(NSInteger i=2;i<_groups.count;i++) {
        NSMutableArray *group=_groups[i];
        NSArray *rows=[Downloads saved:[group firstObject][@"book"]];
        [group removeAllObjects];
        for(NSDictionary *ch in rows) [group addObject:[Downloads job:ch]];
    }
    self.tableView.userInteractionEnabled=!Downloads.removing;
    self.navigationItem.leftBarButtonItem=nil;
    self.navigationItem.hidesBackButton=_selected!=nil;
    if(_selected) {
        self.navigationItem.leftBarButtonItem=action(L(@"Cancel",@"Cancelar"),self,@selector(cancelSelection));
        UIBarButtonItem *del=action([NSString stringWithFormat:L(@"Delete (%lu)",@"Apagar (%lu)"),(unsigned long)_selected.count],self,@selector(deleteSelected));
        del.enabled=_selected.count&&!Downloads.removing;
        self.navigationItem.rightBarButtonItems=@[del];
        self.navigationItem.prompt=Downloads.removing?L(@"Removing…",@"Apagando…"):L(@"Select chapters to delete",@"Selecione capítulos para apagar");
        [self.tableView reloadData]; return;
    }
    self.navigationItem.prompt=Downloads.diskError?Reason(-14):[NSString stringWithFormat:L(@"Storage used · %@",@"Espaço usado · %@"),MPSize(Downloads.downloadBytes)];
    UIBarButtonItem *pause=action(Downloads.paused?L(@"Resume",@"Retomar"):L(@"Pause",@"Pausar"),self,@selector(pause));
    pause.enabled=waiting.count||Downloads.paused||Downloads.diskError;
    UIBarButtonItem *retry=action(L(@"Retry failed",@"Repetir falhas"),self,@selector(retry)); retry.enabled=failed.count>0;
    UIBarButtonItem *del=action(L(@"Delete…",@"Apagar…"),self,@selector(beginSelection));
    del.enabled=Downloads.jobs.count&&!Downloads.removing;
    self.navigationItem.rightBarButtonItems=@[del,pause,retry];
    [self.tableView reloadData];
}
- (void)beginSelection {
    if(Downloads.removing) return;
    _selected=[NSMutableSet set]; [self refresh];
}
- (void)cancelSelection { _selected=nil; [self refresh]; }
- (void)held:(UILongPressGestureRecognizer *)press {
    if(press.state!=UIGestureRecognizerStateBegan||Downloads.removing) return;
    NSIndexPath *ip=[self.tableView indexPathForRowAtPoint:[press locationInView:self.tableView]];
    if(!ip) return;
    if(!_selected) _selected=[NSMutableSet set];
    [_selected addObject:MPDownloadKey(_groups[ip.section][ip.row][@"chapter"])];
    [self refresh];
}
- (void)deleteSelected {
    NSMutableArray *jobs=[NSMutableArray array];
    for(NSDictionary *j in Downloads.jobs) if([_selected containsObject:MPDownloadKey(j[@"chapter"])]) [jobs addObject:j];
    if(jobs.count) [self confirmJobs:jobs];
}
- (void)pause { [Downloads pause:!Downloads.paused]; }
- (void)retry { [Downloads retry:nil]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return _groups.count; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)i { return [_groups[i] count]; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)i {
    return [_groups[i] count]?[NSString stringWithFormat:@"%@ (%lu)",_names[i],(unsigned long)[_groups[i] count]]:nil;
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)i {
    return i==0&&!Downloads.jobs.count?L(@"Open a series and tap Download… to save chapters here.",@"Abra uma série e toque em Baixar… para salvar capítulos aqui."):nil;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *job=_groups[ip.section][ip.row];
    UITableViewCell *c=cell(tv);
    c.textLabel.text=[NSString stringWithFormat:@"%@ · %@",job[@"book"][@"title"],ChapterTitle(job[@"chapter"])];
    c.detailTextLabel.text=job[@"error"]?Reason([job[@"error"] integerValue]):byline(job);
    if(_selected) {
        BOOL checked=[_selected containsObject:MPDownloadKey(job[@"chapter"])];
        c.textLabel.text=[(checked?@"☑  ":@"☐  ") stringByAppendingString:c.textLabel.text];
        if(checked) { c.textLabel.textColor=Accent(); c.accessoryType=UITableViewCellAccessoryCheckmark; }
        return c;
    }
    UILabel *label=[UILabel new]; label.textColor=Accent(); label.font=[UIFont boldSystemFontOfSize:14];
    label.text=ip.section>=2?MPSize([job[@"bytes"] unsignedLongLongValue]):DownloadStatus(job);
    [label sizeToFit]; c.accessoryView=label;
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *job=_groups[ip.section][ip.row];
    if(_selected) {
        NSString *key=MPDownloadKey(job[@"chapter"]);
        if([_selected containsObject:key]) [_selected removeObject:key]; else [_selected addObject:key];
        [self refresh]; return;
    }
    if([job[@"done"] boolValue]) {
        [self presentViewController:Reader(job[@"book"],[Downloads saved:job[@"book"]],job[@"chapter"]) animated:YES completion:nil];
    } else if(job[@"error"]) [Downloads retry:job];
    else [self confirm:job];
}
- (void)confirm:(NSDictionary *)job { [self confirmJobs:@[job]]; }
- (void)confirmJobs:(NSArray *)jobs {
    unsigned long long bytes=0;
    for(NSDictionary *job in jobs) bytes+=[job[@"bytes"] unsignedLongLongValue];
    NSDictionary *first=jobs.firstObject;
    NSString *title=jobs.count==1?[NSString stringWithFormat:@"%@ · %@",first[@"book"][@"title"],ChapterTitle(first[@"chapter"])]:
        [NSString stringWithFormat:L(@"Delete %lu chapters?",@"Apagar %lu capítulos?"),(unsigned long)jobs.count];
    NSString *message=[NSString stringWithFormat:L(@"Remove selected downloads (%@) and cancel any selected transfers? Your library and progress will be kept.",@"Apagar os downloads selecionados (%@) e cancelar as transferências selecionadas? Sua biblioteca e seu progresso serão mantidos."),MPSize(bytes)];
    UIAlertController *a=[UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    a.view.tintColor=Swatch([Prefs()[@"accent"] unsignedIntegerValue],NO);
    [a addAction:[UIAlertAction actionWithTitle:L(@"Delete",@"Apagar") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x){
        [Downloads removeJobs:jobs completion:^(NSUInteger failed){
            [self cancelSelection];
            if(failed||Downloads.diskError) Alert(self,self.title,L(@"Some changes could not be saved. Check Downloads.",@"Não foi possível salvar todas as alterações. Confira os downloads."));
        }];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"Keep",@"Manter") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (BOOL)tableView:(UITableView *)tv canEditRowAtIndexPath:(NSIndexPath *)ip { return !_selected&&!Downloads.removing; }
- (void)tableView:(UITableView *)tv commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *job=_groups[ip.section][ip.row];
    [tv setEditing:NO animated:YES]; [self confirm:job];
}
- (void)tableView:(UITableView *)tv didEndEditingRowAtIndexPath:(NSIndexPath *)ip { [self refresh]; }
@end

@interface MPUpdateScreen : MPTable
@end
@implementation MPUpdateScreen
- (instancetype)initWithStyle:(UITableViewStyle)style {
    if((self=[super initWithStyle:style]))
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(changed:) name:@"MPUpdatesChanged" object:Updates];
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)viewDidLoad {
    [super viewDidLoad]; self.tableView.rowHeight=74;
    self.refreshControl=[UIRefreshControl new];
    [self.refreshControl addTarget:self action:@selector(check) forControlEvents:UIControlEventValueChanged];
    self.navigationItem.leftBarButtonItem=action(L(@"Downloads",@"Downloads"),self,@selector(downloads));
    self.navigationItem.rightBarButtonItems=@[action(L(@"Check now",@"Verificar agora"),self,@selector(check)),action(L(@"Clear",@"Limpar"),self,@selector(clear))];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [Updates read]; [self changed:nil]; }
- (void)downloads { [self.navigationController pushViewController:DownloadScreen() animated:YES]; }
- (void)check { [Updates check:YES]; }
- (void)clear {
    Choose(self,L(@"Clear the updates list?",@"Limpar lista de atualizações?"),@[L(@"Clear",@"Limpar")],^(NSUInteger i){ [Updates clear]; });
}
- (void)changed:(NSNotification *)note {
    NSInteger unseen=[Prefs()[@"unseen"] integerValue];
    if(unseen&&self.isViewLoaded&&self.view.window&&self.navigationController.topViewController==self) { [Updates read]; return; }
    self.navigationController.tabBarItem.badgeValue=unseen?@(unseen).stringValue:nil;
    if(!self.isViewLoaded) return;
    ((UIBarButtonItem *)self.navigationItem.rightBarButtonItems.firstObject).enabled=!Updates.checking;
    if(!Updates.checking) [self.refreshControl endRefreshing];
    NSTimeInterval stamp=[Prefs()[@"lastCheck"] doubleValue];
    NSString *date=stamp?MPTime(stamp):@"—";
    NSString *status=[L(@"Last check · ",@"Última verificação · ") stringByAppendingString:date];
    if(Updates.total) status=[status stringByAppendingFormat:L(@"  ·  %lu new",@"  ·  %lu novos"),(unsigned long)Updates.found];
    if(Updates.failures) status=[status stringByAppendingFormat:L(@"  ·  %lu failed",@"  ·  %lu falhas"),(unsigned long)Updates.failures];
    self.navigationItem.prompt=Updates.checking?[NSString stringWithFormat:
        L(@"Checking %lu of %lu…",@"Verificando %lu de %lu…"),(unsigned long)Updates.position,(unsigned long)Updates.total]:status;
    [self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)i { return [Store.state[@"updates"] count]; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)i {
    return [Store.state[@"updates"] count]?nil:L(@"No new chapters. The first check for each saved edition sets its starting point.",@"Nenhum capítulo novo. A primeira verificação de cada edição salva define o ponto de partida.");
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *row=Store.state[@"updates"][ip.row];
    UITableViewCell *c=cell(tv);
    c.textLabel.text=[NSString stringWithFormat:@"%@ · %@",row[@"book"][@"title"],ChapterTitle(row[@"chapter"])];
    c.detailTextLabel.text=byline(row); c.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *row=Store.state[@"updates"][ip.row],*book=row[@"book"],*ch=row[@"chapter"];
    if([ch[@"externalURL"] length]) { Website(book[@"source"]); return; }
    NSMutableArray *feed=[[Store listForKey:BookID(book)] mutableCopy]?:[NSMutableArray array];
    if(![[feed valueForKey:@"ident"] containsObject:ch[@"ident"]]) [feed addObject:ch];
    [self presentViewController:Reader(book,MPSorted(feed),ch) animated:YES completion:nil];
}
@end
UIViewController *DownloadScreen(void) { return [[MPDownloadScreen alloc] initWithStyle:UITableViewStyleGrouped]; }
UIViewController *UpdateScreen(void) { return [[MPUpdateScreen alloc] initWithStyle:UITableViewStyleGrouped]; }

#import "MPUI.h"
@interface MPSeries : MPTable
@property(copy) NSDictionary *book;
@property(copy) NSString *libraryKey;
@end

@implementation MPSeries {
    MPTask *_detail,*_feed;
    __weak UIImageView *_coverView;
    NSMutableArray *_chapters;
    NSArray *_visible,*_offline;
    NSString *_lang;
    NSInteger _failure,_page;
    BOOL _loading,_expanded,_selecting;
    NSMutableSet *_selection;
    UIBarButtonItem *_editionsButton;
}
- (NSString *)sid {return _book[@"source"];}
- (void)viewDidLoad {
    [super viewDidLoad];
    _chapters=[NSMutableArray array]; self.tableView.rowHeight=64;
    if(!_libraryKey) _libraryKey=BookID(_book);
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:L(@"Editions",@"Edições") style:UIBarButtonItemStylePlain target:self action:@selector(editions)];
    _editionsButton=self.navigationItem.rightBarButtonItem;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(changed:) name:@"MPDownloadsChanged" object:Downloads];
    __weak MPSeries *weak=self;
    _detail=[[Sources provider:self.sid] request:MPDetails value:_book[@"ident"] order:nil page:1 language:nil reply:^(id value,NSInteger e){
        MPSeries *vc=weak; if(!vc||e) return;
        NSMutableDictionary *merged=[vc.book mutableCopy];
        for(NSString *k in value) if(![value[k] isEqual:@""]) merged[k]=value[k];
        vc.book=merged; [vc header];
    }];
    if([self saved]) {
        _offline=[Store listForKey:BookID(_book)];
        _visible=[_offline.reverseObjectEnumerator allObjects];
    }
    if(!_offline.count) _offline=[Downloads saved:_book];
    _visible=[_offline.reverseObjectEnumerator allObjects];
    [self loadPage:1];
}
- (void)changed:(NSNotification *)note {
    if(!self.view.window||self.tableView.editing) return;
    for(NSIndexPath *ip in self.tableView.indexPathsForVisibleRows) if(ip.row<_visible.count)
        [self decorate:[self.tableView cellForRowAtIndexPath:ip] chapter:_visible[ip.row]];
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_feed cancel]; [_detail cancel]; }
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self header]; [self.tableView reloadData]; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if(self.tableView.tableHeaderView.bounds.size.width!=self.view.bounds.size.width) [self header];
}
- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    [coordinator animateAlongsideTransition:nil completion:^(id context){ [self header]; }];
}
- (void)loadPage:(NSInteger)p {
    if(_loading) return;
    _page=p; _loading=YES; _failure=0; [self.tableView reloadData];
    __weak MPSeries *weak=self;
    _feed=[[Sources provider:self.sid] request:MPChapters value:_book[@"ident"] order:nil page:p language:nil reply:^(id data,NSInteger e){
        MPSeries *vc=weak; if(!vc) return;
        vc->_loading=NO; vc->_failure=e;
        NSMutableSet *known=[NSMutableSet setWithArray:[vc->_chapters valueForKey:@"ident"]];
        NSUInteger before=vc->_chapters.count;
        for(NSDictionary *ch in data[@"items"]) if(![known containsObject:ch[@"ident"]]) {
            [known addObject:ch[@"ident"]]; [vc->_chapters addObject:ch];
        }
        if([data[@"hasMore"] boolValue] && vc->_chapters.count>before && p<100) { [vc loadPage:p+1]; return; }
        if(e&&!vc->_chapters.count&&vc->_visible.count) { [vc.tableView reloadData]; return; }
        vc->_chapters=[MPSorted(vc->_chapters) mutableCopy];
        if(!e&&[vc saved]) [Store saveList:vc->_chapters key:BookID(vc.book)];
        [vc filter];
    }];
}
- (void)filter {
    NSMutableArray *filtered=[NSMutableArray array];
    NSArray *available=_chapters.count?_chapters:_offline;
    for(NSDictionary *ch in available.reverseObjectEnumerator) if(!_lang||[_lang isEqual:ch[@"lang"]]) [filtered addObject:ch];
    _visible=filtered;
    [self header]; [self.tableView reloadData];
}
- (NSDictionary *)saved {
    for(NSDictionary *row in Store.state[@"library"]) if([row[@"key"] isEqual:_libraryKey]) return row;
    return nil;
}
- (void)save {
    if([self saved]) {
        NSMutableArray *keys=[NSMutableArray arrayWithObject:_libraryKey];
        [keys addObjectsFromArray:[Sources editions:_libraryKey][@"options"]?[[Sources editions:_libraryKey][@"options"] allKeys]:@[]];
        if(![Store removeLibraryKey:_libraryKey]) { Alert(self,self.title,Reason(-14)); return; }
        ForgetCovers(keys);
        _libraryKey=BookID(_book);
        [self header]; return;
    }
    [Store.state[@"library"] insertObject:@{@"key":_libraryKey,@"kind":self.sid,@"title":_book[@"title"],@"manga":_book,@"addedAt":@([NSDate date].timeIntervalSince1970)} atIndex:0];
    if(!_failure&&!_loading) [Store saveList:_chapters key:BookID(_book)];
    [Sources select:_book forLibraryKey:_libraryKey]; [Store flush]; PinCover(_book,_coverView.image); [self header];
}
- (void)editions {
    NSMutableArray *labels=[NSMutableArray array],*records=[NSMutableArray array];
    BOOL saved=[self saved]!=nil;
    if(saved) {
        for(NSDictionary *b in [[Sources editions:_libraryKey][@"options"] allValues]) {
            [records addObject:b]; [labels addObject:[NSString stringWithFormat:@"%@ · %@",Site(b[@"source"]),b[@"title"]]];
        }
    } else {
        for(NSDictionary *row in Store.state[@"library"]) {
            [labels addObject:[NSString stringWithFormat:@"%@ · %@",row[@"title"],Site(row[@"kind"])]];
            [records addObject:row];
        }
    }
    if(!labels.count) { Alert(self,self.title,L(@"Save a series first. Then open another edition and link it here.",@"Salve uma série. Depois abra outra edição e vincule aqui.")); return; }
    Choose(self,saved?L(@"Choose edition",@"Escolher edição"):L(@"Link as an edition of…",@"Vincular como edição de…"),labels,^(NSUInteger i){
        NSDictionary *item=records[i];
        NSDictionary *target=saved?item:self.book;
        NSString *key=saved?self.libraryKey:item[@"key"];
        [Sources select:target forLibraryKey:key]; [Store flush];
        NSMutableArray *stack=[self.navigationController.viewControllers mutableCopy];
        [stack removeLastObject]; [stack addObject:Series(target,key)];
        [self.navigationController setViewControllers:stack animated:YES];
    });
}
- (NSDictionary *)resume {
    NSString *last=Store.state[@"lastKey"][BookID(_book)];
    NSDictionary *first=nil;
    for(NSDictionary *ch in _visible.reverseObjectEnumerator) {
        if(MPText(ch[@"externalURL"]).length) continue;
        if(!first) first=ch;
        if([MPKey(ch) isEqual:last]) return ch;
    }
    return first;
}
- (void)header {
    self.title=Site(self.sid);
    CGFloat width=self.tableView.bounds.size.width, w=width-248;
    UIView *v=[[UIView alloc] initWithFrame:CGRectMake(0,0,width,324)];
    UIImageView *cover=[[UIImageView alloc] initWithFrame:CGRectMake(24,20,182,270)];
    cover.contentMode=UIViewContentModeScaleAspectFill; cover.clipsToBounds=YES; cover.layer.cornerRadius=6;
    _coverView=cover; cover.backgroundColor=Panel(); Cover(cover,_book); [v addSubview:cover];
    UILabel *name=[[UILabel alloc] initWithFrame:CGRectMake(228,12,w,65)];
    name.textColor=Ink(); name.font=[UIFont boldSystemFontOfSize:24]; name.numberOfLines=2; name.text=_book[@"title"]; [v addSubview:name];
    UILabel *by=[[UILabel alloc] initWithFrame:CGRectMake(228,78,w,24)];
    NSString *status=MPText(_book[@"status"]);
    NSDictionary *labels=@{@"ongoing":L(@"Ongoing",@"Em publicação"),@"completed":L(@"Completed",@"Concluída"),
        @"hiatus":L(@"On hiatus",@"Em pausa"),@"cancelled":L(@"Cancelled",@"Cancelada"),@"canceled":L(@"Cancelled",@"Cancelada")};
    by.textColor=Muted(); by.text=[NSString stringWithFormat:@"%@  %@",MPText(_book[@"author"]),labels[status.lowercaseString]?:status]; [v addSubview:by];
    UILabel *desc=[[UILabel alloc] initWithFrame:CGRectMake(228,106,w,90)];
    desc.textColor=Ink(); desc.text=MPText(_book[@"desc"]); desc.numberOfLines=_expanded?0:4;
    CGFloat height=_expanded?MAX(90,ceil([desc sizeThatFits:CGSizeMake(w,CGFLOAT_MAX)].height)):90;
    desc.frame=CGRectMake(228,106,w,height);
    desc.userInteractionEnabled=YES; [desc addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(expand)]];
    [v addSubview:desc];
    CGFloat y=120+height;
    UIButton *start=Button(Store.state[@"lastKey"][BookID(_book)]?L(@"Continue",@"Continuar"):L(@"Start reading",@"Ler"),self,@selector(read));
    start.enabled=[self resume]!=nil;
    start.frame=CGRectMake(228,y,160,46); start.layer.cornerRadius=6; start.backgroundColor=Accent();
    [start setTitleColor:(Dark()?UIColor.blackColor:UIColor.whiteColor) forState:UIControlStateNormal]; start.alpha=start.enabled?1:.4;
    UIButton *save=Button([self saved]?L(@"✓ In library",@"✓ Na biblioteca"):L(@"+ Add to library",@"+ Biblioteca"),self,@selector(save));
    save.frame=CGRectMake(394,y,176,46);
    UIButton *lang=Button(_lang.uppercaseString?:L(@"All languages",@"Todos os idiomas"),self,@selector(languages));
    lang.frame=CGRectMake(580,y,width-604,46);
    UIButton *link=Button(L(@"Open website",@"Abrir site"),self,@selector(open));
    link.frame=CGRectMake(228,y+50,160,42);
    UIButton *download=Button(L(@"Download…",@"Baixar…"),self,@selector(batch));
    download.frame=CGRectMake(394,y+50,176,42);
    UIButton *queue=Button(@"Downloads",self,@selector(queue));
    queue.frame=CGRectMake(580,y+50,width-604,42);
    for(UIButton *b in @[start,save,lang,link,download,queue]) [v addSubview:b];
    v.frame=CGRectMake(0,0,width,y+108); self.tableView.tableHeaderView=v;
}
- (void)queue { [self.navigationController pushViewController:DownloadScreen() animated:YES]; }
- (void)enqueue:(NSArray *)chapters {
    NSUInteger n=[Downloads add:chapters book:_book];
    if(!n||Downloads.diskError) Alert(self,self.title,Downloads.diskError?Reason(-14):L(@"No eligible chapters. Check the source and download queue.",@"Nenhum capítulo disponível. Confira a fonte e a fila de downloads."));
    else [self queue];
}
- (void)selecting:(BOOL)on {
    _selecting=on; _selection=[NSMutableSet set];
    self.navigationItem.leftBarButtonItem=on?[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancelSelection)]:nil;
    self.navigationItem.rightBarButtonItem=on?[[UIBarButtonItem alloc] initWithTitle:L(@"Download",@"Baixar") style:UIBarButtonItemStyleDone target:self action:@selector(commitSelection)]:_editionsButton;
    [self.tableView reloadData];
}
- (void)cancelSelection { [self selecting:NO]; }
- (void)commitSelection {
    NSMutableArray *rows=[NSMutableArray array];
    for(NSDictionary *ch in _visible.reverseObjectEnumerator) if([_selection containsObject:MPDownloadKey(ch)]) [rows addObject:ch];
    [self selecting:NO]; if(rows.count) [self enqueue:rows];
}
- (void)batch {
    if(_selecting) { [self commitSelection]; return; }
    Choose(self,L(@"Download chapters",@"Baixar capítulos"),@[L(@"Select chapters",@"Selecionar capítulos"),L(@"Next 5 unread",@"Próximos 5 não lidos"),L(@"Next 20 unread",@"Próximos 20 não lidos"),L(@"All unread",@"Todos os não lidos")],^(NSUInteger i){
        if(!i) { [self selecting:YES]; return; }
        NSMutableArray *rows=[NSMutableArray array];
        NSUInteger limit=i==1?5:i==2?20:self->_visible.count;
        for(NSDictionary *ch in self->_visible.reverseObjectEnumerator) {
            if([ch[@"externalURL"] length]||[Store.state[@"progress"][MPKey(ch)][@"read"] boolValue]||[Downloads job:ch]) continue;
            [rows addObject:ch]; if(rows.count==limit) break;
        }
        if(i==3&&rows.count) {
            Choose(self,[NSString stringWithFormat:L(@"Download %lu chapters?",@"Baixar %lu capítulos?"),(unsigned long)rows.count],@[L(@"Download",@"Baixar")],^(NSUInteger n){ [self enqueue:rows]; });
        } else [self enqueue:rows];
    });
}
- (void)open { Website(self.sid); }
- (void)expand { _expanded=!_expanded; [self header]; }
- (void)languages {
    NSMutableArray *names=[NSMutableArray arrayWithObject:L(@"All languages",@"Todos os idiomas")];
    for(NSDictionary *c in (_chapters.count?_chapters:_offline)) if([c[@"lang"] length]&&![names containsObject:c[@"lang"]]) [names addObject:c[@"lang"]];
    NSMutableArray *labels=[names mutableCopy];
    for(NSUInteger i=1;i<names.count;i++) labels[i]=MPLanguageName(names[i]);
    Choose(self,self.title,labels,^(NSUInteger i){ self->_lang=i?names[i]:nil; [self filter]; });
}
- (void)read { [self openChapter:self.resume]; }
- (void)openChapter:(NSDictionary *)ch {
    if(!ch) return;
    if(MPText(ch[@"externalURL"]).length) { Alert(self,self.title,L(@"This chapter is available only from the publisher.",@"Este capítulo só está disponível na editora.")); return; }
    [self presentViewController:Reader(_book,MPSorted(_visible),ch) animated:YES completion:nil];
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)section {
    return [NSString stringWithFormat:L(@"%lu chapters",@"%lu capítulos"),(unsigned long)_visible.count];
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)section {
    return _visible.count+((_failure||_loading||!_visible.count)?1:0);
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c=[tv dequeueReusableCellWithIdentifier:@"chapter"];
    if(!c) c=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"chapter"];
    StyleCell(c); c.accessoryType=0; c.accessoryView=nil; c.detailTextLabel.text=@"";
    if(ip.row>=_visible.count) {
        c.textLabel.text=_failure?Reason(_failure):_loading?L(@"Loading chapters…",@"Carregando capítulos…"):L(@"No chapters in these languages.",@"Sem capítulos nesses idiomas.");
        c.detailTextLabel.text=_failure?L(@"Tap to retry",@"Toque para tentar de novo"):@"";
    } else {
        NSDictionary *ch=_visible[ip.row], *p=Store.state[@"progress"][MPKey(ch)];
        c.textLabel.text=ChapterTitle(ch);
        BOOL read=[p[@"read"] boolValue];
        if(read) c.textLabel.textColor=Muted();
        if([ch[@"externalURL"] length]) c.textLabel.textColor=Muted();
        NSString *progress=[p[@"c"] integerValue]>0?[NSString stringWithFormat:@"  ·  %ld / %@",(long)[p[@"p"] integerValue]+1,p[@"c"]]:@"";
        [self decorate:c chapter:ch];
        c.detailTextLabel.text=[NSString stringWithFormat:@"%@%@  %@  %@%@",read?L(@"✓ Read  ·  ",@"✓ Lido  ·  "):@"",[ch[@"lang"] uppercaseString],MPText(ch[@"group"]),MPDay(MPText(ch[@"readableAt"])),progress];
    }
    return c;
}
- (void)decorate:(UITableViewCell *)c chapter:(NSDictionary *)ch {
    NSDictionary *job=[Downloads job:ch];
    if(_selecting) c.accessoryType=[_selection containsObject:MPDownloadKey(ch)]?UITableViewCellAccessoryCheckmark:0;
    if(!job) { c.accessoryView=nil; return; }
    UILabel *label=[UILabel new]; label.font=[UIFont boldSystemFontOfSize:13]; label.textColor=Accent();
    label.text=DownloadStatus(job); [label sizeToFit]; c.accessoryView=label;
}
- (BOOL)tableView:(UITableView *)tv canEditRowAtIndexPath:(NSIndexPath *)ip {
    return !_selecting&&ip.row<_visible.count&&![_visible[ip.row][@"externalURL"] length];
}
- (void)mark:(NSInteger)row through:(BOOL)through {
    for(NSUInteger i=row;i<(through?_visible.count:row+1);i++) {
        NSDictionary *ch=_visible[i]; if([ch[@"externalURL"] length]) continue;
        NSString *key=MPKey(ch);
        NSMutableDictionary *progress=[Store.state[@"progress"][key] mutableCopy]?:[NSMutableDictionary dictionary];
        progress[@"read"]=@YES; progress[@"t"]=@([NSDate date].timeIntervalSince1970);
        if(!progress[@"p"]) { progress[@"p"]=@0; progress[@"c"]=ch[@"pages"]?:@0; }
        Store.state[@"progress"][key]=progress;
    }
    [Store changed]; [self.tableView setEditing:NO animated:YES]; [self.tableView reloadData];
}
- (NSArray *)tableView:(UITableView *)tv editActionsForRowAtIndexPath:(NSIndexPath *)ip {
    __weak MPSeries *weak=self;
    UITableViewRowAction *one=[UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal title:L(@"Mark read",@"Marcar lido") handler:^(UITableViewRowAction *a,NSIndexPath *p){[weak mark:p.row through:NO];}];
    UITableViewRowAction *through=[UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal title:L(@"Read up to here",@"Li até aqui") handler:^(UITableViewRowAction *a,NSIndexPath *p){[weak mark:p.row through:YES];}];
    one.backgroundColor=Accent();
    NSDictionary *ch=_visible[ip.row];
    if([Downloads job:ch]) return @[one,through];
    UITableViewRowAction *download=[UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal title:L(@"Download",@"Baixar") handler:^(UITableViewRowAction *a,NSIndexPath *p){
        [tv setEditing:NO animated:YES]; [weak enqueue:@[ch]];
    }];
    return @[download,one,through];
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if(_selecting&&ip.row<_visible.count) {
        NSDictionary *ch=_visible[ip.row];
        if([Downloads job:ch]||[ch[@"externalURL"] length]) return;
        NSString *key=MPDownloadKey(ch);
        if([_selection containsObject:key]) [_selection removeObject:key]; else [_selection addObject:key];
        self.navigationItem.rightBarButtonItem.title=[NSString stringWithFormat:L(@"Download (%lu)",@"Baixar (%lu)"),(unsigned long)_selection.count];
        [tv reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone]; return;
    }
    if(ip.row<_visible.count) [self openChapter:_visible[ip.row]];
    else if(_failure) [self loadPage:_page];
}
@end
UIViewController *Series(NSDictionary *book,NSString *key) {
    MPSeries *vc=[[MPSeries alloc] initWithStyle:UITableViewStylePlain];
    vc.book=book; vc.libraryKey=key; return vc;
}

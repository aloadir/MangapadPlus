#import "MPUI.h"

@interface MPCard : UICollectionViewCell
@property(strong) UIImageView *cover;
@property(strong) UILabel *name,*source,*badge;
@property(strong) NSOperation *thumbnail;
@end
@implementation MPCard
- (instancetype)initWithFrame:(CGRect)frame {
    if((self=[super initWithFrame:frame])) {
        _cover=[UIImageView new]; _cover.clipsToBounds=YES;
        _cover.layer.cornerRadius=6;
        _cover.backgroundColor=Dark()?Panel():[UIColor colorWithWhite:.91 alpha:1];
        _cover.contentMode=UIViewContentModeScaleAspectFill;
        _name=[UILabel new]; _name.textColor=Ink(); _name.font=[UIFont boldSystemFontOfSize:16]; _name.numberOfLines=2;
        _source=[UILabel new]; _source.font=[UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        _source.textColor=Accent(); _source.adjustsFontSizeToFitWidth=YES;
        _badge=[UILabel new]; _badge.font=[UIFont boldSystemFontOfSize:14];
        _badge.backgroundColor=Accent(); _badge.textColor=Dark()?UIColor.blackColor:UIColor.whiteColor;
        _badge.layer.cornerRadius=12; _badge.clipsToBounds=YES; _badge.textAlignment=NSTextAlignmentCenter;
        for(UIView *v in @[_cover,_name,_source,_badge]) [self.contentView addSubview:v];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height-65;
    _badge.frame=CGRectMake(w-48,8,40,25);
    _cover.frame=CGRectMake(0,0,w,h);
    _source.frame=CGRectMake(0,h+6,w,16);
    _name.frame=CGRectMake(0,h+24,w,40); [_name sizeToFit];
}
- (void)prepareForReuse { [super prepareForReuse]; [_thumbnail cancel]; _thumbnail=nil; Cover(_cover,nil); }
@end

@interface MPCatalogVC : UIViewController <UISearchBarDelegate,UICollectionViewDataSource,UICollectionViewDelegateFlowLayout>
@property BOOL library;
@end
@implementation MPCatalogVC {
    UICollectionView *_grid;
    UIRefreshControl *_pull;
    NSOperationQueue *_thumbnails;
    UIBarButtonItem *_continueButton;
    NSDictionary *_continueItem;
    UISearchBar *_search;
    UISegmentedControl *_sort;
    UIButton *_filter,*_status;
    UILabel *_empty;
    NSString *_source,*_query;
    NSMutableDictionary *_items,*_errors,*_more,*_requests;
    NSMutableArray *_sections;
    MPTask *_global,*_import;
    NSInteger _generation;
    BOOL _loading;
    NSUInteger _revision;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.view.backgroundColor=Canvas();
    _sections=[NSMutableArray array]; _items=[NSMutableDictionary dictionary];
    _errors=[NSMutableDictionary dictionary]; _more=[NSMutableDictionary dictionary]; _requests=[NSMutableDictionary dictionary];
    if(_library) {
        _thumbnails=[NSOperationQueue new]; _thumbnails.maxConcurrentOperationCount=1;
        _continueButton=[[UIBarButtonItem alloc] initWithTitle:L(@"Continue reading",@"Continuar lendo") style:UIBarButtonItemStylePlain target:self action:@selector(continueReading)];
        _continueButton.enabled=NO; self.navigationItem.leftBarButtonItem=_continueButton;
        self.navigationItem.rightBarButtonItems=@[
            [[UIBarButtonItem alloc] initWithTitle:L(@"Downloads",@"Downloads") style:UIBarButtonItemStylePlain target:self action:@selector(downloads)],
            [[UIBarButtonItem alloc] initWithTitle:L(@"Group files",@"Agrupar arquivos") style:UIBarButtonItemStylePlain target:self action:@selector(organize)]];
        for(NSString *name in @[@"MPUpdatesChanged",UIApplicationDidBecomeActiveNotification])
            [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(libraryChanged:) name:name object:nil];
    }
    if(!_library) {
        _search=[UISearchBar new]; _search.searchBarStyle=UISearchBarStyleMinimal;
        _search.barStyle=Dark()?UIBarStyleBlack:UIBarStyleDefault;
        _search.keyboardAppearance=Dark()?UIKeyboardAppearanceDark:UIKeyboardAppearanceLight;
        _search.placeholder=L(@"Search by title",@"Buscar por título"); _search.delegate=self;
        _search.autocapitalizationType=UITextAutocapitalizationTypeNone;
        _sort=[[UISegmentedControl alloc] initWithItems:@[L(@"Popular",@"Populares"),L(@"Latest",@"Recentes")]];
        _sort.tintColor=Accent();
        [_sort setTitleTextAttributes:@{NSForegroundColorAttributeName:Accent()} forState:UIControlStateNormal];
        [_sort setTitleTextAttributes:@{NSForegroundColorAttributeName:Dark()?UIColor.blackColor:UIColor.whiteColor} forState:UIControlStateSelected];
        _sort.selectedSegmentIndex=0;
        [_sort addTarget:self action:@selector(sortChanged) forControlEvents:UIControlEventValueChanged];
        _filter=Button(@"",self,@selector(filters)); _status=Button(@"",self,@selector(status));
        for(UIView *v in @[_search,_sort,_filter,_status]) [self.view addSubview:v];
        self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:L(@"Languages",@"Idiomas") style:UIBarButtonItemStylePlain target:self action:@selector(languages)];
        UIBarButtonItem *importButton=[[UIBarButtonItem alloc] initWithTitle:@"Cubari" style:UIBarButtonItemStylePlain target:self action:@selector(openLink)];
        UIBarButtonItem *refresh=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(refresh)];
        self.navigationItem.leftBarButtonItems=@[refresh,importButton];
    }
    UICollectionViewFlowLayout *flow=[UICollectionViewFlowLayout new];
    flow.minimumLineSpacing=18; flow.minimumInteritemSpacing=16;
    flow.sectionInset=UIEdgeInsetsMake(8,24,16,24);
    _grid=[[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:flow];
    _grid.backgroundColor=Canvas(); _grid.delegate=self; _grid.dataSource=self;
    _grid.indicatorStyle=Dark()?UIScrollViewIndicatorStyleWhite:UIScrollViewIndicatorStyleBlack;
    _grid.keyboardDismissMode=UIScrollViewKeyboardDismissModeOnDrag;
    _grid.alwaysBounceVertical=YES;
    _pull=[UIRefreshControl new];
    [_pull addTarget:self action:(_library?@selector(refreshLibrary):@selector(refresh)) forControlEvents:UIControlEventValueChanged];
    [_grid addSubview:_pull];
    [_grid registerClass:MPCard.class forCellWithReuseIdentifier:@"book"];
    [_grid registerClass:UICollectionReusableView.class forSupplementaryViewOfKind:UICollectionElementKindSectionHeader withReuseIdentifier:@"head"];
    [_grid registerClass:UICollectionReusableView.class forSupplementaryViewOfKind:UICollectionElementKindSectionFooter withReuseIdentifier:@"foot"];
    _empty=[UILabel new]; _empty.numberOfLines=0; _empty.textAlignment=NSTextAlignmentCenter;
    _empty.textColor=Muted(); _grid.backgroundView=_empty;
    [self.view addSubview:_grid];
    if(_library) [_grid addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(held:)]];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if(_library) {
        [self refreshLibrary];
    } else {
        if(_source&&![[Sources settings:_source][@"enabled"] boolValue]) _source=nil;
        NSUInteger rev=[Prefs()[@"sourceRevision"] unsignedIntegerValue];
        if(!_generation||rev!=_revision) { _revision=rev; [self reload]; }
    }
}
- (void)libraryChanged:(NSNotification *)note { if(self.view.window) [self refreshLibrary]; }
- (void)refreshLibrary {
    NSInteger gen=++_generation;
    __weak MPCatalogVC *weak=self;
    MPScanLibrary(^(NSArray *series,NSArray *local){
        MPCatalogVC *vc=weak;
        if(!vc||gen!=vc->_generation) return;
        [vc->_sections removeAllObjects];
        if(series.count) [vc->_sections addObject:@"library"];
        if(local.count) [vc->_sections addObject:@"imported"];
        vc->_items[@"library"]=series; vc->_items[@"imported"]=local;
        vc->_empty.text=vc->_sections.count?@"":L(@"Add a series in Browse or import a book in Files.",@"Adicione uma série em Explorar ou importe um livro em Arquivos.");
        vc->_continueItem=nil;
        for(NSDictionary *item in [series arrayByAddingObjectsFromArray:local]) {
            if([item[@"resume"] length]&&[item[@"lastRead"] doubleValue]>[vc->_continueItem[@"lastRead"] doubleValue]) vc->_continueItem=item;
        }
        [vc->_pull endRefreshing];
        vc->_continueButton.enabled=vc->_continueItem!=nil;
        [vc->_thumbnails cancelAllOperations]; [vc->_grid reloadData];
    });
}
- (void)organize { MPOrganize(self); }
- (void)continueReading {
    NSDictionary *b=_continueItem;
    if(!b) return;
    if(b[@"path"]) { MPReadLocal(self,b[@"resume"]); return; }
    NSArray *chapters=[Store listForKey:BookID(b)];
    if(!chapters.count) chapters=MPSorted([Downloads saved:b]);
    chapters=MPSorted(chapters);
    NSDictionary *resume=MPContinue(chapters,b[@"resume"],Store.state[@"progress"]);
    if(resume) {
        [self presentViewController:Reader(b,chapters,resume) animated:YES completion:nil]; return;
    }
    [self.navigationController pushViewController:Series(b,b[@"libraryKey"]) animated:YES];
}
- (void)held:(UILongPressGestureRecognizer *)gesture {
    if(gesture.state!=UIGestureRecognizerStateBegan) return;
    NSIndexPath *ip=[_grid indexPathForItemAtPoint:[gesture locationInView:_grid]];
    if(!ip) return;
    NSDictionary *b=_items[_sections[ip.section]][ip.item];
    if(b[@"images"]) { [self organize]; return; }
    if([b[@"pinned"] boolValue]) {
        Choose(self,b[@"title"],@[L(@"Unpin from Library",@"Desafixar da Biblioteca")],^(NSUInteger i){
            MPPinFolder(b[@"path"],NO); [self refreshLibrary];
        });
    } else if(b[@"path"]) {
        MPEditLocal(self,b[@"path"],[b[@"folder"] boolValue],^{ [self refreshLibrary]; });
    } else {
        Choose(self,b[@"title"],@[L(@"Remove from Library",@"Remover da Biblioteca")],^(NSUInteger i){
            if(![Store removeLibraryKey:b[@"libraryKey"]]) Alert(self,b[@"title"],Reason(-14));
            [self refreshLibrary];
        });
    }
}
- (void)localCard:(MPCard *)cell item:(NSDictionary *)b {
    Cover(cell.cover,nil);
    if(b[@"images"]) cell.source.text=[NSString stringWithFormat:L(@"%@ images",@"%@ imagens"),b[@"images"]];
    else if(b[@"folder"]) cell.source.text=[b[@"pinned"] boolValue]?@"iCloud Drive":
        [b[@"count"] integerValue]?[NSString stringWithFormat:L(@"%@ of %@ read",@"%@ de %@ lidos"),b[@"read"],b[@"count"]]:L(@"Folder",@"Pasta");
    else {
        NSDictionary *p=Store.state[@"progress"][b[@"resume"]];
        cell.source.text=p?[NSString stringWithFormat:@"%@%@ / %@",[p[@"read"] boolValue]?@"✓  ":@"",@([p[@"p"] integerValue]+1),p[@"c"]]:MPSize([b[@"size"] unsignedLongLongValue]);
    }
    NSString *path=b[@"cover"];
    if(!path.length) return;
    __weak MPCard *weak=cell;
    NSBlockOperation *work=[NSBlockOperation new];
    __weak NSOperation *token=work;
    [work addExecutionBlock:^{ @autoreleasepool {
        if(token.cancelled) return;
        UIImage *image=FileThumbnail(path);
        dispatch_async(dispatch_get_main_queue(),^{
            MPCard *card=weak;
            if(token&&card.thumbnail==token&&!token.cancelled) card.cover.image=image;
        });
    }}];
    cell.thumbnail=work; [_thumbnails addOperation:work];
}
- (BOOL)overview { return !_library&&!_source&&!_query.length; }
- (NSUInteger)columns { return MAX(1,(int)((_grid.bounds.size.width-32)/166)); }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w=self.view.bounds.size.width,h=self.view.bounds.size.height;
    _search.frame=CGRectMake(16,8,w-470,48);
    _filter.frame=CGRectMake(w-450,8,206,48);
    _sort.frame=CGRectMake(w-232,16,208,32);
    _status.frame=CGRectMake(20,56,w-40,36);
    CGFloat top=_library?0:96;
    NSUInteger oldColumns=self.columns;
    _grid.frame=CGRectMake(0,top,w,MAX(0,h-top));
    if(self.overview&&oldColumns!=self.columns) [self display];
    [_grid.collectionViewLayout invalidateLayout];
}
- (void)cancel {
    [_global cancel]; for(MPTask *t in _requests.allValues) [t cancel];
    [_requests removeAllObjects];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; [_thumbnails cancelAllOperations]; [self cancel]; [_import cancel]; }
- (void)openLink {
    if(![[Sources settings:@"cubari"][@"enabled"] boolValue]) { Alert(self,@"Cubari",Reason(-8)); return; }
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Cubari" message:L(@"Paste a gist or catbox series link with direct image pages.",@"Cole o link de uma série gist ou catbox com imagens diretas.") preferredStyle:UIAlertControllerStyleAlert];
    a.view.tintColor=Swatch([Prefs()[@"accent"] unsignedIntegerValue],NO);
    [a addTextFieldWithConfigurationHandler:^(UITextField *field){
        field.placeholder=@"https://cubari.moe/read/gist/…/";
        field.keyboardType=UIKeyboardTypeURL; field.autocapitalizationType=UITextAutocapitalizationTypeNone;
    }];
    __weak UIAlertController *input=a;
    __weak MPCatalogVC *weak=self;
    [a addAction:[UIAlertAction actionWithTitle:L(@"Open",@"Abrir") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){
        UITextField *field=input.textFields.firstObject;
        NSString *key=MPCubariKey(field.text);
        if(!key) { dispatch_async(dispatch_get_main_queue(),^{ Alert(self,@"Cubari",L(@"Invalid or unsupported link.",@"Link inválido ou incompatível.")); }); return; }
        [self->_import cancel]; self.navigationItem.prompt=L(@"Opening Cubari…",@"Abrindo Cubari…");
        self->_import=[[Sources provider:@"cubari"] request:MPDetails value:key order:nil page:1 language:nil reply:^(id book,NSInteger error){
            MPCatalogVC *vc=weak; if(!vc) return;
            vc.navigationItem.prompt=nil;
            if(!vc.view.window) return;
            if(error) Alert(vc,@"Cubari",Reason(error));
            else [vc.navigationController pushViewController:Series(book,nil) animated:YES];
        }];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"Cancel",@"Cancelar") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)downloads { [self.navigationController pushViewController:DownloadScreen() animated:YES]; }
- (void)refresh {
    for(NSString *s in Sources.ordered) if(!_source||[_source isEqual:s]) [Sources clearCache:s];
    [self reload];
}
- (void)sortChanged { _search.text=@""; [self reload]; }
- (void)searchBarSearchButtonClicked:(UISearchBar *)bar { [self reload]; }
- (void)searchBar:(UISearchBar *)bar textDidChange:(NSString *)text {
    if(!text.length&&_query.length) [self reload];
}
- (void)seeAll:(UIButton *)sender {
    _source=sender.accessibilityIdentifier;
    _search.text=@"";
    [self reload];
}
- (void)filters {
    NSMutableArray *keys=[NSMutableArray array],*names=[NSMutableArray arrayWithObject:L(@"All sources",@"Todas as fontes")];
    for(NSString *sid in Sources.ordered) if(![sid isEqual:@"cubari"]&&[[Sources settings:sid][@"enabled"] boolValue]) {
        [keys addObject:sid]; [names addObject:Site(sid)];
    }
    Choose(self,L(@"Search in",@"Buscar em"),names,^(NSUInteger i){ self->_source=i?keys[i-1]:nil; [self reload]; });
}
- (void)languages {
    if(_source&&![_source isEqual:@"md"]) {
        [self.navigationController pushViewController:Settings(_source) animated:YES]; return;
    }
    ChooseLanguages(self,^{[self reload];});
}
- (NSString *)order { return _sort.selectedSegmentIndex?@"latest":@"popular"; }
- (NSUInteger)visibleCount:(NSString *)sid {
    NSUInteger count=[_items[sid] count];
    return self.overview?MIN(self.columns,count):count;
}
- (void)display {
    NSUInteger n=0;
    for(NSString *sid in _sections) n+=[self visibleCount:sid];
    NSString *text=[NSString stringWithFormat:L(@"%lu titles",@"%lu títulos"),(unsigned long)n];
    if(_loading&&!n) text=@"";
    if(_loading) text=[text stringByAppendingString:L(@"  ·  Searching…",@"  ·  Buscando…")];
    if(_errors.count) text=[text stringByAppendingFormat:L(@"  ·  %lu source errors — details",@"  ·  %lu erros de fonte — detalhes"),(unsigned long)_errors.count];
    [_status setTitle:text forState:UIControlStateNormal];
    _empty.text=n?@"":_loading?L(@"Searching…",@"Buscando…"):_errors.count?L(@"Tap the errors above for details.",@"Toque nos erros acima para ver detalhes."):L(@"No titles found. Check enabled sources.",@"Nenhum título. Confira as fontes ativas.");
    [_grid reloadData];
}
- (void)status {
    if(!_errors.count) return;
    NSMutableArray *lines=[NSMutableArray array];
    for(NSString *s in _errors) [lines addObject:[NSString stringWithFormat:@"%@ — %@",Site(s),Reason([_errors[s] integerValue])]];
    Alert(self,L(@"Sources",@"Fontes"),[lines componentsJoinedByString:@"\n\n"]);
}
- (void)accept:(NSString *)sid batch:(NSDictionary *)batch error:(NSInteger)e page:(NSInteger)p {
    if(e) _errors[sid]=@(e);
    else {
        [_errors removeObjectForKey:sid];
        NSMutableArray *rows=_items[sid]?:[NSMutableArray array];
        NSMutableSet *seen=[NSMutableSet setWithArray:[rows valueForKey:@"ident"]];
        NSInteger old=rows.count;
        for(NSDictionary *b in batch[@"items"]) if(![seen containsObject:b[@"ident"]]) {
            [rows addObject:b]; [seen addObject:b[@"ident"]];
        }
        _items[sid]=rows;
        if(self.overview) {
            [_sections removeAllObjects];
            for(NSString *key in Sources.ordered) if([_items[key] count]) [_sections addObject:key];
        } else if(rows.count&&![_sections containsObject:sid]) [_sections addObject:sid];
        if(!self.overview&&[batch[@"hasMore"] boolValue]&&rows.count>old) _more[sid]=@(p+1); else [_more removeObjectForKey:sid];
    }
    [self display];
}
- (void)reload {
    [self cancel];
    // All submit paths, including the source picker and refresh, use the
    // visible field. Keep a snapshot for pagination while the user types.
    _query=[_search.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]?:@"";
    [_search resignFirstResponder];
    _loading=YES;
    [_items removeAllObjects]; [_sections removeAllObjects]; [_more removeAllObjects]; [_errors removeAllObjects];
    [_filter setTitle:[(_source?Site(_source):L(@"All sources",@"Todas as fontes")) stringByAppendingString:@"  ▾"] forState:UIControlStateNormal];
    [_grid setContentOffset:CGPointZero]; [self display];
    NSInteger gen=++_generation;
    __weak MPCatalogVC *weak=self;
    _global=[Sources search:_query order:self.order source:_source page:1 result:^(NSString *sid,NSDictionary *batch,NSInteger e){
        MPCatalogVC *vc=weak; if(vc&&vc->_generation==gen) [vc accept:sid batch:batch error:e page:1];
    } complete:^{
        MPCatalogVC *vc=weak; if(!vc||vc->_generation!=gen) return;
        vc->_loading=NO; [vc->_pull endRefreshing]; [vc display];
    }];
}
- (void)collectionView:(UICollectionView *)cv willDisplaySupplementaryView:(UICollectionReusableView *)v forElementKind:(NSString *)kind atIndexPath:(NSIndexPath *)ip {
    if(!_source||_library||![kind isEqual:UICollectionElementKindSectionFooter]||_errors[_source]||!cv.contentOffset.y) return;
    UIButton *button=(UIButton *)v.subviews.firstObject;
    NSInteger gen=_generation;
    dispatch_async(dispatch_get_main_queue(),^{
        if(gen==self->_generation&&button.window&&[button.accessibilityIdentifier isEqual:self->_source]) [self next:button];
    });
}
- (void)next:(UIButton *)sender {
    NSString *sid=sender.accessibilityIdentifier;
    if(!sid||!_more[sid]||_requests[sid]) return;
    NSInteger p=[_more[sid] integerValue],gen=_generation;
    __weak MPCatalogVC *weak=self;
    sender.enabled=NO;
    _requests[sid]=[[Sources provider:sid] request:MPCatalog value:_query order:self.order page:p language:nil reply:^(id batch,NSInteger e){
        MPCatalogVC *vc=weak; if(!vc||vc->_generation!=gen) return;
        [vc->_requests removeObjectForKey:sid]; [vc accept:sid batch:batch error:e page:p];
    }];
}
- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)cv { return _sections.count; }
- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)i { return [self visibleCount:_sections[i]]; }
- (CGSize)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)layout sizeForItemAtIndexPath:(NSIndexPath *)ip {
    CGFloat width=cv.bounds.size.width-48;
    NSUInteger cols=self.columns;
    CGFloat w=floor((width-16*(cols-1))/cols);
    return CGSizeMake(w,round(1.42*w)+65);
}
- (CGSize)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)l referenceSizeForHeaderInSection:(NSInteger)i {
    return CGSizeMake(cv.bounds.size.width,42);
}
- (CGSize)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)l referenceSizeForFooterInSection:(NSInteger)i {
    return CGSizeMake(cv.bounds.size.width,_more[_sections[i]]?50:0);
}
- (UICollectionReusableView *)collectionView:(UICollectionView *)cv viewForSupplementaryElementOfKind:(NSString *)kind atIndexPath:(NSIndexPath *)ip {
    BOOL head=[kind isEqual:UICollectionElementKindSectionHeader];
    UICollectionReusableView *v=[cv dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:head?@"head":@"foot" forIndexPath:ip];
    for(UIView *s in v.subviews) [s removeFromSuperview];
    NSString *sid=_sections[ip.section];
    if(head) {
        UILabel *label=[[UILabel alloc] initWithFrame:CGRectInset(v.bounds,24,0)];
        label.textColor=Ink(); label.font=[UIFont boldSystemFontOfSize:22]; label.text=_library?([sid isEqual:@"library"]?L(@"Series",@"Séries"):L(@"Imported files",@"Arquivos importados")):Site(sid); [v addSubview:label];
        if(self.overview) {
            UIButton *all=Button(L(@"See all",@"Ver todos"),self,@selector(seeAll:));
            all.accessibilityIdentifier=sid;
            all.frame=CGRectMake(v.bounds.size.width-144,0,120,42);
            all.autoresizingMask=UIViewAutoresizingFlexibleLeftMargin;
            [v addSubview:all];
        }
    } else {
        UIButton *more=Button(L(@"Load more",@"Carregar mais"),self,@selector(next:));
        more.frame=v.bounds; more.accessibilityIdentifier=sid; more.enabled=!_requests[sid]; [v addSubview:more];
    }
    return v;
}
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    MPCard *c=[cv dequeueReusableCellWithReuseIdentifier:@"book" forIndexPath:ip];
    NSDictionary *b=_items[_sections[ip.section]][ip.item];
    c.name.text=b[@"title"];
    c.badge.hidden=![b[@"badge"] integerValue]; c.badge.text=[b[@"badge"] stringValue];
    if(_library&&b[@"path"]) { [self localCard:c item:b]; return c; }
    NSString *langs=[[b[@"langs"] componentsJoinedByString:@" · "] uppercaseString];
    c.source.text=langs.length?[NSString stringWithFormat:@"%@  ·  %@",Site(b[@"source"]),langs]:Site(b[@"source"]);
    Cover(c.cover,b); return c;
}
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *b=_items[_sections[ip.section]][ip.item];
    if(_library&&b[@"path"]) {
        if(b[@"folder"]) [self.navigationController pushViewController:MPFolderScreen(b[@"path"]) animated:YES];
        else MPReadLocal(self,b[@"resume"]);
        return;
    }
    [self.navigationController pushViewController:Series(b,b[@"libraryKey"]) animated:YES];
}
@end
UIViewController *Catalog(BOOL library) { MPCatalogVC *vc=[MPCatalogVC new]; vc.library=library; return vc; }

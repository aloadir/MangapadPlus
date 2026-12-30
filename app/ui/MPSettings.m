#import "MPPDF.h"

static NSString *stageName(NSString *stage) {
    return @{@"download":L(@"Download",@"Download"),@"offline":L(@"Offline",@"Offline"),@"catalog":L(@"Search",@"Busca"),@"details":L(@"Details",@"Detalhes"),@"cover":L(@"Cover",@"Capa"),
        @"chapters":L(@"Chapters",@"Capítulos"),@"imageList":L(@"Page list",@"Lista de páginas"),@"reading":L(@"Reading",@"Leitura")}[stage]?:stage;
}
static NSString *sizes(unsigned long long disk,unsigned long long ram,BOOL ok) {
    return [NSString stringWithFormat:L(@"Temporary files: %@  ·  Estimated RAM: %@",@"Arquivos temporários: %@  ·  RAM estimada: %@"),ok?MPSize(disk):L(@"Unknown",@"Indisponível"),MPSize(ram)];
}
static NSArray *themes(void) { return @[L(@"Light",@"Claro"),L(@"Dark gray",@"Cinza escuro"),L(@"Black",@"Preto")]; }
static NSArray *accents(void) {
    return @[L(@"Red",@"Vermelho"),L(@"Blue",@"Azul"),L(@"Teal",@"Verde-azulado"),
        L(@"Green",@"Verde"),L(@"Purple",@"Roxo"),L(@"Orange",@"Laranja")];
}
@interface MPAppearance : UIViewController
@end
@implementation MPAppearance {
    NSUInteger _theme,_accent;
    NSMutableArray *_choices;
    UILabel *_heading,*_themeLabel,*_accentLabel,*_chapter,*_progress,*_sample;
    UIView *_card;
    UIButton *_cancel,*_apply;
}
- (UILabel *)label:(NSString *)title size:(CGFloat)size parent:(UIView *)parent {
    UILabel *label=[UILabel new];
    label.text=title;
    label.font=size>15?[UIFont boldSystemFontOfSize:size]:[UIFont systemFontOfSize:size];
    label.adjustsFontSizeToFitWidth=YES;
    [parent addSubview:label];
    return label;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    _theme=MIN(2,[Prefs()[@"theme"] unsignedIntegerValue]);
    _accent=[Prefs()[@"accent"] unsignedIntegerValue];
    if(_accent>=6) _accent=0;
    _heading=[self label:L(@"Appearance",@"Aparência") size:21 parent:self.view];
    _heading.textAlignment=NSTextAlignmentCenter;
    _cancel=Button(L(@"Cancel",@"Cancelar"),self,@selector(discardChanges));
    _apply=Button(L(@"Apply",@"Aplicar"),self,@selector(saveColors));
    [self.view addSubview:_cancel]; [self.view addSubview:_apply];
    _themeLabel=[self label:L(@"Theme",@"Tema") size:16 parent:self.view];
    _accentLabel=[self label:L(@"Accent color",@"Cor de destaque") size:16 parent:self.view];
    _choices=[NSMutableArray array];
    for(NSString *name in [themes() arrayByAddingObjectsFromArray:accents()]) {
        UIButton *b=Button(name,self,@selector(pick:));
        b.tag=_choices.count;
        b.accessibilityLabel=name;
        b.layer.cornerRadius=8;
        [_choices addObject:b]; [self.view addSubview:b];
    }
    _card=[UIView new]; _card.layer.cornerRadius=10; _card.layer.borderWidth=1;
    [self.view addSubview:_card];
    _chapter=[self label:L(@"Chapter 1",@"Capítulo 1") size:19 parent:_card];
    _progress=[self label:L(@"Page 8 of 24",@"Página 8 de 24") size:15 parent:_card];
    _sample=[self label:L(@"Continue",@"Continuar") size:16 parent:_card];
    _sample.textAlignment=NSTextAlignmentCenter;
    _sample.layer.cornerRadius=6; _sample.clipsToBounds=YES;
    [self refreshPreview];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w=self.view.bounds.size.width,unit=self.view.bounds.size.height/480.;
    _heading.frame=CGRectMake(114,10,w-228,44);
    _cancel.frame=CGRectMake(8,10,100,44); _apply.frame=CGRectMake(w-108,10,100,44);
    _themeLabel.frame=CGRectMake(24,68*unit,w-48,24);
    _accentLabel.frame=CGRectMake(24,182*unit,w-48,24);
    CGFloat col=floor((w-72)/3);
    for(UIButton *b in _choices) {
        NSInteger row=b.tag/3;
        b.frame=CGRectMake(24+(b.tag%3)*(col+12),(row?216+(row-1)*66:102)*unit,col,54*unit);
    }
    _card.frame=CGRectMake(24,362*unit,w-48,96*unit);
    CGFloat mid=_card.bounds.size.height/2;
    _chapter.frame=CGRectMake(20,mid-28,w-246,26);
    _progress.frame=CGRectMake(20,mid,w-246,26);
    _sample.frame=CGRectMake(w-212,mid-22,144,44);
}
- (void)refreshPreview {
    UIColor *ink=MPShade(_theme,MPPrimary),*muted=MPShade(_theme,MPSecondary);
    UIColor *accent=Swatch(_accent,_theme!=0);
    self.view.backgroundColor=MPShade(_theme,MPBase);
    self.view.tintColor=accent;
    _heading.textColor=_themeLabel.textColor=_accentLabel.textColor=_chapter.textColor=ink;
    _progress.textColor=muted;
    _card.backgroundColor=MPShade(_theme,MPPanelTone); _card.layer.borderColor=muted.CGColor;
    _sample.backgroundColor=accent; _sample.textColor=_theme?UIColor.blackColor:UIColor.whiteColor;
    for(UIButton *b in _choices) {
        BOOL isTheme=b.tag<3;
        NSUInteger index=isTheme?b.tag:b.tag-3;
        BOOL chosen=index==(isTheme?_theme:_accent);
        UIColor *fg=isTheme?MPShade(index,MPPrimary):Swatch(index,_theme!=0);
        b.backgroundColor=MPShade(isTheme?index:_theme,MPPanelTone);
        [b setTitleColor:fg forState:UIControlStateNormal];
        b.layer.borderWidth=chosen?3:1;
        b.layer.borderColor=(chosen?accent:muted).CGColor;
        b.accessibilityTraits=UIAccessibilityTraitButton|(chosen?UIAccessibilityTraitSelected:0);
        [b setTitle:chosen?[@"✓  " stringByAppendingString:b.accessibilityLabel]:b.accessibilityLabel forState:UIControlStateNormal];
    }
}
- (void)pick:(UIButton *)sender {
    if(sender.tag<3) _theme=sender.tag;
    else _accent=sender.tag-3;
    [self refreshPreview];
}
- (void)discardChanges { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)saveColors {
    NSMutableDictionary *p=Prefs();
    NSNumber *oldTheme=p[@"theme"],*oldAccent=p[@"accent"];
    p[@"theme"]=@(_theme); p[@"accent"]=@(_accent);
    if(![Store flush]) {
        p[@"theme"]=oldTheme; p[@"accent"]=oldAccent;
        Alert(self,L(@"Could not save appearance",@"Não foi possível salvar a aparência"),Reason(-14));
        return;
    }
    [self dismissViewControllerAnimated:YES completion:^{
        UIWindow *w=[UIApplication sharedApplication].keyWindow;
        w.tintColor=Accent(); w.rootViewController=MPHome(4);
    }];
}
@end
@interface MPSettings : MPTable
@property(copy) NSString *sid;
@end
@implementation MPSettings {
    MPTask *_test;
    NSString *_progressText;
    NSUInteger _poll;
    BOOL _testing,_scanning,_clearing,_complete;
    unsigned long long _disk,_ram,_downloadBytes;
}
- (BOOL)empty { return _complete&&!_disk&&!_ram; }
- (void)refreshMemory {
    if(_sid||!self.view.window) return;
    unsigned long long n=CoverBytes()+Sources.cacheBytes;
    if(!_clearing&&(n!=_ram||_downloadBytes!=Downloads.downloadBytes)) {
        _downloadBytes=Downloads.downloadBytes;
        _ram=n;
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:3] withRowAnimation:UITableViewRowAnimationNone];
    }
    NSUInteger poll=++_poll;
    __weak MPSettings *weak=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{ MPSettings *vc=weak; if(vc&&vc->_poll==poll) [vc refreshMemory]; });
}
- (void)scan:(BOOL)clear {
    if(_sid||_scanning) return;
    _clearing=clear; _scanning=YES;
    _ram=CoverBytes()+Sources.cacheBytes;
    unsigned long long removed=_ram;
    if(clear) {
        for(NSString *s in Sources.ordered) [Sources clearCache:s];
        ClearCovers();
    }
    [self.tableView reloadData];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{
        if(clear) MPWaitForPDFWrites();
        BOOL known=NO,afterOK=NO;
        unsigned long long before=[Store temporaryBytes:&known];
        BOOL success=!clear||[Store clearTemporaryFiles];
        unsigned long long after=clear?[Store temporaryBytes:&afterOK]:before;
        dispatch_async(dispatch_get_main_queue(),^{
            self->_disk=after; self->_complete=clear?afterOK:known;
            self->_ram=CoverBytes()+Sources.cacheBytes;
            self->_scanning=self->_clearing=NO;
            if(clear) {
                [self changed];
                if(self.view.window) Alert(self,success?L(@"Cache cleared",@"Cache limpo"):L(@"Some files remain",@"Alguns arquivos não foram removidos"),
                    sizes(before>after?before-after:0,removed,known&&afterOK));
            } else [self.tableView reloadData];
        });
    });
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if(_sid) self.title=Site(_sid);
    else { [Downloads recount]; _downloadBytes=Downloads.downloadBytes; [self scan:NO]; }
    [self.tableView reloadData];
}
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; [self refreshMemory]; }
- (void)dealloc { [_test cancel]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return _sid?2:5; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)section {
    if(_sid) return section?4:([_sid isEqual:@"mangakatana"]?4:3);
    return section==0?1:section==1?7:section==2?Sources.ordered.count:section==4?3:2;
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)i {
    if(_sid) return i?L(@"Connection",@"Conexão"):L(@"Source",@"Fonte");
    return @[L(@"Appearance",@"Aparência"),L(@"Reading",@"Leitura"),L(@"Sources · in priority order",@"Fontes · por prioridade"),L(@"Storage",@"Armazenamento"),L(@"About",@"Sobre")][i];
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)i {
    if(!_sid&&i==3) {
        if(_scanning) return _clearing?L(@"Clearing…",@"Limpando…"):L(@"Calculating…",@"Calculando…");
        return [NSString stringWithFormat:@"%@\n%@",sizes(_disk,_ram,_complete),
            self.empty?L(@"Cache is empty. Tap Downloaded chapters to manage offline storage.",@"Cache vazio. Toque em Capítulos baixados para gerenciar o espaço offline."):L(@"Clearing cache keeps downloaded chapters, library covers and progress.",@"Limpar o cache mantém capítulos baixados, capas da biblioteca e progresso.")];
    }
    if(_sid&&i) {
        NSDictionary *prefs=[Sources settings:_sid];
        NSMutableArray *lines=[NSMutableArray array];
        NSArray *labels=@[L(@"Catalog",@"Catálogo"),L(@"Details",@"Detalhes"),L(@"Chapters",@"Capítulos"),L(@"Page list",@"Lista de páginas")];
        int j=0;
        for(NSString *k in @[@"catalog",@"details",@"chapters",@"imageList"]) {
            NSDictionary *check=prefs[@"checks"][k]; NSInteger code=[check[@"error"] integerValue];
            NSString *status=check?(code?Reason(code):@"OK"):L(@"Untested",@"Sem teste");
            [lines addObject:[NSString stringWithFormat:@"%@ · %@%@",labels[j++],status,check[@"ms"]?[NSString stringWithFormat:@" · %@ ms",check[@"ms"]]:@""]];
        }
        if([_sid isEqual:@"cubari"]) return L(@"Use Browse → Cubari to open a series link.",@"Use Explorar → Cubari para abrir o link de uma série.");
        if([Sources unavailable:_sid]) [lines addObject:L(@"Recent catalog error. Refresh Browse to retry.",@"Erro recente no catálogo. Atualize Explorar para tentar novamente.")];
        if(prefs[@"probeStage"]) {
            NSInteger code=[prefs[@"probeError"] integerValue];
            [lines addObject:code?[NSString stringWithFormat:@"%@ · %@",stageName(prefs[@"probeStage"]),Reason(code)]:[prefs[@"probeOutcome"] isEqual:@"partial"]?L(@"Partial result. See logs.",@"Resultado parcial. Veja os registros."):L(@"Reading passed.",@"Leitura concluída.")];
        }
        NSDictionary *stats=prefs[@"probeStats"];
        if(stats) [lines addObject:[NSString stringWithFormat:@"%@ · %@/%@ · %@ · %@ ms · %@",
            [stats[@"full"] boolValue]?L(@"Full chapter",@"Capítulo inteiro"):L(@"Sample",@"Amostra"),
            stats[@"decoded"],stats[@"total"],MPSize([stats[@"bytes"] unsignedLongLongValue]),stats[@"ms"],stats[@"formats"]]];
        if([stats[@"attempt"] integerValue]>1)
            [lines addObject:[NSString stringWithFormat:L(@"Series attempts · %@",@"Tentativas com séries · %@"),stats[@"attempt"]]];
        if([prefs[@"probeHistory"] count]) [lines addObject:L(@"Recent test errors",@"Erros recentes dos testes")];
        for(NSDictionary *entry in prefs[@"probeHistory"]) {
            NSString *page=[entry[@"page"] integerValue]?[NSString stringWithFormat:@" · p. %@",entry[@"page"]]:@"";
            [lines addObject:[NSString stringWithFormat:@"%@ · %@%@ · %@",MPTime([entry[@"time"] doubleValue]),stageName(entry[@"stage"]),page,Reason([entry[@"code"] integerValue])]];
        }
        if(prefs[@"lastReadTest"]) [lines addObject:[L(@"Last successful test · ",@"Último teste bem-sucedido · ") stringByAppendingString:MPTime([prefs[@"lastReadTest"] doubleValue])]];
        return [lines componentsJoinedByString:@"\n"];
    }
    return nil;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    StyleCell(c);
    NSInteger r=ip.row;
    c.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    NSString *toggle=nil;
    if(_sid) {
        NSDictionary *p=[Sources settings:_sid];
        if(!ip.section) {
            c.textLabel.text=@[L(@"Enabled",@"Ativa"),L(@"Chapter language",@"Idioma do capítulo"),L(@"Priority",@"Prioridade"),L(@"Image server",@"Servidor de imagens")][r];
            if(!r) toggle=@"enabled";
            if(r==1) c.detailTextLabel.text=[_sid isEqual:@"md"]?[[Prefs()[@"langs"] componentsJoinedByString:@", "] uppercaseString]:[p[@"language"] uppercaseString];
            if(r==3) c.detailTextLabel.text=@([p[@"imageServer"] unsignedIntegerValue]+1).stringValue;
            if(r==2) c.detailTextLabel.text=@([Sources.ordered indexOfObject:_sid]+1).stringValue;
        } else {
            c.textLabel.text=@[_testing?(_progressText?:L(@"Stop test",@"Parar teste")):([_sid isEqual:@"cubari"]?L(@"How to import",@"Como importar"):L(@"Test search and reading",@"Testar busca e leitura")),L(@"Last success",@"Último sucesso"),L(@"Clear temporary cache",@"Limpar cache temporário"),L(@"Open website",@"Abrir site")][r];
            if(r==1) {
                c.accessoryType=0;
                c.detailTextLabel.text=p[@"lastSuccess"]?MPTime([p[@"lastSuccess"] doubleValue]):@"—";
            }
        }
    } else if(!ip.section) {
        c.textLabel.text=L(@"Theme",@"Tema");
        c.detailTextLabel.text=[NSString stringWithFormat:@"%@ · %@",themes()[MIN(2,[Prefs()[@"theme"] unsignedIntegerValue])],accents()[MIN(5,[Prefs()[@"accent"] unsignedIntegerValue])]];
    } else if(ip.section==3) {
        if(!r) {
            c.textLabel.text=L(@"Downloaded chapters",@"Capítulos baixados");
            c.detailTextLabel.text=MPSize(_downloadBytes);
            return c;
        }
        c.textLabel.text=L(@"Clear app cache",@"Limpar cache do app"); c.textLabel.enabled=c.userInteractionEnabled=!_scanning&&!self.empty;
        c.textLabel.textColor=c.userInteractionEnabled?Accent():Muted(); c.accessoryType=0;
    } else if(ip.section==1) {
        c.textLabel.text=@[L(@"App language",@"Idioma do app"),L(@"Chapter languages",@"Idiomas dos capítulos"),L(@"Default for new series",@"Padrão para novas séries"),L(@"Keep screen awake",@"Manter tela ligada"),L(@"MangaDex data saver",@"Economia de dados do MangaDex"),L(@"Reading background",@"Fundo de leitura"),L(@"Check for chapters every 3 hours on open",@"Verificar capítulos ao abrir a cada 3 h")][r];
        if(r==0) c.detailTextLabel.text=L(@"English",@"Português (Brasil)");
        if(r==1) c.detailTextLabel.text=[[Prefs()[@"langs"] componentsJoinedByString:@", "] uppercaseString];
        if(r==2) c.detailTextLabel.text=ModeName(Prefs()[@"mode"]);
        if(r==5) c.detailTextLabel.text=BackgroundNames()[MIN(2,[Prefs()[@"readerBackground"] unsignedIntegerValue])];
        if(r==6) toggle=@"auto";
        if(r==3||r==4) toggle=r==3?@"awake":@"saver";
    } else if(ip.section==2) {
        NSString *sid=Sources.ordered[r]; c.textLabel.text=Site(sid);
        NSString *state=[Sources settings:sid][@"status"];
        NSString *status=([Sources unavailable:sid]||[state isEqual:@"unavailable"])?L(@"Unavailable",@"Indisponível"):
            [state isEqual:@"stable"]?L(@"Stable",@"Estável"):L(@"Experimental",@"Experimental");
        c.detailTextLabel.text=[NSString stringWithFormat:@"%@  ·  %@",status,[[Sources settings:sid][@"enabled"] boolValue]?L(@"On",@"Ativa"):L(@"Off",@"Desativada")];
    } else {
        c.textLabel.text=r==2?L(@"Diagnostics and logs",@"Diagnóstico e registros"):r?L(@"Credits",@"Créditos"):@"MangaPad+";
        if(!r) { c.detailTextLabel.text=@"1.1.0-beta.8.1"; c.accessoryType=0; }
    }
    if(toggle) {
        UISwitch *sw=[UISwitch new]; sw.onTintColor=Accent(); sw.accessibilityIdentifier=toggle;
        sw.on=[(_sid?[Sources settings:_sid]:Prefs())[toggle] boolValue];
        [sw addTarget:self action:@selector(toggle:) forControlEvents:UIControlEventValueChanged];
        c.accessoryView=sw;
    }
    return c;
}
- (void)runProbe:(BOOL)full {
    _testing=YES; [self.tableView reloadData]; __weak MPSettings *weak=self;
    _test=[Sources test:_sid full:full progress:^(NSUInteger page,NSUInteger count){
        MPSettings *vc=weak; if(!vc) return;
        vc->_progressText=[NSString stringWithFormat:L(@"Stop test · p. %@/%@",@"Parar teste · p. %@/%@"),@(page),@(count)];
        [vc.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]].textLabel.text=vc->_progressText;
    } decode:^(NSData *bytes,dispatch_block_t pass,dispatch_block_t fail){
        Decode(bytes,768,1024,NO,NO,^(UIImage *image){ if(image) pass(); else fail(); });
    } reply:^(id result,NSInteger e){
        MPSettings *vc=weak; if(!vc) return;
        vc->_testing=NO; vc->_progressText=nil; vc->_test=nil; [vc changed];
        NSString *ok=full?L(@"Entire chapter decoded.",@"Capítulo inteiro decodificado."):L(@"Sample pages decoded.",@"Páginas de teste decodificadas.");
        if([[Sources settings:vc.sid][@"probeStats"][@"attempt"] integerValue]>1)
            ok=[ok stringByAppendingString:L(@" A different series passed. See logs.",@" Outra série passou. Veja os registros.")];
        if([[Sources settings:vc.sid][@"probeOutcome"] isEqual:@"partial"])
            ok=L(@"Reading passed with other issues. See logs.",@"Leitura concluída com outras falhas. Veja os registros.");
        Alert(vc,Site(vc.sid),e?[NSString stringWithFormat:@"%@ · %@",stageName(result),Reason(e)]:ok);
    }];
}
- (void)changed {
    Prefs()[@"sourceRevision"]=@([Prefs()[@"sourceRevision"] integerValue]+1);
    [Store changed]; [self.tableView reloadData];
}
- (void)toggle:(UISwitch *)sw {
    if(_sid) [Sources configure:_sid enabled:sw.on language:nil priority:[[Sources settings:_sid][@"priority"] integerValue]];
    else Prefs()[sw.accessibilityIdentifier]=@(sw.on);
    [self changed];
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSInteger r=ip.row;
    if(!_sid) {
        if(!ip.section) {
            MPAppearance *preview=[MPAppearance new];
            preview.modalPresentationStyle=UIModalPresentationFormSheet;
            preview.preferredContentSize=CGSizeMake(592,480);
            [self presentViewController:preview animated:YES completion:nil];
            return;
        }
        if(ip.section==3) {
            if(!r) { [self.navigationController pushViewController:DownloadScreen() animated:YES]; return; }
            if(_scanning||self.empty) return;
            Choose(self,sizes(_disk,_ram,_complete),@[L(@"Clear cache",@"Limpar cache")],^(NSUInteger i){ [self scan:YES]; });
            return;
        }
        if(ip.section==2) { [self.navigationController pushViewController:Settings(Sources.ordered[r]) animated:YES]; return; }
        if(ip.section==4) {
            if(r==2) { [self.navigationController pushViewController:MPDiagnostics() animated:YES]; return; }
            if(r) Alert(self,L(@"Credits",@"Créditos"),L(@"Catalogs and translations by the listed sources and scanlation groups. Based on MangaPad by aloadir. Uses curl, Mbed TLS, libwebp and zlib. See Licenses in the app bundle.",@"Catálogos e traduções das fontes e grupos indicados. Baseado no MangaPad de aloadir. Usa curl, Mbed TLS, libwebp e zlib. Consulte a pasta Licenses no pacote do aplicativo."));
            return;
        }
        if(!r) Choose(self,L(@"Language",@"Idioma"),@[@"English",@"Português (Brasil)"],^(NSUInteger i){
            Dex.language=Prefs()[@"uiLang"]=i?@"pt-br":@"en"; [Store flush];
            dispatch_async(dispatch_get_main_queue(),^{[UIApplication sharedApplication].keyWindow.rootViewController=MPHome(4);});
        });
        if(r==1) ChooseLanguages(self,^{[self changed];});
        if(r==5) Choose(self,L(@"Default reading background",@"Fundo de leitura padrão"),BackgroundNames(),^(NSUInteger i){
            Prefs()[@"readerBackground"]=@(i); [Store flush]; [tv reloadData];
        });
        if(r==2) Choose(self,self.title,@[ModeName(@"rtl"),ModeName(@"ltr"),ModeName(@"vertical"),ModeName(@"rtl2"),ModeName(@"ltr2")],^(NSUInteger i){
            Prefs()[@"mode"]=MPModes()[i]; [Store changed]; [tv reloadData];
        });
    } else if(!ip.section) {
        if(r==3&&[_sid isEqual:@"mangakatana"]) {
            Choose(self,L(@"Image server",@"Servidor de imagens"),@[@"1",@"2",@"3"],^(NSUInteger i){
                Prefs()[@"sources"][self.sid][@"imageServer"]=@(i);
                [Sources clearCache:self.sid]; [self changed];
            });
            return;
        }
        if(r==1) {
            if([_sid isEqual:@"md"]) { ChooseLanguages(self,^{[self changed];}); return; }
            NSArray *langs=[Sources provider:_sid].languages;
            NSMutableArray *labels=[NSMutableArray array];
            for(NSString *code in langs) [labels addObject:MPLanguageName(code)];
            Choose(self,Site(_sid),labels,^(NSUInteger i){
                NSDictionary *p=[Sources settings:self.sid];
                [Sources configure:self.sid enabled:[p[@"enabled"] boolValue] language:langs[i] priority:[p[@"priority"] integerValue]];
                [self changed];
            });
        }
        if(r==2) {
            NSMutableArray *order=[Sources.ordered mutableCopy],*choices=[NSMutableArray array];
            for(NSInteger i=1;i<=order.count;i++) [choices addObject:@(i).stringValue];
            Choose(self,L(@"Priority",@"Prioridade"),choices,^(NSUInteger i){
                [order removeObject:self.sid]; [order insertObject:self.sid atIndex:i];
                NSInteger priority=0;
                for(NSString *sid in order) [Sources configure:sid enabled:[[Sources settings:sid][@"enabled"] boolValue] language:nil priority:priority++];
                [self changed];
            });
        }
    } else {
        if(!r&&_testing) {
            [_test cancel]; _test=nil; _testing=NO; _progressText=nil; [tv reloadData]; return;
        }
        if(!r) {
            if([_sid isEqual:@"cubari"]) { Alert(self,@"Cubari",L(@"In Browse, tap Cubari and paste a gist or catbox series URL.",@"Em Explorar, toque em Cubari e cole o link de uma série gist ou catbox.")); return; }
            Choose(self,L(@"Test without saving images",@"Testar sem salvar imagens"),
                @[L(@"First, middle and last pages",@"Primeira página, meio e fim"),L(@"Download and check entire chapter",@"Baixar e verificar o capítulo inteiro")],^(NSUInteger choice){
                [self runProbe:choice==1];
            });
        }
        if(r==2) { [Sources clearCache:_sid]; ClearCovers(); Alert(self,self.title,L(@"Cache cleared.",@"Cache limpo.")); }
        if(r==3) Website(_sid);
    }
}
@end
UIViewController *Settings(NSString *sid) {
    MPSettings *vc=[[MPSettings alloc] initWithStyle:UITableViewStyleGrouped]; vc.sid=sid; return vc;
}

#import "MPUI.h"

@interface MPSettings : UITableViewController
@property(copy) NSString *sid;
@end
@implementation MPSettings {
    MPTask *_test;
    BOOL _testing;
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if(_sid) self.title=Site(_sid);
    [self.tableView reloadData];
}
- (void)dealloc { [_test cancel]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return _sid?2:3; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)section {
    if(_sid) return section?4:3;
    return section==0?5:section==1?Sources.ordered.count:2;
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)i {
    if(_sid) return i?L(@"Connection",@"Conexão"):L(@"Source",@"Fonte");
    return @[L(@"Reading",@"Leitura"),L(@"Sources · in priority order",@"Fontes · por prioridade"),L(@"About",@"Sobre")][i];
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)i {
    if(_sid&&i) {
        NSDictionary *prefs=[Sources settings:_sid];
        NSMutableArray *lines=[NSMutableArray array];
        NSArray *labels=@[L(@"Catalog",@"Catálogo"),L(@"Details",@"Detalhes"),L(@"Chapters",@"Capítulos"),L(@"Page list",@"Lista de páginas")];
        int j=0;
        for(NSString *k in @[@"catalog",@"details",@"chapters",@"imageList"]) {
            NSDictionary *check=prefs[@"checks"][k]; NSInteger code=[check[@"error"] integerValue];
            [lines addObject:[NSString stringWithFormat:@"%@  ·  %@",labels[j++],check?(code?Reason(code):@"OK"):L(@"Untested",@"Sem teste")]];
        }
        return [lines componentsJoinedByString:@"\n"];
    }
    return nil;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    NSInteger r=ip.row;
    c.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    NSString *toggle=nil;
    if(_sid) {
        NSDictionary *p=[Sources settings:_sid];
        if(!ip.section) {
            c.textLabel.text=@[L(@"Enabled",@"Ativa"),L(@"Chapter language",@"Idioma do capítulo"),L(@"Priority",@"Prioridade")][r];
            if(!r) toggle=@"enabled";
            if(r==1) c.detailTextLabel.text=[_sid isEqual:@"md"]?[[Prefs()[@"langs"] componentsJoinedByString:@", "] uppercaseString]:[p[@"language"] uppercaseString];
            if(r==2) c.detailTextLabel.text=@([Sources.ordered indexOfObject:_sid]+1).stringValue;
        } else {
            c.textLabel.text=@[_testing?L(@"Testing…",@"Testando…"):L(@"Test catalog",@"Testar catálogo"),L(@"Last success",@"Último sucesso"),L(@"Clear temporary cache",@"Limpar cache temporário"),L(@"Open website",@"Abrir site")][r];
            if(r==1) {
                c.accessoryType=0;
                c.detailTextLabel.text=p[@"lastSuccess"]?[NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:[p[@"lastSuccess"] doubleValue]] dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle]:@"—";
            }
        }
    } else if(!ip.section) {
        c.textLabel.text=@[L(@"App language",@"Idioma do app"),L(@"Chapter languages",@"Idiomas dos capítulos"),L(@"Default for new series",@"Padrão para novas séries"),L(@"Keep screen awake",@"Manter tela ligada"),L(@"MangaDex data saver",@"Economia de dados do MangaDex")][r];
        if(r==0) c.detailTextLabel.text=L(@"English",@"Português (Brasil)");
        if(r==1) c.detailTextLabel.text=[[Prefs()[@"langs"] componentsJoinedByString:@", "] uppercaseString];
        if(r==2) c.detailTextLabel.text=ModeName(Prefs()[@"mode"]);
        if(r>2) toggle=r==3?@"awake":@"saver";
    } else if(ip.section==1) {
        NSString *sid=Sources.ordered[r]; c.textLabel.text=Site(sid);
        c.detailTextLabel.text=[[Sources settings:sid][@"enabled"] boolValue]?L(@"On",@"Ativa"):L(@"Off",@"Desativada");
    } else {
        c.textLabel.text=r?L(@"Credits",@"Créditos"):@"MangaPad+";
        if(!r) { c.detailTextLabel.text=[[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"]; c.accessoryType=0; }
    }
    if(toggle) {
        UISwitch *sw=[UISwitch new]; sw.onTintColor=Accent(); sw.accessibilityIdentifier=toggle;
        sw.on=[(_sid?[Sources settings:_sid]:Prefs())[toggle] boolValue];
        [sw addTarget:self action:@selector(toggle:) forControlEvents:UIControlEventValueChanged];
        c.accessoryView=sw;
    }
    return c;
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
        if(ip.section==1) { [self.navigationController pushViewController:Settings(Sources.ordered[r]) animated:YES]; return; }
        if(ip.section==2) {
            if(r) Alert(self,L(@"Credits",@"Créditos"),L(@"Catalogs and translations by the listed sources and scanlation groups.",@"Catálogos e traduções das fontes e grupos indicados."));
            return;
        }
        if(!r) Choose(self,L(@"Language",@"Idioma"),@[@"English",@"Português (Brasil)"],^(NSUInteger i){
            Dex.language=Prefs()[@"uiLang"]=i?@"pt-br":@"en"; [Store flush];
            dispatch_async(dispatch_get_main_queue(),^{[UIApplication sharedApplication].keyWindow.rootViewController=MPHome(4);});
        });
        if(r==1) ChooseLanguages(self,^{[self changed];});
        if(r==2) Choose(self,self.title,@[ModeName(@"rtl"),ModeName(@"ltr"),ModeName(@"vertical"),ModeName(@"rtl2"),ModeName(@"ltr2")],^(NSUInteger i){
            Prefs()[@"mode"]=MPModes()[i]; [Store changed]; [tv reloadData];
        });
    } else if(!ip.section) {
        if(r==1) {
            if([_sid isEqual:@"md"]) { ChooseLanguages(self,^{[self changed];}); return; }
            NSArray *langs=[Sources provider:_sid].languages;
            Choose(self,Site(_sid),langs,^(NSUInteger i){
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
        if(!r&&!_testing) {
            _testing=YES; [tv reloadData]; __weak MPSettings *weak=self;
            _test=[Sources test:_sid reply:^(id result,NSInteger e){
                MPSettings *vc=weak; if(!vc) return;
                vc->_testing=NO; [vc.tableView reloadData];
                Alert(vc,Site(vc.sid),e?Reason(e):L(@"Catalog reached. Open a chapter to test reading.",@"Catálogo acessível. Abra um capítulo para testar a leitura."));
            }];
        }
        if(r==2) { [Sources clearCache:_sid]; ClearCovers(); Alert(self,self.title,L(@"Cache cleared.",@"Cache limpo.")); }
        if(r==3) Website(_sid);
    }
}
@end
UIViewController *Settings(NSString *sid) {
    MPSettings *vc=[[MPSettings alloc] initWithStyle:UITableViewStyleGrouped]; vc.sid=sid; return vc;
}

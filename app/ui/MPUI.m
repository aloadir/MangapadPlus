#import "MPUI.h"

MPStore *Store;
MPSources *Sources;
MPDex *Dex;
NSMutableDictionary *Prefs(void) { return Store.state[@"settings"]; }
NSString *L(NSString *en,NSString *pt) { return MPTranslate(Prefs()[@"uiLang"],en,pt); }
static NSLocale *appLocale(void);
NSString *MPTechnicalSize(unsigned long long bytes) {
    if(bytes<1024) return [NSString stringWithFormat:@"%llu B",bytes];
    double size=bytes/1024.;
    NSString *unit=@"KB";
    if(size>=1024) { size/=1024.; unit=@"MB"; }
    if(size>=1024) { size/=1024.; unit=@"GB"; }
    return [NSString stringWithFormat:@"%.1f %@",size,unit];
}
NSString *MPSize(unsigned long long bytes) {
    NSString *s=MPTechnicalSize(bytes);
    return [[appLocale() objectForKey:NSLocaleDecimalSeparator] isEqual:@","]?[s stringByReplacingOccurrencesOfString:@"." withString:@","]:s;
}
static NSLocale *appLocale(void) {
    return [[NSLocale alloc] initWithLocaleIdentifier:L(@"en_US",@"pt_BR")];
}
NSString *MPLanguageName(NSString *code) {
    if([code isEqual:@"es-la"]) return L(@"Spanish (Latin America)",@"Espanhol (América Latina)");
    if([code isEqual:@"pt-br"]) return L(@"Portuguese (Brazil)",@"Português (Brasil)");
    if([code isEqual:@"und"]) return L(@"Unknown language",@"Idioma desconhecido");
    NSString *name=[appLocale() displayNameForKey:NSLocaleIdentifier value:[code stringByReplacingOccurrencesOfString:@"-" withString:@"_"]];
    return name.length?name:code.uppercaseString;
}
NSString *MPTime(NSTimeInterval stamp) {
    NSDateFormatter *f=[NSDateFormatter new];
    f.locale=appLocale(); f.dateStyle=NSDateFormatterShortStyle; f.timeStyle=NSDateFormatterShortStyle;
    return [f stringFromDate:[NSDate dateWithTimeIntervalSince1970:stamp]];
}
NSString *MPDay(NSString *date) {
    // Preserve the calendar day supplied by the source.
    if(date.length<10||[date characterAtIndex:4]!='-'||[date characterAtIndex:7]!='-') return date;
    NSString *y=[date substringToIndex:4],*m=[date substringWithRange:NSMakeRange(5,2)],*d=[date substringWithRange:NSMakeRange(8,2)];
    if(!y.integerValue||m.integerValue<1||m.integerValue>12||d.integerValue<1||d.integerValue>31) return date;
    NSString *lang=Prefs()[@"uiLang"];
    if([lang isEqual:@"en"]) return [NSString stringWithFormat:@"%@/%@/%@",m,d,y];
    if([lang isEqual:@"pl"]||[lang isEqual:@"de"]) return [NSString stringWithFormat:@"%@.%@.%@",d,m,y];
    return [NSString stringWithFormat:@"%@/%@/%@",d,m,y];
}
NSString *Site(NSString *sid) { return [Sources settings:sid][@"name"]?:sid; }
NSString *BookID(NSDictionary *b) { return [NSString stringWithFormat:@"%@:%@",b[@"source"],b[@"ident"]]; }
NSString *ChapterTitle(NSDictionary *ch) {
    NSString *n=MPText(ch[@"number"]),*name=MPText(ch[@"title"]);
    if(!n.length || (name.length && [name containsString:n])) return name.length?name:L(@"Special",@"Especial");
    return [NSString stringWithFormat:@"%@ %@%@%@",L(@"Chapter",@"Capítulo"),n,name.length?@" · ":@"",name];
}
NSString *Reason(NSInteger e) { return MPMessage(Prefs()[@"uiLang"],e); }
NSArray *BackgroundNames(void) {
    return @[L(@"Black",@"Preto"),L(@"White",@"Branco"),L(@"Automatic",@"Automático")];
}
NSString *ModeName(NSString *mode) {
    if([mode isEqual:@"rtl2"]) return L(@"Two pages · Right to left",@"Duas páginas · Direita para esquerda");
    if([mode isEqual:@"ltr2"]) return L(@"Two pages · Left to right",@"Duas páginas · Esquerda para direita");
    if([mode isEqual:@"vertical"]) return L(@"Vertical scroll",@"Rolagem vertical");
    return [mode isEqual:@"rtl"]?L(@"Right to left",@"Direita para esquerda"):L(@"Left to right",@"Esquerda para direita");
}
static NSInteger theme(void) { return MIN(2,[Prefs()[@"theme"] unsignedIntegerValue]); }
BOOL Dark(void) { return theme()!=0; }
static UIColor *tone(CGFloat light,CGFloat gray,CGFloat black) {
    return [UIColor colorWithWhite:theme()==2?black:Dark()?gray:light alpha:1];
}
UIColor *MPShade(NSUInteger index,MPTone role) {
    return [UIColor colorWithWhite:MPGray(index,role) alpha:1];
}
UIColor *Canvas(void) { return MPShade(theme(),MPBase); }
UIColor *Panel(void) { return MPShade(theme(),MPPanelTone); }
UIColor *Ink(void) { return MPShade(theme(),MPPrimary); }
UIColor *Muted(void) { return MPShade(theme(),MPSecondary); }
UIColor *Swatch(NSUInteger index,BOOL dark) {
    unsigned rgb=MPRGB(index,dark);
    return [UIColor colorWithRed:(rgb>>16)/255. green:((rgb>>8)&255)/255. blue:(rgb&255)/255. alpha:1];
}
UIColor *Accent(void) { return Swatch([Prefs()[@"accent"] unsignedIntegerValue],Dark()); }
UIColor *ReaderAccent(void) { return Swatch([Prefs()[@"accent"] unsignedIntegerValue],YES); }
void StyleTable(UITableView *tv) {
    tv.backgroundColor=tv.style==UITableViewStyleGrouped?(Dark()?tone(1,.10,0):UIColor.groupTableViewBackgroundColor):Canvas();
    tv.separatorColor=tone(.8,.26,.18);
    tv.indicatorStyle=Dark()?UIScrollViewIndicatorStyleWhite:UIScrollViewIndicatorStyleBlack;
}
void StyleCell(UITableViewCell *c) {
    c.textLabel.adjustsFontSizeToFitWidth=c.detailTextLabel.adjustsFontSizeToFitWidth=YES;
    c.textLabel.minimumScaleFactor=c.detailTextLabel.minimumScaleFactor=0.75;
    c.backgroundColor=Panel(); c.textLabel.textColor=Ink(); c.detailTextLabel.textColor=Muted();
    c.selectedBackgroundView=[UIView new]; c.selectedBackgroundView.backgroundColor=MPShade(theme(),MPPressed);
    c.textLabel.highlightedTextColor=Ink(); c.detailTextLabel.highlightedTextColor=Ink();
}
@implementation MPTable
- (void)viewDidLoad { [super viewDidLoad]; StyleTable(self.tableView); }
- (void)tableView:(UITableView *)tv willDisplayHeaderView:(UIView *)view forSection:(NSInteger)i {
    if([view isKindOfClass:UITableViewHeaderFooterView.class]) {
        UITableViewHeaderFooterView *h=(id)view;
        h.textLabel.textColor=Muted(); h.contentView.backgroundColor=tv.backgroundColor;
    }
}
- (void)tableView:(UITableView *)tv willDisplayFooterView:(UIView *)view forSection:(NSInteger)i {
    [self tableView:tv willDisplayHeaderView:view forSection:i];
}
@end
UIButton *Button(NSString *text,id target,SEL action) {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:text forState:UIControlStateNormal];
    b.titleLabel.font=[UIFont boldSystemFontOfSize:16];
    b.titleLabel.adjustsFontSizeToFitWidth=YES;
    [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}
void Alert(UIViewController *vc,NSString *title,NSString *message) {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    a.view.tintColor=Swatch([Prefs()[@"accent"] unsignedIntegerValue],NO);
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [vc presentViewController:a animated:YES completion:nil];
}
void Choose(UIViewController *vc,NSString *title,NSArray *items,void (^select)(NSUInteger)) {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleAlert];
    a.view.tintColor=Swatch([Prefs()[@"accent"] unsignedIntegerValue],NO);
    [items enumerateObjectsUsingBlock:^(NSString *s,NSUInteger i,BOOL *stop){
        [a addAction:[UIAlertAction actionWithTitle:s style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){select(i);}]];
    }];
    [a addAction:[UIAlertAction actionWithTitle:L(@"Cancel",@"Cancelar") style:UIAlertActionStyleCancel handler:nil]];
    [vc presentViewController:a animated:YES completion:nil];
}
void Website(NSString *sid) {
    NSURL *u=[NSURL URLWithString:[Sources provider:sid].home];
    if(u) [[UIApplication sharedApplication] openURL:u];
}
void ChooseLanguages(UIViewController *vc,dispatch_block_t changed) {
    NSArray *all=[Sources provider:@"md"].languages;
    NSMutableArray *names=[NSMutableArray array];
    for(NSString *s in all) [names addObject:[NSString stringWithFormat:@"%@%@",[Prefs()[@"langs"] containsObject:s]?@"✓  ":@"",MPLanguageName(s)]];
    Choose(vc,L(@"MangaDex chapter languages",@"Idiomas dos capítulos do MangaDex"),names,^(NSUInteger i){
        NSMutableArray *langs=[Prefs()[@"langs"] mutableCopy];
        if([langs containsObject:all[i]]) { if(langs.count>1) [langs removeObject:all[i]]; }
        else [langs addObject:all[i]];
        Prefs()[@"langs"]=langs;
        Prefs()[@"sources"][@"md"][@"customLanguage"]=@NO;
        Dex.languages=langs; [Store changed]; changed();
    });
}
static UIImage *icon(int i) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(28,28),NO,0);
    CGContextRef c=UIGraphicsGetCurrentContext();
    CGContextSetLineWidth(c,2); CGContextSetLineCap(c,kCGLineCapRound);
    if(i==0) {
        for(int x=3;x<=13;x+=5) CGContextStrokeRect(c,CGRectMake(x,4,3,20));
        CGContextMoveToPoint(c,19,5); CGContextAddLineToPoint(c,25,23);
    } else if(i==1) {
        CGContextStrokeEllipseInRect(c,CGRectMake(3,3,16,16));
        CGContextMoveToPoint(c,17,17); CGContextAddLineToPoint(c,25,25);
    } else if(i==2) {
        CGPoint v[]={{2,6},{10,6},{13,9},{26,9},{26,23},{2,23},{2,6},{2,12},{26,12}};
        CGContextAddLines(c,v,9);
    } else if(i==3) {
        CGContextStrokeEllipseInRect(c,CGRectMake(3,3,22,22));
        CGPoint v[]={{14,7},{14,14},{19,17}}; CGContextAddLines(c,v,3);
    } else {
        for(int j=0;j<3;j++) {
            int y=6+8*j;
            CGContextMoveToPoint(c,3,y); CGContextAddLineToPoint(c,25,y);
            CGContextFillEllipseInRect(c,CGRectMake(j==1?15:6,y-3,6,6));
        }
    }
    CGContextStrokePath(c);
    UIImage *out=UIGraphicsGetImageFromCurrentImageContext(); UIGraphicsEndImageContext(); return out;
}
UIViewController *MPHome(NSUInteger selected) {
    NSArray *titles=@[L(@"Library",@"Biblioteca"),L(@"Browse",@"Explorar"),L(@"Files",@"Arquivos"),L(@"Updates",@"Atualizações"),L(@"Settings",@"Ajustes")];
    NSArray *pages=@[Catalog(YES),Catalog(NO),
        FilesScreen(),
        UpdateScreen(),Settings(nil)];
    NSMutableArray *navs=[NSMutableArray array];
    for(int i=0;i<5;i++) {
        UIViewController *vc=pages[i]; vc.title=titles[i];
        UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:vc];
        nav.navigationBar.translucent=NO;
        nav.navigationBar.barStyle=Dark()?UIBarStyleBlack:UIBarStyleDefault;
        nav.navigationBar.barTintColor=Panel();
        nav.navigationBar.titleTextAttributes=@{NSForegroundColorAttributeName:Ink()};
        nav.tabBarItem=[[UITabBarItem alloc] initWithTitle:titles[i] image:icon(i) tag:i];
        [nav.tabBarItem setTitleTextAttributes:@{NSForegroundColorAttributeName:Muted()} forState:UIControlStateNormal];
        [nav.tabBarItem setTitleTextAttributes:@{NSForegroundColorAttributeName:Accent()} forState:UIControlStateSelected];
        if(i==3&&[Prefs()[@"unseen"] integerValue]) nav.tabBarItem.badgeValue=[Prefs()[@"unseen"] stringValue];
        [navs addObject:nav];
    }
    UITabBarController *tabs=[UITabBarController new]; tabs.tabBar.translucent=NO;
    tabs.tabBar.barStyle=Dark()?UIBarStyleBlack:UIBarStyleDefault;
    tabs.tabBar.barTintColor=Panel(); tabs.tabBar.tintColor=Accent();
    tabs.viewControllers=navs; tabs.selectedIndex=selected;
    return tabs;
}

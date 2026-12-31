#import "MPUI.h"
#import "MPTestProgress.h"
#include <sys/utsname.h>
#include <mach/mach.h>

static NSDictionary *candidates(void) {
    return @{@"mangafox":@"MangaFox",@"mangahere":@"MangaHere",@"mangapill":@"MangaPill",@"mangademon":@"Manga Demon",@"mangahub":@"MangaHub",@"mangafreak":@"MangaFreak",
        @"mangakatana":@"MangaKatana",@"atsumaru":@"Atsumaru",@"mangaball":@"MangaBall"};
}
static NSString *sourceName(NSString *sid) {
    return candidates()[sid]?:Site(sid);
}
// The process resident set is distinct from the device free-page estimate.
static unsigned long long residentBytes(void) {
    mach_task_basic_info_data_t info={0};
    mach_msg_type_number_t count=MACH_TASK_BASIC_INFO_COUNT;
    if(task_info(mach_task_self(),MACH_TASK_BASIC_INFO,(task_info_t)&info,&count)!=KERN_SUCCESS) return 0;
    return info.resident_size;
}
static NSString *reportHeader(void) {
    struct utsname device={0}; uname(&device);
    vm_statistics_data_t stats={0};
    mach_msg_type_number_t n=HOST_VM_INFO_COUNT;
    mach_port_t host=mach_host_self();
    kern_return_t status=host_statistics(host,HOST_VM_INFO,(host_info_t)&stats,&n);
    mach_port_deallocate(mach_task_self(),host);
    NSDictionary *fs=[NSFileManager.defaultManager attributesOfFileSystemForPath:Store.root error:NULL];
    return [NSString stringWithFormat:@"MangaPad+ 1.1.0-rc.3 | %s | iOS %@ | %@\nFree RAM (estimate) %@ | Free storage %@ | Detailed %@\n",
        device.machine,UIDevice.currentDevice.systemVersion,Prefs()[@"uiLang"]?:@"en",
        status==KERN_SUCCESS?MPTechnicalSize((unsigned long long)stats.free_count*4096):@"?",
        MPTechnicalSize([fs[NSFileSystemFreeSize] unsignedLongLongValue]),MPVerbose()?@"on":@"off"];
}

// Keep stored category and severity identifiers independent of display language.
static NSString *filterLabel(NSString *key) {
    if(!key) return nil;
    return @{@"App":L(@"App",@"App"),@"Network":L(@"Network",@"Rede"),@"Source":L(@"Source",@"Fonte"),
        @"Test":L(@"Test",@"Teste"),@"Image":L(@"Image",@"Imagem"),@"Download":L(@"Downloads",@"Downloads"),
        @"Reader":L(@"Reader",@"Leitor"),@"Storage":L(@"Storage",@"Armazenamento"),@"WiFi":L(@"WiFi",@"Wi-Fi"),
        @"Experimental":L(@"Catalog",@"Catálogo"),@"INFO":L(@"INFO",@"INFO"),@"ERROR":L(@"ERROR",@"ERRO")}[key]?:key;
}
static NSString *checkName(NSString *key) {
    return @{@"catalog":L(@"Search",@"Busca"),@"directory":L(@"Catalog",@"Catálogo"),
        @"featured":L(@"Featured",@"Destaques"),@"targeted":L(@"Selected chapter",@"Capítulo selecionado"),
        @"empty":L(@"No distinct series",@"Sem outra série disponível"),@"fallback":L(@"Backup search",@"Busca alternativa"),@"details":L(@"Series",@"Série"),
        @"popular":L(@"Popular",@"Populares"),@"latest":L(@"Recent",@"Recentes"),
        @"cover":L(@"Cover",@"Capa"),@"chapters":L(@"Chapters",@"Capítulos"),
        @"imageList":L(@"Page list",@"Lista de páginas"),@"reading":L(@"Reading",@"Leitura"),
        @"first":L(@"First",@"Primeiro"),@"middle":L(@"Middle",@"Meio"),@"last":L(@"Latest",@"Último"),
        @"download":L(@"Download",@"Baixar"),@"offline":L(@"Offline",@"Offline")}[key]?:key;
}
static NSArray *stepKeys(void) {
    return @[@"popular",@"latest",@"directory",@"catalog",@"details",@"cover",@"chapters",@"imageList",@"first",@"middle",@"last",@"reading",@"download",@"offline"];
}
static NSString *resultName(NSString *key) {
    return @{@"compatible":L(@"Compatible",@"Compatível"),@"partial":L(@"Partial",@"Parcial"),
        @"inconclusive":L(@"Inconclusive",@"Inconclusivo"),@"restricted":L(@"Restricted",@"Acesso restrito"),
        @"failed":L(@"Failed",@"Falha")}[key];
}
static BOOL hasFailures(NSDictionary *row) {
    for(NSNumber *code in [row[@"checks"] allValues]) if(code.integerValue) return YES;
    return NO;
}

@interface MPDiagnosticsController : MPTable
@property(copy) NSDictionary *targetBook,*targetChapter;
@end
@implementation MPDiagnosticsController {
    NSArray *_names,*_categories,*_levels,*_batch;
    NSString *_source,*_category,*_level,*_status;
    MPTask *_task;
    NSUInteger _finished,_failed,_generation;
    __weak UILabel *_statusLabel;
    NSInteger _mode;
    BOOL _heldAwake;
    unsigned long long _startBytes,_sampledMax,_batchStart;
    NSTimeInterval _sourceStart;
    NSUInteger _partial,_restricted,_inconclusive;
    NSMutableArray *_results;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=L(@"Diagnostics and logs",@"Diagnóstico e registros");
    if(self.targetChapter) self.title=L(@"Diagnose chapter",@"Diagnosticar capítulo");
    _results=[NSMutableArray array];
    NSMutableArray *names=[Sources.ordered mutableCopy];
    for(NSString *sid in [candidates().allKeys sortedArrayUsingSelector:@selector(compare:)])
        if(![names containsObject:sid]) [names addObject:sid];
    _names=names;
    _categories=@[@"App",@"Network",@"Source",@"Test",@"Image",@"Download",@"Reader",@"Storage",@"WiFi",@"Experimental"];
    _levels=@[@"INFO",@"ERROR"];
}
- (void)releaseIdleTimer {
    if(_heldAwake) UIApplication.sharedApplication.idleTimerDisabled=NO;
    _heldAwake=NO;
}
- (void)dealloc { [_task cancel]; [self releaseIdleTimer]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 4; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return s==0?(self.targetChapter?3:5):s==1?3:s==2?5:_results.count; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return @[L(@"Source checks",@"Testes de fontes"),L(@"Report filters",@"Filtros do relatório"),L(@"Logs",@"Registros"),L(@"Results by source and attempt",@"Resultados por fonte e tentativa")][s];
}
- (NSString *)batchProgress {
    return MPTestProgressLabel(_finished,_batch.count,_batch.count==1?L(@"source tested",@"fonte testada"):L(@"sources tested",@"fontes testadas"));
}
// The default grouped footer sizes its text label for the initial string on
// iOS 9. Give updates the full table width and room to wrap after rotation.
- (UIView *)tableView:(UITableView *)tv viewForFooterInSection:(NSInteger)section {
    if(section!=0||!_status) return nil;
    CGFloat inset=16;
    UIView *footer=[[UIView alloc] initWithFrame:CGRectMake(0,0,tv.bounds.size.width,76)];
    UILabel *label=[[UILabel alloc] initWithFrame:CGRectInset(footer.bounds,inset,6)];
    label.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    label.numberOfLines=0;
    label.lineBreakMode=NSLineBreakByWordWrapping;
    label.textColor=Ink();
    label.font=[UIFont systemFontOfSize:16];
    label.text=_status;
    [footer addSubview:label];
    _statusLabel=label;
    return footer;
}
- (CGFloat)tableView:(UITableView *)tv heightForFooterInSection:(NSInteger)section {
    return section==0&&_status?76:UITableViewAutomaticDimension;
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if(s==3||(!s&&_status)) return nil;
    if(!s&&self.targetChapter) return [NSString stringWithFormat:@"%@ · %@\n%@",self.targetBook[@"title"],ChapterTitle(self.targetChapter),
        L(@"Downloads a temporary copy and verifies every saved page.",@"Baixa uma cópia temporária e verifica cada página salva.")];
    if(!s) return L(@"Routine checks skip sources that passed offline reading. Choose Final check to include all enabled sources.",
        @"Os testes de rotina pulam fontes já aprovadas na leitura offline. A verificação final inclui todas as fontes ativas.");
    if(s==1) return L(@"Filters apply to viewing, copying, export and Wi-Fi.",@"Os filtros valem para visualização, cópia, exportação e Wi-Fi.");
    return L(@"Up to 2 MiB on this iPad. Clearing removes all log entries. Source test history is separate.",
        @"Até 2 MiB neste iPad. Limpar apaga todos os registros. O histórico de testes de cada fonte é separado.");
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    if(ip.section==3) {
        UITableViewCell *row=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
        StyleCell(row);
        NSDictionary *item=_results[ip.row];
        row.textLabel.text=item[@"heading"]; row.textLabel.numberOfLines=3;
        row.detailTextLabel.text=item[@"summary"]; row.detailTextLabel.numberOfLines=3;
        row.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
        return row;
    }
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    StyleCell(cell);
    NSInteger r=ip.row;
    if(!ip.section) {
        if(self.targetChapter) r+=2;
        cell.textLabel.text=@[L(@"Quick test of pending sources",@"Teste rápido das fontes pendentes"),L(@"Pending catalogs",@"Catálogos pendentes"),
            self.targetChapter?L(@"Test this chapter",@"Testar este capítulo"):L(@"Full compatibility test",@"Teste completo de compatibilidade"),
            L(@"Detailed logging",@"Registros detalhados"),L(@"Include online series and chapter in logs",@"Incluir série online e capítulo nos registros")][r];
        if(r>=3) {
            UISwitch *sw=[UISwitch new]; sw.on=r==3?MPVerbose():[Prefs()[@"logTitles"] boolValue]; sw.tag=r; sw.onTintColor=Accent();
            [sw addTarget:self action:@selector(detail:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView=sw;
        } else if(_batch) {
            if(r==_mode) cell.textLabel.text=L(@"Stop tests",@"Parar testes");
            else cell.textLabel.textColor=Muted();
        }
    } else if(ip.section==1) {
        cell.textLabel.text=@[L(@"Source",@"Fonte"),L(@"Category",@"Categoria"),L(@"Severity",@"Gravidade")][r];
        cell.detailTextLabel.text=(r==0?(_source?sourceName(_source):nil):filterLabel(r==1?_category:_level))?:L(@"All",@"Todos");
        cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    } else {
        cell.textLabel.text=@[L(@"View logs",@"Ver registros"),L(@"Copy logs",@"Copiar registros"),L(@"Export text file",@"Exportar arquivo de texto"),
            L(@"Share via Wi-Fi",@"Compartilhar por Wi-Fi"),L(@"Clear logs",@"Limpar registros")][r];
        cell.textLabel.textColor=r==4?UIColor.redColor:Accent();
    }
    return cell;
}
- (void)detail:(UISwitch *)sw {
    if(sw.tag==4) Prefs()[@"logTitles"]=@(sw.on);
    else { MPLogDetail(sw.on); Prefs()[@"verboseLog"]=@(sw.on); }
    [Store changed];
}
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    return ip.section==3?148:44;
}
- (void)appendResult:(NSDictionary *)row source:(NSString *)sid {
    NSMutableArray *summary=[NSMutableArray array],*details=[NSMutableArray array];
    if(row[@"method"]) {
        NSString *selection=checkName(row[@"method"]);
        if([row[@"page"] integerValue]>0) selection=[selection stringByAppendingFormat:@" · p. %@",row[@"page"]];
        [details addObject:selection]; [summary addObject:selection];
    }
    for(NSString *key in stepKeys()) {
        NSNumber *code=row[@"checks"][key];
        if(!code) continue;
        NSString *name=checkName(key);
        [summary addObject:[NSString stringWithFormat:@"%@ %@",name,code.integerValue?@"×":@"✓"]];
        [details addObject:[NSString stringWithFormat:@"%@ · %@",name,code.integerValue?Reason(code.integerValue):@"OK"]];
    }
    NSString *heading=[NSString stringWithFormat:@"%@ · %@ %@ · %@",sourceName(sid),L(@"Attempt",@"Tentativa"),row[@"attempt"],
        row[@"outcome"]?resultName(row[@"outcome"]):hasFailures(row)?L(@"Issue",@"Falha"):L(@"Passed",@"Passou")];
    NSString *title=MPText(row[@"seriesTitle"]);
    if(title.length) {
        heading=[heading stringByAppendingFormat:@"\n%@",title];
    }
    [_results addObject:@{@"heading":heading,@"summary":[summary componentsJoinedByString:@"   "],@"details":[details componentsJoinedByString:@"\n"]}];
}
- (void)nextCheck {
    if(!_batch) return;
    if(_finished==_batch.count) {
        _status=[NSString stringWithFormat:L(@"%@ · Passed %@ · Partial %@ · Failed %@ · Restricted %@ · Inconclusive %@",@"%@ · Sucesso %@ · Parcial %@ · Falha %@ · Restrito %@ · Inconclusivo %@"),
            [self batchProgress],@(_finished-_failed-_partial-_restricted-_inconclusive),@(_partial),@(_failed),@(_restricted),@(_inconclusive)];
        MPEvent(nil,@"Test",0,[NSString stringWithFormat:@"%@ · Passed %@ · Partial %@ · Failed %@ · Restricted %@ · Inconclusive %@",
            MPTestProgress(_finished,_batch.count,NO),@(_finished-_failed-_partial-_restricted-_inconclusive),@(_partial),@(_failed),@(_restricted),@(_inconclusive)]);
        if(_mode==2&&MPVerbose()) {
            NSUInteger generation=_generation;
            __weak MPDiagnosticsController *owner=self;
            unsigned long long start=_batchStart;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,10*NSEC_PER_SEC),dispatch_get_main_queue(),^{
                MPDiagnosticsController *vc=owner;
                if(!vc||vc->_generation!=generation||vc->_batch||!MPVerbose()) return;
                MPEvent(nil,@"Test",0,[NSString stringWithFormat:@"Batch resident bytes start=%@ after10s=%@",@(start),@(residentBytes())]);
            });
        }
        _task=nil; _batch=nil; [self releaseIdleTimer]; [self.tableView reloadData]; return;
    }
    NSString *sid=_batch[_finished];
    _sourceStart=[NSDate timeIntervalSinceReferenceDate];
    _startBytes=_sampledMax=residentBytes();
    _status=[NSString stringWithFormat:@"%@ · %@",[self batchProgress],sourceName(sid)];
    [self.tableView reloadData];
    NSUInteger token=_generation;
    __weak MPDiagnosticsController *weak=self;
    MPReply finish=^(id value,NSInteger error){
        MPDiagnosticsController *vc=weak;
        if(!vc||vc->_generation!=token) return;
        vc->_finished++;
        if(vc->_mode==1) {
            if(error) vc->_failed++;
            MPEvent(sid,@"Experimental",error,value);
            [vc appendResult:@{@"attempt":@1,@"checks":@{@"catalog":@(error)}} source:sid];
        } else {
            NSArray *rows=[Sources displayRowsForProbe:vc->_task];
            NSString *outcome=rows.lastObject[@"outcome"];
            if([outcome isEqual:@"restricted"]) vc->_restricted++;
            else if([outcome isEqual:@"inconclusive"]) vc->_inconclusive++;
            else if(error) vc->_failed++;
            else if([outcome isEqual:@"partial"]) vc->_partial++;
            for(NSDictionary *row in rows) [vc appendResult:row source:sid];
        }
        // Drop this source's in-memory catalog after its temporary files are gone.
        if(vc->_mode==2&&!vc.targetChapter) [Sources clearCache:sid];
        if(MPVerbose()) {
            unsigned long long end=residentBytes();
            MPEvent(sid,@"Test",0,[NSString stringWithFormat:@"Duration %.1fs · resident bytes start=%@ sampledMax=%@ end=%@",
                [NSDate timeIntervalSinceReferenceDate]-vc->_sourceStart,@(vc->_startBytes),@(MAX(end,vc->_sampledMax)),@(end)]);
        }
        vc->_task=nil;
        dispatch_async(dispatch_get_main_queue(),^{
            if(vc->_generation==token) [vc nextCheck];
        });
    };
    if(_mode==2) {
        _task=[Sources compatibility:sid book:self.targetBook chapter:self.targetChapter
            status:^(NSString *step,NSUInteger attempt,NSUInteger page,NSUInteger count){
                MPDiagnosticsController *vc=weak;
                if(!vc||vc->_generation!=token) return;
                if(MPVerbose()&&(!page||page%8==0||page==count)) {
                    unsigned long long bytes=residentBytes();
                    if(bytes>vc->_sampledMax) vc->_sampledMax=bytes;
                }
                NSString *status=[NSString stringWithFormat:@"%@ · %@ · %@ %@ · %@ %@",[vc batchProgress],sourceName(sid),L(@"Attempt",@"Tentativa"),@(MAX(1,attempt)),checkName(step),count?[NSString stringWithFormat:@"%@/%@",@(page),@(count)]:@""];
                if([status isEqual:vc->_status]) return;
                vc->_status=status;
                vc->_statusLabel.text=status;
            } decode:^(NSData *data,dispatch_block_t pass,dispatch_block_t fail){
                Decode(data,768,1024,NO,NO,^(UIImage *image){ if(image) pass(); else fail(); });
            } reply:finish];
        return;
    }
    if(_mode==0) {
        _task=[Sources test:sid decode:^(NSData *data,dispatch_block_t pass,dispatch_block_t fail){
            Decode(data,768,1024,NO,NO,^(UIImage *image){ if(image) pass(); else fail(); });
        } reply:finish];
        return;
    }
    NSTimeInterval start=[NSDate timeIntervalSinceReferenceDate];
    _task=[Dex.http get:MPCandidateURLs()[sid] priority:1 jsonBody:nil reply:^(id response,NSInteger error){
        NSData *data=response[@"bytes"];
        NSTimeInterval ms=1000*([NSDate timeIntervalSinceReferenceDate]-start);
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{ @autoreleasepool {
            NSUInteger count=MPCatalogCount(data,[sid isEqual:@"atsumaru"]||[sid isEqual:@"mangaball"]);
            NSString *summary=[NSString stringWithFormat:@"Catalog %@ %.0fms bytes=%@ entries=%@",
                error?@"failed":count?@"parsed":@"unrecognized",ms,@(data.length),@(count)];
            dispatch_async(dispatch_get_main_queue(),^{finish(summary,error?error:(count?0:-5));});
        }});
    }];
}
- (void)run:(NSInteger)mode scope:(NSUInteger)scope {
    if(_batch) {
        if(mode!=_mode) return;
        _status=[NSString stringWithFormat:@"%@ · %@",[self batchProgress],L(@"Tests stopped",@"Testes interrompidos")];
        _generation++; [_task cancel]; _task=nil; _batch=nil;
        [self releaseIdleTimer];
        MPEvent(nil,@"Test",0,@"Batch stopped"); [self.tableView reloadData]; return;
    }
    BOOL all=scope>0;
    NSMutableArray *enabled=[NSMutableArray array];
    for(NSString *sid in Sources.ordered)
        if(![sid isEqual:@"cubari"]&&[[Sources settings:sid][@"enabled"] boolValue]) [enabled addObject:sid];
    _batch=mode==1?[MPCandidateURLs().allKeys sortedArrayUsingSelector:@selector(compare:)]:enabled;
    if(self.targetChapter) _batch=@[self.targetBook[@"source"]];
    else _batch=[Sources diagnosticSources:_batch includeVerified:all];
    if(scope==2&&!self.targetChapter) {
        NSMutableArray *focus=[NSMutableArray array];
        for(NSString *sid in @[@"md",@"weebcentral",@"mangapill",@"mangaread",@"mangademon",@"mangaball"])
            if([_batch containsObject:sid]) [focus addObject:sid];
        _batch=focus;
    }
    _mode=mode; _finished=_failed=_partial=_restricted=_inconclusive=0; _generation++; [_results removeAllObjects];
    if(!_batch.count) { _batch=nil; _status=all?L(@"Enable a source first.",@"Ative uma fonte primeiro."):L(@"No pending sources for this test.",@"Nenhuma fonte pendente para este teste."); [self.tableView reloadData]; return; }
    if(mode==2&&!UIApplication.sharedApplication.idleTimerDisabled) {
        _heldAwake=YES;
        UIApplication.sharedApplication.idleTimerDisabled=YES;
    }
    _batchStart=residentBytes();
    MPEvent(nil,@"Test",0,scope==2?@"Focused batch":self.targetChapter?@"Selected chapter":@[@"Pending quick batch",@"Pending catalog batch",all?@"Final compatibility batch":@"Pending compatibility batch"][mode]);
    [self nextCheck];
}
- (void)presentReport:(NSString *)text action:(NSInteger)row {
    if(row==0) {
        UIViewController *view=[UIViewController new];
        view.title=L(@"Logs",@"Registros");
        UITextView *log=[UITextView new]; log.editable=NO; log.backgroundColor=Canvas(); log.textColor=Ink();
        log.font=[UIFont fontWithName:@"Menlo" size:14]?:[UIFont systemFontOfSize:14];
        log.text=text; view.view=log;
        [self.navigationController pushViewController:view animated:YES];
    } else if(row==1) {
        UIPasteboard.generalPasteboard.string=text;
        Alert(self,self.title,L(@"Report copied.",@"Relatório copiado."));
    } else if(row==2) {
        NSString *path=[NSTemporaryDirectory() stringByAppendingPathComponent:@"MangaPad-report.txt"];
        if(![text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL]) { Alert(self,self.title,Reason(-14)); return; }
        UIActivityViewController *share=[[UIActivityViewController alloc] initWithActivityItems:@[[NSURL fileURLWithPath:path]] applicationActivities:nil];
        share.popoverPresentationController.sourceView=self.tableView;
        share.popoverPresentationController.sourceRect=[self.tableView rectForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:2]];
        share.completionWithItemsHandler=^(NSString *type,BOOL done,NSArray *items,NSError *error){
            [NSFileManager.defaultManager removeItemAtPath:path error:NULL];
        };
        [self presentViewController:share animated:YES completion:nil];
    } else [self.navigationController pushViewController:MPShareReport(text) animated:YES];
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSInteger r=ip.row;
    if(ip.section==3) {
        NSDictionary *row=_results[r]; Alert(self,row[@"heading"],row[@"details"]); return;
    }
    if(!ip.section) {
        if(self.targetChapter) r+=2;
        if(r==2&&!_batch&&!self.targetChapter)
            Choose(self,L(@"Sample three chapters and download one temporary chapter per attempt?",@"Testar três capítulos e baixar um capítulo temporário por tentativa?"),@[L(@"Pending sources only",@"Somente fontes pendentes"),L(@"Final check · all enabled",@"Verificação final · todas as ativas"),L(@"Focused check · six sources",@"Teste específico · seis fontes")],^(NSUInteger choice){ [self run:2 scope:choice]; });
        else if(r<3) [self run:r scope:0];
        return;
    }
    if(ip.section==1) {
        NSArray *keys=@[_names,_categories,_levels][r];
        NSMutableArray *labels=[NSMutableArray arrayWithObject:L(@"All",@"Todos")];
        for(NSString *key in keys) [labels addObject:r?filterLabel(key):sourceName(key)];
        Choose(self,[tv cellForRowAtIndexPath:ip].textLabel.text,labels,^(NSUInteger choice){
            NSString *value=choice?keys[choice-1]:nil;
            if(!r) self->_source=value; else if(r==1) self->_category=value; else self->_level=value;
            [tv reloadData];
        });
    } else if(r==4) {
        Choose(self,L(@"Clear all logs?",@"Apagar todos os registros?"),@[L(@"Clear all",@"Apagar tudo")],^(NSUInteger index){
            MPLogClear(^(BOOL ok){ Alert(self,self.title,ok?L(@"Logs cleared.",@"Registros apagados."):Reason(-14)); });
        });
    } else {
        NSString *header=reportHeader();
        MPLogRead(_source,_category,_level,^(NSString *body){
            if(self.navigationController.topViewController!=self||self.presentedViewController) return;
            if(!body.length) { Alert(self,self.title,L(@"No matching logs.",@"Nenhum registro encontrado.")); return; }
            if(!r&&body.length>64000) {
                NSRange line=[body rangeOfString:@"\n" options:0 range:NSMakeRange(body.length-64000,64000)];
                body=[@"Recent entries only\n" stringByAppendingString:[body substringFromIndex:NSMaxRange(line)]];
            }
            [self presentReport:[header stringByAppendingString:body] action:r];
        });
    }
}
@end
UIViewController *MPDiagnostics(void) {
    return [[MPDiagnosticsController alloc] initWithStyle:UITableViewStyleGrouped];
}

UIViewController *MPChapterDiagnostic(NSDictionary *book,NSDictionary *chapter) {
    MPDiagnosticsController *vc=[[MPDiagnosticsController alloc] initWithStyle:UITableViewStyleGrouped];
    vc.targetBook=book; vc.targetChapter=chapter;
    return vc;
}

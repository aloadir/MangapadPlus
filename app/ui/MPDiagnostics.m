#import "MPUI.h"
#include <sys/utsname.h>
#include <mach/mach.h>

static NSDictionary *candidates(void) {
    return @{@"mangademon":@"Manga Demon",@"mangahub":@"MangaHub",@"mangafreak":@"MangaFreak",
        @"mangakatana":@"MangaKatana",@"atsumaru":@"Atsumaru",@"mangaball":@"MangaBall"};
}
static NSString *sourceName(NSString *sid) {
    return candidates()[sid]?:Site(sid);
}
static NSString *reportHeader(void) {
    struct utsname device={0}; uname(&device);
    vm_statistics_data_t stats={0};
    mach_msg_type_number_t n=HOST_VM_INFO_COUNT;
    mach_port_t host=mach_host_self();
    kern_return_t status=host_statistics(host,HOST_VM_INFO,(host_info_t)&stats,&n);
    mach_port_deallocate(mach_task_self(),host);
    NSDictionary *fs=[NSFileManager.defaultManager attributesOfFileSystemForPath:Store.root error:NULL];
    return [NSString stringWithFormat:@"MangaPad+ 1.1.0-beta.3 | %s | iOS %@ | %@\nFree RAM (estimate) %@ | Free storage %@ | Detailed %@\n",
        device.machine,UIDevice.currentDevice.systemVersion,Prefs()[@"uiLang"]?:@"en",
        status==KERN_SUCCESS?MPSize((unsigned long long)stats.free_count*4096):@"?",
        MPSize([fs[NSFileSystemFreeSize] unsignedLongLongValue]),MPVerbose()?@"on":@"off"];
}

@interface MPDiagnosticsController : MPTable
@end
@implementation MPDiagnosticsController {
    NSArray *_names,*_categories,*_levels,*_batch;
    NSString *_source,*_category,*_level,*_status;
    MPTask *_task;
    NSUInteger _index,_failed,_generation;
    BOOL _experimental;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=L(@"Diagnostics and logs",@"Diagnóstico e registros");
    NSMutableArray *names=[Sources.ordered mutableCopy];
    for(NSString *sid in [candidates().allKeys sortedArrayUsingSelector:@selector(compare:)])
        if(![names containsObject:sid]) [names addObject:sid];
    _names=names;
    _categories=@[@"App",@"Network",@"Source",@"Test",@"Image",@"Download",@"Reader",@"Storage",@"WiFi",@"Experimental"];
    _levels=@[@"INFO",@"ERROR"];
}
- (void)dealloc { [_task cancel]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 3; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return s==0?3:s==1?3:5; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return @[L(@"Source checks",@"Testes de fontes"),L(@"Report filters",@"Filtros do relatório"),L(@"Logs",@"Registros")][s];
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if(!s) return _status?:L(@"Enabled sources use the quick test. Cubari needs a link. Experimental checks only test catalog access.",
        @"Fontes ativas usam o teste rápido. Cubari exige um link. Os testes experimentais verificam apenas o acesso ao catálogo.");
    if(s==1) return L(@"Filters apply to viewing, copying, export and Wi-Fi.",@"Os filtros valem para visualização, cópia, exportação e Wi-Fi.");
    return L(@"Up to 2 MiB on this iPad. Clearing removes all log entries. Source test history is separate.",
        @"Até 2 MiB neste iPad. Limpar apaga todos os registros. O histórico de testes de cada fonte é separado.");
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    StyleCell(cell);
    NSInteger r=ip.row;
    if(!ip.section) {
        cell.textLabel.text=@[L(@"Test all enabled sources",@"Testar todas as fontes ativas"),L(@"Test experimental sources",@"Testar fontes experimentais"),L(@"Detailed logging",@"Registros detalhados")][r];
        if(r==2) {
            UISwitch *sw=[UISwitch new]; sw.on=MPVerbose(); sw.onTintColor=Accent();
            [sw addTarget:self action:@selector(detail:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView=sw;
        } else if(_batch) {
            if(r==_experimental) cell.textLabel.text=L(@"Stop tests",@"Parar testes");
            else cell.textLabel.textColor=Muted();
        }
    } else if(ip.section==1) {
        cell.textLabel.text=@[L(@"Source",@"Fonte"),L(@"Category",@"Categoria"),L(@"Severity",@"Gravidade")][r];
        cell.detailTextLabel.text=(r==0?(_source?sourceName(_source):nil):r==1?_category:_level)?:L(@"All",@"Todos");
        cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    } else {
        cell.textLabel.text=@[L(@"View logs",@"Ver registros"),L(@"Copy logs",@"Copiar registros"),L(@"Export text file",@"Exportar arquivo de texto"),
            L(@"Share via Wi-Fi",@"Compartilhar por Wi-Fi"),L(@"Clear logs",@"Limpar registros")][r];
        cell.textLabel.textColor=r==4?UIColor.redColor:Accent();
    }
    return cell;
}
- (void)detail:(UISwitch *)sw {
    MPLogDetail(sw.on); Prefs()[@"verboseLog"]=@(sw.on); [Store changed];
}
- (void)nextCheck {
    if(!_batch) return;
    if(_index==_batch.count) {
        _status=[NSString stringWithFormat:L(@"Checks finished · %@ passed · %@ failed. See logs for details.",@"Testes concluídos · %@ passaram · %@ falharam. Veja os registros."),@(_index-_failed),@(_failed)];
        _task=nil; _batch=nil; [self.tableView reloadData]; return;
    }
    NSString *sid=_batch[_index++];
    _status=[NSString stringWithFormat:@"%@/%@ · %@",@(_index),@(_batch.count),sourceName(sid)];
    [self.tableView reloadData];
    NSUInteger token=_generation;
    __weak MPDiagnosticsController *weak=self;
    MPReply finish=^(id value,NSInteger error){
        MPDiagnosticsController *vc=weak;
        if(!vc||vc->_generation!=token) return;
        if(error) vc->_failed++;
        if(vc->_experimental) MPEvent(sid,@"Experimental",error,value);
        [vc nextCheck];
    };
    if(!_experimental) {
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
- (void)run:(BOOL)experimental {
    if(_batch) {
        if(experimental!=_experimental) return;
        _generation++; [_task cancel]; _task=nil; _batch=nil;
        _status=L(@"Tests stopped",@"Testes interrompidos");
        MPEvent(nil,@"Test",0,@"Batch stopped"); [self.tableView reloadData]; return;
    }
    NSMutableArray *enabled=[NSMutableArray array];
    for(NSString *sid in Sources.ordered)
        if(![sid isEqual:@"cubari"]&&[[Sources settings:sid][@"enabled"] boolValue]) [enabled addObject:sid];
    _batch=experimental?[MPCandidateURLs().allKeys sortedArrayUsingSelector:@selector(compare:)]:enabled;
    _experimental=experimental; _index=_failed=0; _generation++;
    MPEvent(nil,@"Test",0,experimental?@"Experimental catalog batch":@"Enabled quick batch");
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
    if(!ip.section) { if(r<2) [self run:r==1]; return; }
    if(ip.section==1) {
        NSArray *keys=@[_names,_categories,_levels][r];
        NSMutableArray *labels=[NSMutableArray arrayWithObject:L(@"All",@"Todos")];
        for(NSString *key in keys) [labels addObject:r?key:sourceName(key)];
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
                body=[L(@"Recent entries only\n",@"Apenas registros recentes\n") stringByAppendingString:[body substringFromIndex:NSMaxRange(line)]];
            }
            [self presentReport:[header stringByAppendingString:body] action:r];
        });
    }
}
@end
UIViewController *MPDiagnostics(void) {
    return [[MPDiagnosticsController alloc] initWithStyle:UITableViewStyleGrouped];
}

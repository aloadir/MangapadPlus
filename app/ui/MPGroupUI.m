#import "MPUI.h"

void MPReadLocal(UIViewController *vc,NSString *key) {
    BOOL dir=[key hasPrefix:@"dir:"];
    NSString *kind=dir?@"dir":@"file",*path=[key substringFromIndex:dir?4:5];
    NSDictionary *chapter=@{@"kind":kind,@"ident":path,@"title":path.lastPathComponent};
    NSDictionary *book=@{@"source":kind,@"ident":path,@"title":path.lastPathComponent};
    [vc presentViewController:Reader(book,@[chapter],chapter) animated:YES completion:nil];
}
void MPPinFolder(NSString *path,BOOL pin) {
    NSMutableArray *pinned=[Prefs()[@"pinnedFolders"] mutableCopy]?:[NSMutableArray array];
    [pinned removeObject:path];
    if(pin) [pinned insertObject:path atIndex:0];
    Prefs()[@"pinnedFolders"]=pinned;
    [Store changed]; [Store flush];
}
static void failed(UIViewController *vc) {
    Alert(vc,L(@"Could not finish",@"Não foi possível concluir"),
        L(@"Check the filename and free space. Some items may already have moved. Check On this iPad before retrying.",
          @"Confira o nome e o espaço disponível. Alguns itens podem ter sido movidos. Verifique Neste iPad antes de tentar novamente."));
}
static void prompt(UIViewController *vc,NSString *title,NSString *value,void (^done)(NSString *)) {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleAlert];
    a.view.tintColor=Swatch([Prefs()[@"accent"] unsignedIntegerValue],NO);
    [a addTextFieldWithConfigurationHandler:^(UITextField *field){ field.text=value; field.clearButtonMode=UITextFieldViewModeAlways; }];
    __weak UITextField *field=a.textFields.firstObject;
    [a addAction:[UIAlertAction actionWithTitle:L(@"Cancel",@"Cancelar") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"Save",@"Salvar") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){
        done([field.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]);
    }]];
    [vc presentViewController:a animated:YES completion:nil];
}
static void destination(UIViewController *vc,NSArray *paths,NSString *fixed,dispatch_block_t done) {
    void (^move)(NSString *)=^(NSString *name){
        if(MPGroupFiles(Store,paths,name)) done(); else failed(vc);
    };
    if(fixed) { move(fixed); return; }
    NSMutableArray *groups=[NSMutableArray arrayWithObject:L(@"New group…",@"Novo grupo…")];
    for(NSDictionary *r in MPFolder(MPGroupRoot(Store))) if([r[@"dir"] boolValue]) [groups addObject:[r[@"path"] lastPathComponent]];
    Choose(vc,L(@"Move to group",@"Mover para o grupo"),groups,^(NSUInteger i){
        if(i) move(groups[i]);
        else prompt(vc,groups[0],MPSeriesName(paths.firstObject)?:@"",move);
    });
}

@interface MPGrouping : MPTable
@property(copy) NSArray *rows;
@property(copy) NSString *target;
@property BOOL automatic;
@end
@implementation MPGrouping {
    NSMutableIndexSet *_selected;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=_automatic?L(@"Review groups",@"Revisar grupos"):L(@"Choose files",@"Escolher arquivos");
    _selected=[NSMutableIndexSet indexSet];
    if(_automatic) [_selected addIndexesInRange:NSMakeRange(0,_rows.count)];
    self.tableView.rowHeight=62;
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:nil style:UIBarButtonItemStyleDone target:self action:@selector(commitGroups)];
    [self updateAction];
}
- (void)updateAction {
    self.navigationItem.rightBarButtonItem.enabled=_selected.count>0;
    self.navigationItem.rightBarButtonItem.title=[NSString stringWithFormat:@"%@ (%lu)",_automatic||_target?L(@"Move",@"Mover"):L(@"Next",@"Avançar"),(unsigned long)_selected.count];
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)section { return _rows.count; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)section {
    return _automatic?L(@"Select groups to create or extend",@"Selecione os grupos a criar ou ampliar"):_target?:L(@"On this iPad",@"Neste iPad");
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c=[tv dequeueReusableCellWithIdentifier:@"choice"];
    if(!c) c=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"choice"];
    StyleCell(c);
    NSDictionary *r=_rows[ip.row];
    c.textLabel.text=_automatic?r[@"name"]:[r[@"path"] lastPathComponent];
    if(_automatic) {
        NSArray *files=r[@"paths"];
        c.detailTextLabel.text=[NSString stringWithFormat:@"%@  ·  %@",@(files.count),[[files valueForKey:@"lastPathComponent"] componentsJoinedByString:@", "]];
    } else c.detailTextLabel.text=MPSize([r[@"size"] unsignedLongLongValue]);
    c.accessoryType=[_selected containsIndex:ip.row]?UITableViewCellAccessoryCheckmark:UITableViewCellAccessoryNone;
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:NO];
    if([_selected containsIndex:ip.row]) [_selected removeIndex:ip.row]; else [_selected addIndex:ip.row];
    [self updateAction]; [tv reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
}
- (void)commitGroups {
    NSArray *chosen=[_rows objectsAtIndexes:_selected];
    dispatch_block_t done=^{ [self.navigationController popViewControllerAnimated:YES]; };
    if(!_automatic) { destination(self,[chosen valueForKey:@"path"],_target,done); return; }
    NSUInteger count=0;
    for(NSDictionary *group in chosen) count+=[group[@"paths"] count];
    NSString *title=[NSString stringWithFormat:L(@"Move %lu files into %lu groups?",@"Mover %lu arquivos para %lu grupos?"),(unsigned long)count,(unsigned long)chosen.count];
    Choose(self,title,@[L(@"Move files",@"Mover arquivos")],^(NSUInteger i){
        for(NSDictionary *g in chosen) if(!MPGroupFiles(Store,g[@"paths"],g[@"name"])) { failed(self); return; }
        done();
    });
}
@end
static void chooseFiles(UIViewController *vc,BOOL automatic,NSString *target) {
    NSArray *all=MPFolder(MPGroupRoot(Store));
    NSMutableArray *loose=[NSMutableArray array];
    for(NSDictionary *row in all) if(![row[@"dir"] boolValue]&&![row[@"pending"] boolValue]) [loose addObject:row];
    MPGrouping *picker=[[MPGrouping alloc] initWithStyle:UITableViewStyleGrouped];
    picker.rows=automatic?MPGroupPlan(all):loose;
    if(!picker.rows.count) {
        Alert(vc,L(@"Group files",@"Agrupar arquivos"),automatic?
            L(@"No matching titles found. Try Choose files.",@"Nenhum título correspondente. Use Escolher arquivos."):
            L(@"No loose files on this iPad.",@"Não há arquivos avulsos neste iPad."));
        return;
    }
    picker.automatic=automatic; picker.target=target;
    [vc.navigationController pushViewController:picker animated:YES];
}
void MPOrganize(UIViewController *vc) {
    Choose(vc,L(@"Group files",@"Agrupar arquivos"),@[L(@"Choose files…",@"Escolher arquivos…"),L(@"Group by name…",@"Agrupar por nome…")],
        ^(NSUInteger i){ chooseFiles(vc,i==1,nil); });
}
void MPEditLocal(UIViewController *vc,NSString *path,BOOL folder,dispatch_block_t refresh) {
    NSString *name=path.lastPathComponent;
    NSMutableArray *actions=[NSMutableArray arrayWithObjects:L(@"Rename",@"Renomear"),folder?L(@"Add files",@"Adicionar arquivos"):L(@"Add to group",@"Adicionar ao grupo"),nil];
    if(folder) [actions addObject:L(@"Ungroup",@"Desagrupar")];
    [actions addObject:L(@"Delete from iPad",@"Apagar do iPad")];
    Choose(vc,name,actions,^(NSUInteger i){
        if(!i) {
            prompt(vc,actions[i],folder?name:name.stringByDeletingPathExtension,^(NSString *newName){
                if(MPRenameLocal(Store,path,newName)) refresh(); else failed(vc);
            });
        } else if(i==1) {
            if(folder) chooseFiles(vc,NO,name);
            else destination(vc,@[path],nil,refresh);
        } else if(folder&&i==2) {
            Choose(vc,L(@"Move contents to On this iPad and remove the empty folder?",@"Mover o conteúdo para Neste iPad e remover a pasta vazia?"),@[actions[i]],^(NSUInteger j){
                if(MPUngroup(Store,path)) refresh(); else failed(vc);
            });
        } else {
            NSString *message=folder?L(@"Permanently delete this folder and everything in it?",@"Apagar permanentemente esta pasta e todo o conteúdo?"):
                L(@"Permanently delete this file?",@"Apagar permanentemente este arquivo?");
            UIAlertController *a=[UIAlertController alertControllerWithTitle:name message:message preferredStyle:UIAlertControllerStyleAlert];
            a.view.tintColor=Swatch([Prefs()[@"accent"] unsignedIntegerValue],NO);
            [a addAction:[UIAlertAction actionWithTitle:L(@"Cancel",@"Cancelar") style:UIAlertActionStyleCancel handler:nil]];
            [a addAction:[UIAlertAction actionWithTitle:actions[i] style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action){
                if(MPDeleteLocal(Store,path)) refresh(); else failed(vc);
            }]];
            [vc presentViewController:a animated:YES completion:nil];
        }
    });
}

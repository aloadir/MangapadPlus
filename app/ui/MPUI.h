#import <UIKit/UIKit.h>
#import "../core/MPOffline.h"
extern MPDownloads *Downloads;
extern MPUpdates *Updates;
UIViewController *FilesScreen(void);
UIViewController *MPFolderScreen(NSString *path);
void MPReadLocal(UIViewController *vc,NSString *key);
void MPScanLibrary(void (^reply)(NSArray *,NSArray *));
void MPOrganize(UIViewController *vc);
void MPEditLocal(UIViewController *vc,NSString *path,BOOL folder,dispatch_block_t refresh);
void MPPinFolder(NSString *path,BOOL pin);
BOOL ReceiveFile(UIWindow *window,NSURL *url);
UIImage *FileThumbnail(NSString *path);
UIViewController *DownloadScreen(void);
UIViewController *UpdateScreen(void);
NSString *DownloadStatus(NSDictionary *job);

extern MPStore *Store;
extern MPSources *Sources;
extern MPDex *Dex;
NSMutableDictionary *Prefs(void);
NSString *L(NSString *en,NSString *pt);
NSString *Site(NSString *sid);
NSString *BookID(NSDictionary *book);
NSString *ChapterTitle(NSDictionary *chapter);
NSString *ModeName(NSString *mode);
NSString *Reason(NSInteger code);
BOOL Dark(void);
#import "MPPalette.h"
UIColor *MPShade(NSUInteger index,MPTone role);
NSString *MPTechnicalSize(unsigned long long bytes);
NSString *MPSize(unsigned long long bytes);
NSString *MPTime(NSTimeInterval stamp);
NSString *MPDay(NSString *date);
NSString *MPLanguageName(NSString *code);
UIColor *Canvas(void);
UIColor *Panel(void);
UIColor *Ink(void);
UIColor *Muted(void);
UIColor *Accent(void);
UIColor *ReaderAccent(void);
UIColor *Swatch(NSUInteger index,BOOL dark);
void StyleTable(UITableView *table);
void StyleCell(UITableViewCell *cell);
@interface MPTable : UITableViewController
@end
UIButton *Button(NSString *text,id target,SEL action);
void Alert(UIViewController *vc,NSString *title,NSString *message);
void Choose(UIViewController *vc,NSString *title,NSArray *items,void (^select)(NSUInteger));
void Website(NSString *source);
UIViewController *MPHome(NSUInteger selected);
UIViewController *Catalog(BOOL library);
UIViewController *Series(NSDictionary *book,NSString *libraryKey);
UIViewController *Settings(NSString *source);
UIViewController *Reader(NSDictionary *book,NSArray *feed,NSDictionary *chapter);
void ChooseLanguages(UIViewController *vc,dispatch_block_t changed);
int EdgeMask(UIImage *image);
NSArray *BackgroundNames(void);
unsigned long long CoverBytes(void);
void MPDecodeWanted(NSData *data,CGFloat width,CGFloat height,BOOL zoom,BOOL cover,BOOL (^wanted)(void),void (^done)(UIImage *));
void Decode(NSData *bytes,CGFloat width,CGFloat height,BOOL zoom,BOOL cover,void (^done)(UIImage *));
void Cover(UIImageView *view,NSDictionary *book);
void ClearCovers(void);
void ForgetCovers(NSArray *keys);
void PinCover(NSDictionary *book,UIImage *image);
void SetPicture(UIView *view,UIImage *image);

UIViewController *MPDiagnostics(void);
UIViewController *MPShareReport(NSString *report);
UIViewController *MPChapterDiagnostic(NSDictionary *book,NSDictionary *chapter);

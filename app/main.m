#import <UIKit/UIKit.h>
#import "ui/MPUI.h"
#include <curl/curl.h>
#include <webp/decode.h>
#include <zlib.h>

@interface MPDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) MPStore *store;
@property(nonatomic, strong) MPDex *dex;
@property(nonatomic, strong) MPSources *sources;
@property(nonatomic, strong) UIWindow *window;
@end

MPDownloads *Downloads;
MPUpdates *Updates;
@implementation MPDelegate {
    UIBackgroundTaskIdentifier _background;
}
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.store = [[MPStore alloc] initWithRoot:@"/var/mobile/Documents/MangaPadPlus"];
    [MPDownloads clearAbandonedProbes];
    MPLogStart(self.store.root,[self.store.state[@"settings"][@"verboseLog"] boolValue]);
    MPEvent(nil,@"App",0,@"Launch 1.1.0-rc.2");
    NSString *ca = [[NSBundle mainBundle] pathForResource:@"cacert" ofType:@"pem"];
    self.dex = [[MPDex alloc] initWithHTTP:[[MPHTTP alloc] initWithCA:ca]];
    self.dex.language = self.store.state[@"settings"][@"uiLang"] ?: @"en";
    self.dex.languages = self.store.state[@"settings"][@"langs"];
    self.sources = [[MPSources alloc] initWithStore:self.store dex:self.dex];
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    Store=self.store; Sources=self.sources; Dex=self.dex;
    _background=UIBackgroundTaskInvalid;
    Downloads=[[MPDownloads alloc] initWithStore:Store sources:Sources];
    Updates=[[MPUpdates alloc] initWithStore:Store sources:Sources];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(activity:) name:@"MPDownloadsChanged" object:Downloads];
    self.window.tintColor=Accent();
    self.window.rootViewController = MPHome(([Store.state[@"library"] count]||[Prefs()[@"pinnedFolders"] count]||MPFolder(MPGroupRoot(Store)).count)?0:1);
    [self.window makeKeyAndVisible];
    NSLog(@"%s, zlib %s, WebP %x", curl_version(), zlibVersion(), WebPGetDecoderVersion());
    return YES;
}
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary *)options {
    return ReceiveFile(self.window,url);
}
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url sourceApplication:(NSString *)sender annotation:(id)annotation {
    return ReceiveFile(self.window,url);
}
- (void)endTime {
    if(_background==UIBackgroundTaskInvalid) return;
    UIBackgroundTaskIdentifier token=_background; _background=UIBackgroundTaskInvalid;
    [UIApplication.sharedApplication endBackgroundTask:token];
}
- (void)activity:(NSNotification *)note {
    if(_background==UIBackgroundTaskInvalid) return;
    if(!Downloads.paused) for(NSDictionary *job in Downloads.jobs)
        if(!job[@"error"]&&![job[@"done"] boolValue]) return;
    [self endTime];
}
- (void)applicationDidBecomeActive:(UIApplication *)app {
    [self endTime]; [Downloads start]; [Updates check:NO];
}
- (void)applicationDidReceiveMemoryWarning:(UIApplication *)app {
    for(NSString *sid in self.sources.ordered) [self.sources clearCache:sid];
    ClearCovers();
    MPEvent(nil,@"App",-1,@"Memory warning, released catalog and cover caches");
}
- (void)applicationDidEnterBackground:(UIApplication *)app {
    [self.store flush]; MPLogDrain();
    if(_background==UIBackgroundTaskInvalid) {
        _background=[app beginBackgroundTaskWithExpirationHandler:^{ [self endTime]; }];
        [self activity:nil];
    }
}
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([MPDelegate class]));
    }
}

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

@implementation MPDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.store = [[MPStore alloc] initWithRoot:@"/var/mobile/Documents/MangaPadPlus"];
    NSString *ca = [[NSBundle mainBundle] pathForResource:@"cacert" ofType:@"pem"];
    self.dex = [[MPDex alloc] initWithHTTP:[[MPHTTP alloc] initWithCA:ca]];
    self.dex.language = self.store.state[@"settings"][@"uiLang"] ?: @"en";
    self.dex.languages = self.store.state[@"settings"][@"langs"];
    self.sources = [[MPSources alloc] initWithStore:self.store dex:self.dex];
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    Store=self.store; Sources=self.sources; Dex=self.dex;
    self.window.tintColor=Accent();
    self.window.rootViewController = MPHome([Store.state[@"library"] count]?0:1);
    [self.window makeKeyAndVisible];
    NSLog(@"%s, zlib %s, WebP %x", curl_version(), zlibVersion(), WebPGetDecoderVersion());
    return YES;
}
- (void)applicationDidEnterBackground:(UIApplication *)app { [self.store flush]; }
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([MPDelegate class]));
    }
}

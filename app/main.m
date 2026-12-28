#import <UIKit/UIKit.h>
#include <curl/curl.h>
#include <webp/decode.h>
#include <zlib.h>

@interface MPDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) UIWindow *window;
@end

@implementation MPDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    UIViewController *root = [[UIViewController alloc] init];
    root.view.backgroundColor = [UIColor colorWithWhite:0.96 alpha:1];
    self.window.rootViewController = root;
    [self.window makeKeyAndVisible];
    // Exercise the static link without making a request.
    NSLog(@"%s, zlib %s, WebP %x", curl_version(), zlibVersion(), WebPGetDecoderVersion());
    return YES;
}
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([MPDelegate class]));
    }
}

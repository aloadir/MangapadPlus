#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>

// Only internal event labels and numeric measurements belong in this log.
void MPLogStart(NSString *root,BOOL detailed);
void MPLogDetail(BOOL detailed);
BOOL MPVerbose(void);
NSString *MPHostSource(NSString *url);
NSString *MPFormat(NSData *bytes);
void MPEvent(NSString *source,NSString *category,NSInteger error,NSString *message);
void MPLogRead(NSString *source,NSString *category,NSString *level,void (^reply)(NSString *));
void MPLogClear(void (^reply)(BOOL));
void MPLogDrain(void);

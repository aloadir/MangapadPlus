#import "MPUI.h"
@interface MPPDFPages : MPPages
- (MPTask *)detail:(NSUInteger)index page:(CGRect)page viewport:(CGRect)viewport reply:(void (^)(UIImage *,CGRect))reply;
- (MPTask *)render:(NSUInteger)index width:(CGFloat)width height:(CGFloat)height visible:(BOOL)visible trim:(BOOL)trim reply:(MPReply)reply;
@end
CGRect MPPDFCrop(UIImage *image);
void MPPDFPrioritize(MPTask *task);
UIImage *MPPDFCover(NSString *path,NSInteger *error);
UIImage *MPPDFImage(NSData *jpeg,int width,int height,int channels,int limit);
UIImage *MPScanPage(CGPDFPageRef page,CGRect box,int limit);
void MPWaitForPDFWrites(void);
void MPMarkEdges(UIImage *image);

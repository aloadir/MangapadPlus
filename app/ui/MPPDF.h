#import "MPUI.h"
@interface MPPDFPages : MPPages
- (MPTask *)render:(NSUInteger)index width:(CGFloat)width height:(CGFloat)height zoom:(BOOL)zoom reply:(MPReply)reply;
@end
UIImage *MPPDFCover(NSString *path,NSInteger *error);
UIImage *MPPDFImage(NSData *jpeg,int width,int height,int channels,int limit);
UIImage *MPScanPage(CGPDFPageRef page,CGRect box,int limit);
void MPMarkEdges(UIImage *image);

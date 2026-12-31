#import <Foundation/Foundation.h>

// Only a completed source advances the batch. Attempts and pages are separate.
static inline NSString *MPTestProgressLabel(NSUInteger finished,NSUInteger total,NSString *label) {
    if(!total) return @"";
    finished=MIN(finished,total);
    NSUInteger percent=finished==total?100:MIN(99,(finished*100+total/2)/total);
    return [NSString stringWithFormat:@"%@%% · %@/%@ %@",@(percent),@(finished),@(total),label];
}

static inline NSString *MPTestProgress(NSUInteger finished,NSUInteger total,BOOL portuguese) {
    NSString *label=portuguese?(total==1?@"fonte testada":@"fontes testadas"):
                               (total==1?@"source tested":@"sources tested");
    return MPTestProgressLabel(finished,total,label);
}

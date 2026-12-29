// Headless adapters for the shared MPReader navigation methods. Drive callbacks
// explicitly so failures reproduce without a real run loop or animation timing.
#define CGPoint NSPoint
#define CGSize NSSize
#define CGRect NSRect
#define CGPointMake NSMakePoint
#define CGSizeMake NSMakeSize
#define CGRectMake NSMakeRect
#define CGPointEqualToPoint NSEqualPoints
@interface MPTestView : NSObject
@property NSRect frame;
@property NSPoint contentOffset;
@property NSSize contentSize;
@property BOOL dragging,decelerating,isZooming,pdfBusy,zoomChanged;
@property double zoomScale,value;
- (void)setContentOffset:(NSPoint)p animated:(BOOL)animated;
- (NSPoint)locationInView:(id)view;
@end
@implementation MPTestView
- (void)setContentOffset:(NSPoint)p animated:(BOOL)animated { self.contentOffset=p; }
- (NSPoint)locationInView:(id)view { return NSMakePoint(_value,10); }
@end
#define UIScrollView MPTestView
#define UITapGestureRecognizer MPTestView
#define UIView MPTestView
#define MPZoom MPTestView
@interface MPStressReader : NSObject
@property MPTestView *view;
- (void)exercise;
@end
@implementation MPStressReader {
    MPTestView *_scroll,*_end,*_slider;
    NSDictionary *_chapter,*_views,*_pairs;
    NSArray *_feed;
    NSString *_mode;
    int _count,_current,_spreads,_slot[65],_blank[65],_first[65];
    double _tops[65],_ratios[64];
    unsigned char _before[64];
    NSSize _size;
    BOOL _placing,_turning,_shift,_conserve,_reflow;
    unsigned _generation;
}
- (void)stopRequests { ++_generation; }
- (void)clearPages { _views=nil; _pairs=nil; }
- (void)update {
    assert(_current>=0&&_current<=_count);
    int s=_slot[_current];
    assert(s>=0&&s<=_spreads&&_first[s]<=_current);
    assert(_current==_count||_current<_first[s+1]);
}
#include "../app/ui/MPReaderNavigation.inc"
- (void)rebuild {
    _placing=YES; _turning=NO; _reflow=NO;
    [self stopRequests]; [self buildSpreads];
    _placing=NO; [self update];
}
- (void)exercise {
    _scroll=[MPTestView new]; _slider=[MPTestView new]; _end=[MPTestView new];
    MPTestView *tap=[MPTestView new];
    _size=NSMakeSize(768,1024); _mode=@"rtl2";
    NSMutableArray *feed=[NSMutableArray array];
    for(int i=0;i<6;i++) [feed addObject:@{@"kind":@"md",@"ident":@(i).stringValue,@"number":@(i).stringValue,@"pages":@(1+i*12)}];
    _feed=feed; _chapter=feed[2]; _count=25;
    [self rebuild];
    unsigned seed=91415,pending=0;
    int page=0,turns=0,delayed=0;
    for(int step=0;step<40000;step++) @autoreleasepool {
        unsigned action=rand_r(&seed)%16;
        if(action<5) {
            tap.value=(rand_r(&seed)%2?.95:.05)*_size.width;
            [self turn:tap]; [self scrollViewDidScroll:_scroll];
            [self scrollViewDidEndScrollingAnimation:_scroll]; turns++;
        } else if(action==5) {
            int desired=rand_r(&seed)%_count;
            _slider.value=self.rtl?_count-1-desired:desired;
            [self slide]; assert(_current==desired);
        } else if(action==6) {
            _size=NSMakeSize(_size.height,_size.width); [self rebuild];
        } else if(action==7) {
            _mode=MPModes()[rand_r(&seed)%5]; [self rebuild];
        } else if(action==8) {
            _before[rand_r(&seed)%_count]^=1; [self rebuild];
        } else if(action==9) {
            _shift=!_shift; [self rebuild];
        } else if(action==10) {
            pending=_generation; page=rand_r(&seed)%_count;
        } else if(action==11&&pending==_generation) {
            assert(page<_count); _ratios[page]=1.6; delayed++;
            _scroll.dragging=YES; _reflow=YES; [self settle]; assert(_reflow);
            _scroll.dragging=NO; [self scrollViewDidEndDragging:_scroll willDecelerate:NO]; assert(!_reflow);
        } else if(action==12) {
            BOOL forward=rand_r(&seed)%2;
            NSInteger n=(NSInteger)[feed indexOfObject:_chapter]+(forward?1:-1);
            NSDictionary *next=[self neighbor:forward];
            assert(next==(n>=0&&n<6?feed[n]:nil));
            if(next) {
                _chapter=next; _current=0; _count=[next[@"pages"] intValue];
                memset(_before,0,sizeof(_before)); memset(_ratios,0,sizeof(_ratios)); [self rebuild];
            }
        } else if(action==13) {
            _conserve=!_conserve; [self settle];
        } else {
            int target=rand_r(&seed)%(_count+1);
            [self scrollViewWillBeginDragging:_scroll];
            _scroll.contentOffset=[self position:target]; [self scrollViewDidScroll:_scroll];
            [self scrollViewDidEndDecelerating:_scroll]; assert(_slot[target]==_slot[_current]);
        }
        [self update];
        assert(_first[_spreads]==_count&&_slot[_count]==_spreads);
        if(self.vertical) assert(MPAt(_scroll.contentOffset.y+.5,_tops,_count)==_current);
        else assert(MPNearest(_scroll.contentOffset.x,_size.width,_spreads,self.rtl)==_slot[_current]);
    }
    assert(delayed>0&&turns>10000);
    NSLog(@"Reader controller checks passed: 40000 actions, %d taps, %d delayed reflows",turns,delayed);
}
@end
#undef CGPoint
#undef CGSize
#undef CGRect
#undef CGPointMake
#undef CGSizeMake
#undef CGRectMake
#undef CGPointEqualToPoint
#undef UIScrollView
#undef UITapGestureRecognizer
#undef UIView
#undef MPZoom

#import "MPPDF.h"
#include <string.h>
#import "../core/MPLayout.h"
#import "../core/MPPDFRules.h"

static void sharperPage(MPPages *provider,int index,void (^done)(UIImage *)) {
    [provider page:index reply:^(id data,NSInteger error){
        if(!error) Decode(data,2048,2048,YES,NO,done);
    }];
}

// The page itself always stays opaque and unfiltered. Each gutter is a
// plain view behind it. Paired pages meet at the spine without an inset.
@interface MPFill : UIView
@property(strong) UIView *picture;
@property int mask;
- (void)paint:(int)mode;
- (void)fit:(CGRect)rect;
@end
@implementation MPFill {
    NSArray *_edges;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if((self=[super initWithFrame:frame])) {
        self.userInteractionEnabled=NO;
        _edges=@[[UIView new],[UIView new],[UIView new],[UIView new]];
        for(UIView *edge in _edges) [self addSubview:edge];
    }
    return self;
}
- (void)paint:(int)mode {
    for(int i=0;i<4;i++) {
        UIView *edge=_edges[i];
        edge.backgroundColor=MPWhiteMargin(mode,_mask,i)?UIColor.whiteColor:UIColor.blackColor;
    }
}
- (void)fit:(CGRect)rect {
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    CGFloat x=CGRectGetMaxX(rect),y=CGRectGetMaxY(rect);
    CGRect gaps[]={CGRectMake(0,0,MAX(0,rect.origin.x),h),CGRectMake(x,0,MAX(0,w-x),h),
                   CGRectMake(0,0,w,MAX(0,rect.origin.y)),CGRectMake(0,y,w,MAX(0,h-y))};
    for(int i=0;i<4;i++) [(UIView *)_edges[i] setFrame:gaps[i]];
}
@end

// Vector versions of 🕮 and ░ avoid missing Unicode glyphs on iOS 9.
static UIImage *readerIcon(BOOL book) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(32,32),NO,0);
    CGContextRef c=UIGraphicsGetCurrentContext();
    if(book) {
        CGContextSetLineWidth(c,1.7); CGContextSetLineJoin(c,kCGLineJoinRound);
        for(int side=0;side<2;side++) {
            CGContextSaveGState(c);
            if(side) { CGContextTranslateCTM(c,32,0); CGContextScaleCTM(c,-1,1); }
            CGContextMoveToPoint(c,16,9);
            CGContextAddQuadCurveToPoint(c,11,5,4,6);
            CGContextAddLineToPoint(c,4,23);
            CGContextAddQuadCurveToPoint(c,11,22,16,26);
            CGContextClosePath(c); CGContextStrokePath(c);
            CGContextMoveToPoint(c,1.5,9); CGContextAddLineToPoint(c,1.5,26);
            CGContextAddQuadCurveToPoint(c,10,25,16,28); CGContextStrokePath(c);
            CGContextRestoreGState(c);
        }
    } else {
        for(int row=0;row<9;row++) for(int col=0;col<5;col++)
            CGContextFillRect(c,CGRectMake(5+4.5*col+2*(row%2),3+3*row,2,2));
    }
    UIImage *img=UIGraphicsGetImageFromCurrentImageContext(); UIGraphicsEndImageContext();
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

@interface MPZoom : UIScrollView <UIScrollViewDelegate>
@property(strong) UIView *picture;
@property(copy) dispatch_block_t sharper,atRest;
@property CGFloat ratio;
@property(strong) MPFill *fill,*blank;
@property(copy) void (^zoomChanged)(MPZoom *,CGFloat);
- (void)syncPDFZoom:(CGFloat)manual active:(BOOL)active;
- (BOOL)pdfBusy;
- (BOOL)togglePDF:(UITapGestureRecognizer *)tap;
- (void)registerPDF:(MPPDFPages *)pdf page:(int)index picture:(UIView *)picture crop:(CGRect)crop sizing:(int)mode paired:(BOOL)paired;
@end
@implementation MPZoom {
    __weak MPPDFPages *_pdf;
    NSMapTable *_pictures;
    NSMutableDictionary *_tiles,*_crops;
    BOOL _initialFit,_pdfActive,_manualZoom;
    CGFloat _paperTop;
    NSMutableArray *_requests;
    CGFloat _detailScale,_pdfScale,_startScale,_fitScale;
    CGPoint _anchor,_fitOffset;
    BOOL _pinching;
    NSUInteger _detailRevision;
}
- (BOOL)pdfBusy { return _pinching||(_pdf&&(self.dragging||self.decelerating)); }
- (void)placePDF:(CGFloat)scale offset:(CGPoint)offset {
    _pdfScale=scale;
    CGSize size=self.bounds.size;
    CGFloat width=_picture.bounds.size.width*scale,height=_picture.bounds.size.height*scale;
    [UIView performWithoutAnimation:^{
        self.picture.transform=CGAffineTransformMakeScale(scale,scale);
        self.picture.center=CGPointMake(MAX(size.width,width)/2,MAX(size.height,height)/2);
        self.contentSize=CGSizeMake(MAX(width,size.width),MAX(height,size.height));
        self.contentOffset=CGPointMake(MAX(0,MIN(width-size.width,offset.x)),MAX(0,MIN(height-size.height,offset.y)));
        self.fill.frame=CGRectMake(0,0,self.contentSize.width,self.contentSize.height);
        [self.fill fit:self.picture.frame];
    }];
    [self scheduleDetail];
}
- (void)scalePDF:(CGFloat)scale anchor:(CGPoint)anchor focus:(CGPoint)point {
    CGSize size=_picture.bounds.size;
    CGFloat x=MPZoomOffset(anchor.x,scale,point.x,size.width,self.bounds.size.width);
    CGFloat y=MPZoomOffset(anchor.y,scale,point.y,size.height,self.bounds.size.height);
    [self placePDF:scale offset:CGPointMake(x,y)];
}
// Only the reader owns the manual scale. Never reposition a live pinch
// or a panned page when a neighbouring render finishes.
- (void)syncPDFZoom:(CGFloat)manual active:(BOOL)active {
    if(!_pdf||_pinching) return;
    BOOL changed=active!=_pdfActive;
    _pdfActive=active;
    _manualZoom=manual>0;
    CGFloat scale=MPDocumentScale(manual,_fitScale);
    if(scale!=_pdfScale||(changed&&!active)) {
        CGPoint offset=manual>0?CGPointMake((_picture.bounds.size.width*scale-self.bounds.size.width)/2,
                                            _paperTop*scale):_fitOffset;
        [self placePDF:scale offset:offset];
    } else if(changed) [self scheduleDetail];
}
- (void)commitPDFZoom:(CGFloat)manual {
    if(self.zoomChanged) self.zoomChanged(self,manual);
    if(self.atRest) dispatch_async(dispatch_get_main_queue(),self.atRest);
}
- (void)pinchPDF:(UIPinchGestureRecognizer *)g {
    if(g.state==UIGestureRecognizerStateBegan) {
        _pinching=YES;
        _startScale=_pdfScale;
        _anchor=[g locationInView:_picture];
        [self setContentOffset:self.contentOffset animated:NO];
    }
    if(!_pinching) return;
    if(g.state==UIGestureRecognizerStateChanged||g.state==UIGestureRecognizerStateBegan) {
        if(g.numberOfTouches!=2) return;
        CGPoint p=[g locationInView:self];
        p.x-=self.bounds.origin.x; p.y-=self.bounds.origin.y;
        [self scalePDF:MPPinchScale(_startScale,g.scale,_pdfScale,(int)g.numberOfTouches) anchor:_anchor focus:p];
        return;
    }
    // Keep the exact final two-finger transform. Only the pixels can change now.
    _pinching=NO;
    [self scheduleDetail];
    [self commitPDFZoom:_pdfScale];
}
- (BOOL)togglePDF:(UITapGestureRecognizer *)tap {
    if(!_pdf) return NO;
    if(_pinching) return YES;
    BOOL reset=_manualZoom&&(_pdfScale>1.001||_fitScale>1.001);
    if(reset) {
        [self placePDF:_fitScale offset:_fitOffset];
    } else {
        CGPoint center=CGPointMake(self.bounds.size.width/2,self.bounds.size.height/2);
        [self scalePDF:(_fitScale>=3.999?1:MIN(4,_fitScale*2)) anchor:[tap locationInView:_picture] focus:center];
    }
    [self commitPDFZoom:reset?0:_pdfScale];
    return YES;
}

- (void)registerPDF:(MPPDFPages *)pdf page:(int)index picture:(UIView *)picture crop:(CGRect)crop sizing:(int)mode paired:(BOOL)paired {
    if(!_pictures) {
        _pdf=pdf;
        _fitScale=_pdfScale=1;
        self.maximumZoomScale=1;
        self.pinchGestureRecognizer.enabled=NO;
        self.panGestureRecognizer.maximumNumberOfTouches=1;
        [self addGestureRecognizer:[[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(pinchPDF:)]];
        _pictures=[NSMapTable strongToWeakObjectsMapTable];
        _crops=[NSMutableDictionary dictionary]; _tiles=[NSMutableDictionary dictionary]; _requests=[NSMutableArray array];
    }
    self.sharper=nil;
    picture.clipsToBounds=YES;
    [_pictures setObject:picture forKey:@(index)];
    _crops[@(index)]=[NSValue valueWithCGRect:crop];
    // Measure in unscaled coordinates even if the second page arrives late.
    CGRect area=CGRectNull;
    for(UIView *paper in _pictures.objectEnumerator)
        area=CGRectUnion(area,[paper convertRect:paper.bounds toView:_picture]);
    if(self.blank) area=CGRectUnion(area,[self.blank.picture convertRect:self.blank.picture.bounds toView:_picture]);
    _paperTop=area.origin.y;
    if(!_initialFit&&(!paired||_pictures.count==2||self.blank)) {
        _initialFit=YES;
        _fitScale=MPFitZoom(mode,self.bounds.size.width,self.bounds.size.height,area.size.width,area.size.height);
        _fitOffset=CGPointMake(MAX(0,(_picture.bounds.size.width*_fitScale-self.bounds.size.width)/2),
                              MAX(0,_paperTop*_fitScale));
    }
    [self scheduleDetail];
}
- (void)dealloc { for(MPTask *task in _requests) [task cancel]; }
- (void)scheduleDetail {
    if(!_pdf) return;
    ++_detailRevision;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(refreshDetail) object:nil];
    for(MPTask *task in _requests) [task cancel];
    [_requests removeAllObjects];
    if(!_pdfActive||_detailScale!=_pdfScale) {
        for(UIView *tile in _tiles.allValues) [tile removeFromSuperview];
        [_tiles removeAllObjects]; _detailScale=_pdfScale;
    }
    if(_pdfActive&&!_pinching&&_pdfScale>1.001) [self performSelector:@selector(refreshDetail) withObject:nil afterDelay:.09];
}
- (void)scrollViewDidScroll:(UIScrollView *)sv { [self scheduleDetail]; }
- (void)scrollViewDidEndDragging:(UIScrollView *)sv willDecelerate:(BOOL)decelerate {
    if(_pdf&&!decelerate&&self.atRest) dispatch_async(dispatch_get_main_queue(),self.atRest);
}
- (void)scrollViewDidEndDecelerating:(UIScrollView *)sv {
    if(_pdf&&self.atRest) dispatch_async(dispatch_get_main_queue(),self.atRest);
}
- (void)scrollViewDidEndZooming:(UIScrollView *)sv withView:(UIView *)view atScale:(CGFloat)scale {
    [self scheduleDetail];
    if(scale<=1.001&&self.atRest) dispatch_async(dispatch_get_main_queue(),self.atRest);
}
- (void)refreshDetail {
    if(!_pdfActive||!self.window||_pinching||_pdfScale<=1.001) return;
    NSUInteger revision=_detailRevision;
    __weak MPZoom *weak=self;
    for(NSNumber *key in _pictures.keyEnumerator) {
        UIView *picture=[_pictures objectForKey:key];
        if(!picture||![picture isDescendantOfView:self]) continue;
        CGRect paper=[picture convertRect:picture.bounds toView:self];
        CGRect visible=CGRectIntersection(paper,self.bounds);
        CGRect crop=[_crops[key] CGRectValue];
        CGFloat w=paper.size.width/crop.size.width,h=paper.size.height/crop.size.height;
        CGRect page=CGRectMake(paper.origin.x-w*crop.origin.x,paper.origin.y-h*crop.origin.y,w,h);
        UIImageView *old=_tiles[key];
        if(CGRectIsEmpty(visible)) { [old removeFromSuperview]; [_tiles removeObjectForKey:key]; continue; }
        if(old&&CGRectContainsRect([old convertRect:old.bounds toView:self],visible)) continue;
        MPTask *task=[_pdf detail:key.unsignedIntegerValue page:page viewport:self.bounds reply:^(UIImage *image,CGRect frame){
            MPZoom *owner=weak;
            if(!owner||!image||!owner.window||revision!=owner->_detailRevision) return;
            // The overlay shares the page transform. Never change scroll geometry here.
            if([owner->_pictures objectForKey:key]!=picture) return;
            UIImageView *tile=[[UIImageView alloc] initWithImage:image];
            tile.frame=[picture convertRect:frame fromView:owner]; tile.opaque=YES;
            [owner->_tiles[key] removeFromSuperview]; owner->_tiles[key]=tile;
            [picture addSubview:tile];
        }];
        if(task) [_requests addObject:task];
    }
}
- (instancetype)initWithFrame:(CGRect)frame {
    if((self=[super initWithFrame:frame])) {
        self.minimumZoomScale=1; self.maximumZoomScale=4; self.bouncesZoom=NO;
        self.showsHorizontalScrollIndicator=NO; self.showsVerticalScrollIndicator=NO;
        self.delegate=self;
        _picture=[UIView new]; [self addSubview:_picture];
    }
    return self;
}
- (UIView *)viewForZoomingInScrollView:(UIScrollView *)sv { return _pdf?nil:_picture; }
- (void)scrollViewDidZoom:(UIScrollView *)sv {
    if(_pdf) return;
    _picture.center=CGPointMake(MAX(self.bounds.size.width,self.contentSize.width)/2,MAX(self.bounds.size.height,self.contentSize.height)/2);
    if(_fill) {
        _fill.frame=CGRectMake(0,0,MAX(self.bounds.size.width,self.contentSize.width),MAX(self.bounds.size.height,self.contentSize.height));
        [_fill fit:_picture.frame];
    }
    [self scheduleDetail];
    if(self.zoomScale>1.2 && self.sharper) { dispatch_block_t load=self.sharper; self.sharper=nil; load(); }
}
- (void)show:(UIImage *)image {
    _fill=[[MPFill alloc] initWithFrame:self.bounds]; _fill.mask=EdgeMask(image);
    [self insertSubview:_fill belowSubview:_picture];
    _ratio=image.size.width/image.size.height;
    CGFloat width=MIN(self.bounds.size.width,self.bounds.size.height*_ratio);
    _picture.frame=CGRectMake(0,0,width,width/_ratio);
    self.contentSize=_picture.bounds.size; [self scrollViewDidZoom:self];
    SetPicture(_picture,image);
}
@end

@interface MPReader : UIViewController <UIScrollViewDelegate,UIGestureRecognizerDelegate>
@property(copy) NSDictionary *book,*chapter;
@property(copy) NSArray *feed;
@end
@implementation MPReader {
    UIScrollView *_scroll;
    UIView *_top,*_bottom;
    UILabel *_heading,*_counter;
    UIButton *_close,*_modeButton,*_backgroundButton,*_prev,*_next,*_notice,*_end;
    UISlider *_slider;
    NSString *_mode;
    int _background,_pdfFit;
    CGFloat _documentZoom;
    UIButton *_fitButton,*_blankButton;
    MPTask *_prepare;
    MPPages *_pages;
    NSMutableDictionary *_views,*_tasks,*_failures;
    NSCache *_cache;
    NSMutableSet *_prefetched;
    double *_tops,*_ratios;
    int *_first,*_slot,*_blank,_spreads;
    unsigned char *_before;
    BOOL _conserve;
    BOOL _shift,_reflow,_turning;
    NSMutableDictionary *_pairs;
    int _count,_current,_last,_generation,_episode;
    CGSize _size;
    BOOL _placing,_busy,_previousIdle;
    UITapGestureRecognizer *_side,*_middle,*_doubleTap;
}
- (BOOL)vertical { return [_mode isEqual:@"vertical"]; }
- (BOOL)rtl { return [_mode hasPrefix:@"rtl"]; }
- (BOOL)paired { return [_mode isEqual:@"rtl2"] || [_mode isEqual:@"ltr2"]; }
- (BOOL)doubleAt:(int)i {
    return i>=0&&i<_count&&(_blank[_slot[i]]||_first[_slot[i]+1]-_first[_slot[i]]==2);
}
- (BOOL)prefersStatusBarHidden { return YES; }
- (UILabel *)label {
    UILabel *l=[UILabel new]; l.textColor=UIColor.whiteColor; l.textAlignment=NSTextAlignmentCenter;
    l.adjustsFontSizeToFitWidth=YES; l.minimumScaleFactor=.65; return l;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor=UIColor.blackColor;
    self.automaticallyAdjustsScrollViewInsets=NO;
    _views=[NSMutableDictionary dictionary]; _tasks=[NSMutableDictionary dictionary]; _failures=[NSMutableDictionary dictionary];
    _prefetched=[NSMutableSet set]; _cache=[NSCache new]; _cache.totalCostLimit=56*1024*1024; _cache.countLimit=12;
    _pairs=[NSMutableDictionary dictionary];
    _mode=[Store modeForSeries:BookID(_book) longStrip:[_book[@"longStrip"] boolValue]];
    _background=MIN(2,[(Store.state[@"backgrounds"][BookID(_book)]?:Prefs()[@"readerBackground"]) unsignedIntegerValue]);
    _shift=[Store.state[@"pairs"][BookID(_book)] boolValue];
    _scroll=[UIScrollView new]; _scroll.delegate=self; _scroll.showsHorizontalScrollIndicator=NO;
    [self.view addSubview:_scroll];
    _end=Button(@"",self,@selector(advance)); _end.titleLabel.numberOfLines=0; _end.titleLabel.textAlignment=NSTextAlignmentCenter;
    [_scroll addSubview:_end];
    _notice=Button(@"",self,@selector(retryChapter)); _notice.titleLabel.numberOfLines=0; _notice.titleLabel.textAlignment=NSTextAlignmentCenter;
    [self.view addSubview:_notice];
    _top=[UIView new]; _bottom=[UIView new];
    for(UIView *bar in @[_top,_bottom]) {
        bar.backgroundColor=[UIColor colorWithWhite:.06 alpha:.92]; [self.view addSubview:bar];
    }
    _heading=[self label]; _counter=[self label];
    _close=Button(L(@"Close",@"Fechar"),self,@selector(close));
    _blankButton=Button(L(@"Blank page",@"Página em branco"),self,@selector(blanks));
    _blankButton.hidden=YES;
    _modeButton=Button(@"",self,@selector(modes));
    _backgroundButton=Button(@"",self,@selector(backgrounds));
    [_modeButton setImage:readerIcon(YES) forState:UIControlStateNormal];
    [_backgroundButton setImage:readerIcon(NO) forState:UIControlStateNormal];
    _modeButton.accessibilityLabel=L(@"Reading direction",@"Direção de leitura");
    _backgroundButton.accessibilityLabel=L(@"Reading background",@"Fundo de leitura");
    [self paintBackground];
    _prev=Button(L(@"Previous",@"Anterior"),self,@selector(previous));
    _next=Button(L(@"Next",@"Próximo"),self,@selector(advance));
    _slider=[UISlider new]; [_slider addTarget:self action:@selector(slide) forControlEvents:UIControlEventValueChanged];
    for(UIView *v in @[_close,_heading,_blankButton,_modeButton,_backgroundButton]) [_top addSubview:v];
    for(UIView *v in @[_prev,_slider,_counter,_next]) [_bottom addSubview:v];
    self.view.tintColor=ReaderAccent();
    _side=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(turn:)];
    _middle=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(bars)];
    _doubleTap=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(zoom:)];
    _scroll.panGestureRecognizer.maximumNumberOfTouches=1;
    _doubleTap.numberOfTapsRequired=2; [_middle requireGestureRecognizerToFail:_doubleTap];
    for(UITapGestureRecognizer *tap in @[_side,_middle,_doubleTap]) {
        tap.delegate=self; [_scroll addGestureRecognizer:tap];
    }
    [self open:_chapter];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _previousIdle=UIApplication.sharedApplication.idleTimerDisabled;
    if([Prefs()[@"awake"] boolValue]) UIApplication.sharedApplication.idleTimerDisabled=YES;
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated]; UIApplication.sharedApplication.idleTimerDisabled=_previousIdle;
    if(_count&&!_placing&&_current<_count) [self record];
    [Store flush];
}
- (void)close {
    ++_episode; [_prepare cancel]; _scroll.delegate=nil;
    [self dismissViewControllerAnimated:YES completion:^{ [self cancel]; self->_pages=nil; }];
}
- (void)clearPages {
    for(UIView *v in _pairs.allValues) [v removeFromSuperview];
    [_pairs removeAllObjects];
    for(UIView *v in _views.allValues) [v removeFromSuperview];
    [_views removeAllObjects];
}
- (void)cancel {
    [self stopRequests]; [_prefetched removeAllObjects];
    _reflow=NO; _turning=NO;
    [self clearPages]; [_failures removeAllObjects]; [_cache removeAllObjects];
}
- (void)stopRequests {
    _generation++;
    for(MPTask *t in _tasks.allValues) [t cancel];
    [_tasks removeAllObjects];
}
- (void)dealloc {
    [_prepare cancel]; [self cancel]; free(_tops); free(_ratios); free(_slot); free(_first); free(_blank); free(_before);
}
- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    _conserve=YES;
    [_cache removeAllObjects]; [_prefetched removeAllObjects]; ClearCovers();
    if(_count&&!_placing) [self update];
}
- (NSDictionary *)neighbor:(BOOL)forward {
    if(forward) return MPNext(_feed,_chapter);
    NSDictionary *candidate=nil;
    for(NSDictionary *ch in _feed) {
        if([MPKey(ch) isEqual:MPKey(_chapter)]) break;
        if([ch[@"externalURL"] length]||[ch[@"number"] doubleValue]>=[_chapter[@"number"] doubleValue]) continue;
        if(!candidate||[ch[@"number"] doubleValue]>[candidate[@"number"] doubleValue]||[ch[@"lang"] isEqual:_chapter[@"lang"]]) candidate=ch;
    }
    return candidate;
}
- (void)advance {
    NSDictionary *n=[self neighbor:YES]; if(n) [self open:n]; else [self close];
}
- (void)previous { NSDictionary *p=[self neighbor:NO]; if(p) [self open:p]; }
- (void)retryChapter { if(!_busy) [self open:_chapter]; }
- (void)open:(NSDictionary *)ch {
    [_prepare cancel]; [self cancel];
    int episode=++_episode;
    _blankButton.hidden=YES;
    _chapter=ch; _count=0; _spreads=0; _current=0; _last=-1;
    _top.hidden=NO; _bottom.hidden=YES; _scroll.hidden=YES; _notice.hidden=NO;
    _heading.text=[NSString stringWithFormat:@"%@  ·  %@",_book[@"title"],ChapterTitle(ch)];
    [_notice setTitle:L(@"Opening chapter…",@"Abrindo capítulo…") forState:UIControlStateNormal];
    if([ch[@"kind"] isEqual:@"dir"]||[ch[@"kind"] isEqual:@"file"]) {
        _heading.text=_book[@"title"];
        _pages=[ch[@"kind"] isEqual:@"file"]&&MPIsPDF(ch[@"ident"])?
            [[MPPDFPages alloc] initWithPath:ch[@"ident"]]:[[MPPages alloc] initWithPath:ch[@"ident"]];
    } else _pages=[Downloads local:ch]?:[Sources pages:ch];
    if([_pages isKindOfClass:MPPDFPages.class]&&!_fitButton) {
        _pdfFit=MIN(3,[Prefs()[@"pdfFit"][BookID(_book)] unsignedIntegerValue]);
        _fitButton=Button(@"PDF",self,@selector(fitting));
        _fitButton.accessibilityLabel=L(@"PDF sizing",@"Ajuste do PDF");
        [_top addSubview:_fitButton];
    }
    _busy=YES;
    __weak MPReader *weak=self;
    MPReply prepared=^(id value,NSInteger e){
        MPReader *vc=weak; if(!vc||vc->_episode!=episode) return;
        vc->_busy=NO;
        int count=[value intValue];
        if(e||count<1||count>100000) {
            [vc->_notice setTitle:[NSString stringWithFormat:@"%@\n%@",Reason(e?:-5),L(@"Tap to retry",@"Toque para tentar de novo")] forState:UIControlStateNormal];
            return;
        }
        free(vc->_tops); free(vc->_ratios);
        vc->_tops=calloc(count+1,sizeof(double)); vc->_ratios=calloc(count,sizeof(double));
        free(vc->_slot); free(vc->_first); free(vc->_blank); free(vc->_before);
        vc->_blank=calloc(count+1,sizeof(int)); vc->_before=calloc(count,1);
        vc->_slot=calloc(count+1,sizeof(int)); vc->_first=calloc(count+1,sizeof(int));
        if(!vc->_tops||!vc->_ratios||!vc->_slot||!vc->_first||!vc->_blank||!vc->_before) { [vc->_notice setTitle:Reason(-4) forState:UIControlStateNormal]; return; }
        NSArray *blanks=Store.state[@"blankPages"][MPKey(ch)];
        if([blanks isKindOfClass:NSArray.class]) for(NSNumber *page in blanks)
            if([page isKindOfClass:NSNumber.class]&&page.unsignedIntegerValue<count) vc->_before[page.unsignedIntegerValue]=1;
        vc->_placing=YES; vc->_count=count;
        NSDictionary *saved=Store.state[@"progress"][MPKey(ch)];
        vc->_current=([ch[@"kind"] isEqual:@"file"]||[ch[@"kind"] isEqual:@"dir"])?
            (int)[Store resumeFile:MPKey(ch) count:count]:MPResume([saved[@"p"] intValue],count,[saved[@"read"] boolValue]);
        if(ch[@"startFile"]) {
            NSUInteger i=[vc->_pages indexOfFile:ch[@"startFile"]];
            if(i>=count) { [vc->_notice setTitle:Reason(-6) forState:UIControlStateNormal]; vc->_placing=NO; return; }
            vc->_current=(int)i;
        }
        vc->_scroll.hidden=NO; vc->_notice.hidden=YES; vc->_bottom.hidden=NO;
        vc->_next.enabled=[vc neighbor:YES]!=nil; vc->_prev.enabled=[vc neighbor:NO]!=nil;
        vc->_slider.maximumValue=MAX(1,count-1); vc->_slider.enabled=count>1;
        vc->_size=CGSizeZero; [vc.view setNeedsLayout];
    };
    if(_pages) _prepare=[_pages prepare:prepared]; else prepared(nil,-8);
}
- (void)bars { _top.hidden=!_top.hidden; _bottom.hidden=_top.hidden; }
- (void)paintBackground {
    _backgroundButton.accessibilityValue=BackgroundNames()[_background];
    for(MPZoom *z in _pairs.allValues) [z.blank paint:_background];
    self.view.backgroundColor=_background==1?UIColor.whiteColor:UIColor.blackColor;
    _scroll.tintColor=_notice.tintColor=_background==1?Swatch([Prefs()[@"accent"] unsignedIntegerValue],NO):ReaderAccent();
    for(UIView *v in _views.allValues) {
        if([v isKindOfClass:MPZoom.class]) [((MPZoom *)v).fill paint:_background];
        if([v isKindOfClass:MPFill.class]) [(MPFill *)v paint:_background];
    }
}
- (void)backgrounds {
    NSMutableArray *options=[BackgroundNames() mutableCopy];
    options[_background]=[@"✓  " stringByAppendingString:options[_background]];
    [options addObject:L(@"Use Settings default",@"Usar padrão dos ajustes")];
    Choose(self,L(@"Reading background · This series",@"Fundo de leitura · Nesta série"),options,^(NSUInteger i){
        NSMutableDictionary *all=Store.state[@"backgrounds"];
        NSString *key=BookID(self.book);
        if(i==3) [all removeObjectForKey:key]; else all[key]=@(i);
        self->_background=MIN(2,[(all[key]?:Prefs()[@"readerBackground"]) unsignedIntegerValue]);
        [self paintBackground];
        if(![Store flush]) Alert(self,self.title,L(@"Could not save background.",@"Não foi possível salvar o fundo."));
    });
}
- (void)fitting {
    NSMutableArray *choices=[@[L(@"Trim blank borders",@"Recortar margens em branco"),
        L(@"Whole page",@"Página inteira"),L(@"Fit width",@"Ajustar à largura"),
        L(@"Fill screen",@"Preencher tela")] mutableCopy];
    choices[_pdfFit]=[@"✓  " stringByAppendingString:choices[_pdfFit]];
    Choose(self,L(@"PDF sizing",@"Ajuste do PDF"),choices,^(NSUInteger i){
        if(i==self->_pdfFit) return;
        self->_pdfFit=(int)i;
        self->_documentZoom=0;
        NSMutableDictionary *fits=[Prefs()[@"pdfFit"] mutableCopy]?:[NSMutableDictionary dictionary];
        fits[BookID(self.book)]=@(i); Prefs()[@"pdfFit"]=fits; [Store changed];
        [self cancel]; self->_size=CGSizeZero;
        [self.view setNeedsLayout]; [self.view layoutIfNeeded];
    });
}
- (void)blanks {
    if(!self.paired||_current>=_count||_placing) return;
    int s=_slot[_current],a=_first[s],b=_first[s+1],marker=_blank[s];
    NSMutableArray *names=[NSMutableArray array],*actions=[NSMutableArray array];
    if(!_before[a]) {
        [names addObject:[NSString stringWithFormat:L(@"Add before page %d",@"Inserir antes da página %d"),a+1]];
        [actions addObject:@(a)];
    }
    if(b==a+2&&!_before[a+1]) {
        [names addObject:[NSString stringWithFormat:L(@"Add between pages %d and %d",@"Inserir entre as páginas %d e %d"),a+1,a+2]];
        [actions addObject:@(a+1)];
    }
    if(marker) {
        [names addObject:L(@"Remove this blank page",@"Remover esta página em branco")];
        [actions addObject:@(-marker-1)];
    }
    if(_before[a]&&marker!=-(a+1)) {
        [names addObject:[NSString stringWithFormat:L(@"Remove blank before page %d",@"Remover espaço antes da página %d"),a+1]];
        [actions addObject:@(a)];
    }
    if(memchr(_before,1,_count)) {
        [names addObject:L(@"Remove all in this chapter or file",@"Remover todas deste capítulo ou arquivo")];
        [actions addObject:@(-1)];
    }
    int episode=_episode;
    Choose(self,L(@"Blank page",@"Página em branco"),names,^(NSUInteger index){
        if(episode!=self->_episode) return;
        int change=[actions[index] intValue];
        NSMutableArray *updated=[NSMutableArray array];
        if(change>=0) for(int j=0;j<self->_count;j++)
            if(self->_before[j]!=(j==change)) [updated addObject:@(j)];
        if(![Store saveBlanks:updated chapter:MPKey(self.chapter)]) {
            Alert(self,L(@"Could not save alignment",@"Não foi possível salvar o alinhamento"),Reason(-14)); return;
        }
        if(change<0) memset(self->_before,0,self->_count);
        else self->_before[change]^=1;
        self->_size=CGSizeZero; [self.view setNeedsLayout]; [self.view layoutIfNeeded];
    });
}
- (void)modes {
    NSArray *ids=MPModes();
    NSMutableArray *names=[NSMutableArray array];
    for(NSString *mode in ids) [names addObject:[([mode isEqual:_mode]?@"✓  ":@"") stringByAppendingString:ModeName(mode)]];
    if(self.paired) [names addObject:_shift?L(@"Show first page alone",@"Mostrar primeira página sozinha"):L(@"Pair pages 1 and 2",@"Juntar páginas 1 e 2")];
    Choose(self,L(@"Reading mode for this series",@"Modo de leitura desta série"),names,^(NSUInteger i){
        if(i==ids.count) self->_shift=!self->_shift;
        else self->_mode=ids[i];
        if(![Store saveMode:self->_mode shifted:self->_shift series:BookID(self.book)])
            Alert(self,self.title,L(@"Could not save reading mode. Check storage.",@"Não foi possível salvar o modo. Confira o espaço disponível."));
        self->_size=CGSizeZero; [self.view setNeedsLayout]; [self.view layoutIfNeeded];
    });
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize size=self.view.bounds.size; CGFloat w=size.width,h=size.height;
    if(!w||!h||CGSizeEqualToSize(_size,size)) return;
    BOOL reuse=_count&&_size.width==0&&_scroll.bounds.size.width==w&&_scroll.bounds.size.height==h&&_scroll.pagingEnabled==!self.vertical;
    _size=size; _placing=YES;
    _scroll.frame=self.view.bounds; _notice.frame=CGRectInset(self.view.bounds,60,100);
    _top.frame=CGRectMake(0,0,w,58); _bottom.frame=CGRectMake(0,h-62,w,62);
    _close.frame=CGRectMake(4,0,86,58); _heading.frame=CGRectMake(94,0,w-222,58);
    if(_fitButton) {
        _heading.frame=CGRectMake(94,0,w-284,58);
        _fitButton.frame=CGRectMake(w-184,0,60,58);
        _fitButton.hidden=self.vertical;
    }
    _blankButton.hidden=!self.paired||!_count;
    if(!_blankButton.hidden) {
        CGFloat right=w-(_fitButton?184:120);
        _blankButton.frame=CGRectMake(right-164,0,164,58);
        _heading.frame=CGRectMake(94,0,MAX(0,right-264),58);
    }
    _modeButton.frame=CGRectMake(w-120,0,56,58);
    _backgroundButton.frame=CGRectMake(w-62,0,56,58);
    _modeButton.accessibilityValue=ModeName(_mode);
    _prev.frame=CGRectMake(self.rtl?w-112:0,0,112,62); _next.frame=CGRectMake(self.rtl?0:w-112,0,112,62);
    _slider.frame=CGRectMake(118,0,w-354,62); _counter.frame=CGRectMake(w-226,0,110,62);
    if(!_count) { _placing=NO; return; }
    if(reuse) { [self stopRequests]; [self clearPages]; _reflow=_turning=NO; }
    else [self cancel];
    _scroll.pagingEnabled=!self.vertical; _scroll.directionalLockEnabled=YES;
    [_end setTitle:[NSString stringWithFormat:L(@"End of %@\n\n%@",@"Fim de %@\n\n%@"),ChapterTitle(_chapter),_next.enabled?L(@"Next chapter",@"Próximo capítulo"):L(@"Close",@"Fechar")] forState:UIControlStateNormal];
    [self buildSpreads];
    _placing=NO; [self update];
}
- (void)buildSpreads {
    _spreads=MPPlanSpreads(_count,_ratios,self.paired,_shift,_before,_blank,_first,_slot);
    [self geometry];
    [_scroll setContentOffset:[self position:_current] animated:NO];
}
- (void)settle {
    if(!_reflow||_placing||!_count||_scroll.dragging||_scroll.decelerating||_turning) return;
    MPZoom *active=_pairs[@(_slot[_current])]?:_views[@(_current)];
    if([active isKindOfClass:MPZoom.class]&&([active pdfBusy]||active.isZooming||active.zoomScale>1.001)) return;
    _reflow=NO; _placing=YES;
    [self stopRequests]; [self clearPages]; [self buildSpreads];
    _placing=NO; [self update];
}
- (void)scrollViewDidEndDragging:(UIScrollView *)sv willDecelerate:(BOOL)decelerate {
    if(!decelerate) [self settle];
}
- (void)scrollViewWillBeginDragging:(UIScrollView *)sv { _turning=NO; }
- (void)scrollViewDidEndDecelerating:(UIScrollView *)sv { [self settle]; }
- (void)scrollViewDidEndScrollingAnimation:(UIScrollView *)sv { _turning=NO; [self settle]; }
- (CGPoint)position:(int)i {
    return self.vertical?CGPointMake(0,_tops[i]):CGPointMake(MPSlot(_slot[i],_spreads,self.rtl)*_size.width,0);
}
- (CGRect)frame:(int)i {
    CGPoint pos=[self position:i];
    CGFloat w=_size.width;
    return CGRectMake(pos.x+(_size.width-w)/2,pos.y,w,self.vertical&&i<_count?_tops[i+1]-_tops[i]:_size.height);
}
- (void)geometry {
    if(self.vertical) {
        _tops[0]=0;
        for(int i=0;i<_count;i++) _tops[i+1]=_tops[i]+MPHeight(_size.width,_ratios[i]);
        _scroll.contentSize=CGSizeMake(_size.width,_tops[_count]+_size.height);
    } else _scroll.contentSize=CGSizeMake(_size.width*(_spreads+1),_size.height);
    _end.frame=[self frame:_count];
    for(NSNumber *k in _views) ((UIView *)_views[k]).frame=[self frame:k.intValue];
}
- (void)go:(int)i animate:(BOOL)animate {
    if(!_count) return;
    i=MAX(0,MIN(_count,i));
    CGPoint target=[self position:i];
    _turning=animate&&!CGPointEqualToPoint(target,_scroll.contentOffset);
    if(!animate) _current=i;
    [_scroll setContentOffset:target animated:_turning];
    if(!_turning) { [self settle]; [self update]; }
}
- (void)slide {
    int i=(int)round(_slider.value);
    [self go:self.rtl?_count-1-i:i animate:NO];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gr shouldReceiveTouch:(UITouch *)touch {
    for(UIView *v=touch.view;v&&v!=_scroll;v=v.superview) if([v isKindOfClass:UIControl.class]) return NO;
    return (gr==_side)==(MPZone([touch locationInView:self.view].x,_size.width)!=0);
}
- (void)turn:(UITapGestureRecognizer *)g {
    int step=MPZone([g locationInView:self.view].x,_size.width);
    if(self.vertical) {
        CGFloat y=MAX(0,MIN(_tops[_count],_scroll.contentOffset.y+step*.85*_size.height));
        [_scroll setContentOffset:CGPointMake(0,y) animated:YES];
    } else {
        int s=_slot[_current]+(self.rtl?-step:step);
        if(s>=0&&s<=_spreads) [self go:_first[s] animate:YES];
    }
}
- (void)zoom:(UITapGestureRecognizer *)g {
    MPZoom *z=_pairs[@(_slot[_current])]?:_views[@(_current)];
    if(![z isKindOfClass:MPZoom.class]||z.isZooming) return;
    if([z togglePDF:g]) return;
    if(z.zoomScale>1) [z setZoomScale:1 animated:YES];
    else {
        CGPoint pt=[g locationInView:z.picture];
        [z zoomToRect:CGRectMake(pt.x-_size.width/4,pt.y-_size.height/4,_size.width/2,_size.height/2) animated:YES];
    }
}
- (void)scrollViewDidScroll:(UIScrollView *)sv {
    if(_placing||!_count||sv!=_scroll||_size.width<=0) return;
    if(self.vertical) _current=MPAt(sv.contentOffset.y+0.5,_tops,_count);
    else {
        int s=MPNearest(sv.contentOffset.x,_size.width,_spreads,self.rtl);
        if(s==_slot[_current]) return;
        _current=_first[s];
    }
    [self update];
}
- (void)record {
    if(_current>=_count) return;
    if(_reflow) {
        MPZoom *active=_pairs[@(_slot[_current])]?:_views[@(_current)];
        if(![active isKindOfClass:MPZoom.class]||![active pdfBusy]) return;
    }
    int start=_first[_slot[_current]],end=_first[_slot[_current]+1]-1;
    for(int i=start;i<=end;i++) if([_views[@(i)] tag]!=1) return;
    int saved=end==_count-1?end:_current;
    if(_last==saved) return;
    _last=saved;
    Store.state[@"lastKey"][BookID(_book)]=MPKey(_chapter);
    [Store record:MPKey(_chapter) page:saved count:_count];
}
- (void)syncPDFPages {
    if(self.vertical||![_pages isKindOfClass:MPPDFPages.class]||!_count) return;
    MPZoom *active=_pairs[@(_slot[_current])]?:_views[@(_current)];
    for(MPZoom *z in _pairs.objectEnumerator)
        [z syncPDFZoom:_documentZoom active:z==active];
    for(id z in _views.objectEnumerator) if([z isKindOfClass:MPZoom.class])
        [z syncPDFZoom:_documentZoom active:z==active];
}
- (void)update {
    if(_placing||!_count) return;
    int page=MIN(_count-1,_current);
    if(!_slider.tracking) _slider.value=self.rtl?_count-1-page:page;
    int s=_slot[_current], first=_first[s];
    _blankButton.enabled=_current<_count;
    _counter.text=_current<_count&&_first[s+1]-first==2?[NSString stringWithFormat:@"%d–%d / %d",first+1,first+2,_count]:
        [NSString stringWithFormat:@"%d / %d",page+1,_count];
    int lo=_first[MAX(0,s-1)],hi=_first[MIN(_spreads,s+2)]-1;
    for(NSNumber *k in _pairs.allKeys) if(abs(k.intValue-s)>1) {
        [_pairs[k] removeFromSuperview]; [_pairs removeObjectForKey:k];
    }
    if(self.vertical) {
        lo=MPAt(_scroll.contentOffset.y-.6*_size.height,_tops,_count);
        hi=MIN(_count-1,MPAt(_scroll.contentOffset.y+1.6*_size.height,_tops,_count));
    }
    for(NSNumber *k in _views.allKeys) if(k.intValue<lo||k.intValue>hi) {
        [_views[k] removeFromSuperview]; [_views removeObjectForKey:k];
    }
    int start,stop;
    MPDrawRange(s,_spreads,_first,lo,hi,self.vertical,_conserve,&start,&stop);
    for(NSNumber *k in _prefetched.allObjects) if(k.intValue<start||k.intValue>stop) [_prefetched removeObject:k];
    for(NSNumber *k in _tasks.allKeys) if(k.intValue<start||k.intValue>stop) {
        [_tasks[k] cancel]; [_tasks removeObjectForKey:k];
    }
    for(int i=lo;i<=hi;i++) {
        NSNumber *k=@(i);
        if(_views[k]) continue;
        UIImage *image=[_cache objectForKey:k];
        if(image) [self show:image at:i];
        else {
            UIButton *placeholder=Button(_failures[k]?:L(@"Loading…",@"Carregando…"),self,@selector(retry:));
            placeholder.titleLabel.numberOfLines=0;
            placeholder.frame=[self pageFrame:i]; placeholder.enabled=_failures[k]!=nil;
            placeholder.accessibilityIdentifier=k.stringValue;
            _views[k]=placeholder; [[self container:i] addSubview:placeholder];
        }
    }
    [self syncPDFPages];
    [self record];
    // Give the current spread and both immediate neighbours priority.
    for(int i=first;i<=hi;i++) [self load:i];
    for(int i=first-1;i>=lo;i--) [self load:i];
    for(int i=hi+1;i<=stop;i++) [self load:i];
    for(int i=lo-1;i>=start;i--) [self load:i];
}
- (void)retry:(UIButton *)sender {
    NSNumber *key=@(sender.accessibilityIdentifier.intValue);
    [_failures removeObjectForKey:key]; [_views removeObjectForKey:key]; [sender removeFromSuperview]; [self update];
}
- (void)load:(int)i {
    NSNumber *key=@(i);
    if(!_views[key]&&[_prefetched containsObject:key]) return;
    BOOL pdf=[_pages isKindOfClass:MPPDFPages.class];
    BOOL visible=self.vertical?CGRectIntersectsRect([self frame:i],_scroll.bounds):_slot[i]==_slot[_current];
    if(pdf&&visible&&_tasks[key]) MPPDFPrioritize(_tasks[key]);
    if(_tasks[key]||_failures[key]||[_cache objectForKey:key]||[_views[key] tag]==1) return;
    if(_tasks.count>=(pdf?2:3)) {
        if(!visible) return;
        NSNumber *victim=nil;
        int distance=-1;
        for(NSNumber *k in _tasks) {
            int j=k.intValue,d=abs(_slot[j]-_slot[_current]);
            if(self.vertical?CGRectIntersectsRect([self frame:j],_scroll.bounds):d==0) continue;
            if(d>distance) { distance=d; victim=k; }
        }
        if(!victim) return;
        [_tasks[victim] cancel]; [_tasks removeObjectForKey:victim];
    }
    int gen=_generation;
    __weak MPReader *weak=self;
    MPTask *marker=[MPTask new]; _tasks[key]=marker;
    // A rapid reversal can request the same page twice in one layout.
    __block __weak MPTask *identity=marker;
    BOOL (^wanted)(void)=^BOOL{
        MPReader *vc=weak;
        return vc&&vc->_generation==gen&&identity&&vc->_tasks[key]==identity;
    };
    if([_pages isKindOfClass:MPPDFPages.class]) {
        CGFloat w=self.vertical?MIN(768,_size.width):[self doubleAt:i]?_size.width/2:_size.width;
        MPTask *render=[(MPPDFPages *)_pages render:i width:w height:self.vertical?0:_size.height visible:visible trim:_pdfFit==0 reply:^(id image,NSInteger e){
            if(wanted()) [weak finish:i image:image error:e];
        }];
        if(_tasks[key]==marker) { identity=render; _tasks[key]=render; }
        return;
    }
    MPTask *request=[_pages page:i reply:^(id data,NSInteger e){
        MPReader *vc=weak; if(!wanted()) return;
        if(e) { [vc finish:i image:nil error:e]; return; }
        CGFloat w=vc.vertical?MIN(768,vc->_size.width):vc->_size.width;
        MPDecodeWanted(data,w,vc.vertical?0:vc->_size.height,NO,NO,wanted,^(UIImage *img){
            if(wanted()) [weak finish:i image:img error:img?0:-5];
        });
    }];
    if(_tasks[key]==marker) { identity=request; _tasks[key]=request; }
}
- (void)finish:(int)i image:(UIImage *)image error:(NSInteger)e {
    NSNumber *key=@(i);
    [_tasks removeObjectForKey:key];
    if(image) {
        [_prefetched addObject:key];
        [_cache setObject:image forKey:key cost:(NSUInteger)(image.size.width*image.size.height*4)];
        double ratio=(double)image.size.width/image.size.height;
        if(self.paired&&[_pages isKindOfClass:MPPDFPages.class]) {
            CGRect crop=MPPDFCrop(image);
            ratio*=crop.size.height/crop.size.width;
        }
        if(self.paired && ((_ratios[i]>1.05)!=(ratio>1.05))) _reflow=YES;
        _ratios[i]=ratio;
        if(self.vertical) {
            _placing=YES;
            double offset=_scroll.contentOffset.y-_tops[_current];
            _ratios[i]=image.size.width/image.size.height;
            [self geometry];
            _scroll.contentOffset=CGPointMake(0,_tops[_current]+MIN(offset,[self frame:_current].size.height-1));
            _placing=NO;
        }
    } else _failures[key]=[NSString stringWithFormat:@"%@\n%@",Reason(e),L(@"Tap to retry",@"Toque para tentar de novo")];
    [_views[key] removeFromSuperview]; [_views removeObjectForKey:key];
    if(_reflow) [self settle];
    [self update];
}
- (CGRect)pageFrame:(int)i {
    if(![self doubleAt:i]) return [self frame:i];
    int s=_slot[i];
    BOOL left=MPLeftHalf(MPRealSecond(i,_first[s],_blank[s]),self.rtl);
    return CGRectMake(left?0:_size.width/2,0,_size.width/2,_size.height);
}
- (UIView *)container:(int)i {
    if(![self doubleAt:i]) return _scroll;
    NSNumber *key=@(_slot[i]);
    MPZoom *z=_pairs[key];
    if(!z) {
        z=[[MPZoom alloc] initWithFrame:[self frame:i]];
        z.picture.frame=z.bounds; z.contentSize=z.bounds.size;
        _pairs[key]=z; [_scroll addSubview:z];
        __weak MPZoom *weak=z;
        __weak MPReader *owner=self;
        int first=_first[_slot[i]],limit=_first[_slot[i]+1];
        z.sharper=^{
            MPReader *vc=owner;
            if(!vc) return;
            for(int j=first;j<limit;j++) {
                __weak UIView *page=vc->_views[@(j)];
                if(page.tag!=1) continue;
                sharperPage(vc->_pages,j,^(UIImage *big){
                    if(big&&page&&weak.zoomScale>1.2) SetPicture(((MPFill *)page).picture,big);
                });
            }
        };
    }
    return z.picture;
}
- (void)show:(UIImage *)image at:(int)i {
    CGRect frame=[self pageFrame:i]; UIView *view;
    if([self doubleAt:i]||self.vertical) {
        MPFill *fill=[[MPFill alloc] initWithFrame:frame];
        fill.mask=EdgeMask(image);
        CGFloat w=frame.size.width,h=frame.size.height;
        CGRect page;
        if(self.vertical) {
            CGFloat width=MIN(768,w);
            page=CGRectMake((w-width)/2,0,width,h);
        } else {
            double rect[4];
            MPFitHalf(w,h,image.size.width,image.size.height,frame.origin.x==0,rect);
            page=CGRectMake(rect[0],rect[1],rect[2],rect[3]);
        }
        fill.picture=[[UIView alloc] initWithFrame:page];
        [fill addSubview:fill.picture]; [fill fit:page]; [fill paint:_background];
        SetPicture(fill.picture,image); view=fill;
    } else {
        MPZoom *zoom=[[MPZoom alloc] initWithFrame:frame]; [zoom show:image]; [zoom.fill paint:_background]; view=zoom;
        __weak MPZoom *weak=zoom;
        __weak MPPages *provider=_pages;
        zoom.sharper=^{
            sharperPage(provider,i,^(UIImage *larger){
                MPZoom *z=weak; if(z&&larger&&z.zoomScale>1.2) SetPicture(z.picture,larger);
            });
        };
    }
    view.tag=1; _views[@(i)]=view; [[self container:i] addSubview:view];
    if(self.vertical) return;
    MPZoom *zoom=[self doubleAt:i]?_pairs[@(_slot[i])]:(MPZoom *)view;
    __weak MPReader *reader=self;
    zoom.atRest=^{ [reader settle]; };
    if(_blank[_slot[i]]) {
        // Mirror the paper rectangle across the spine without allocating a bitmap.
        CGRect half=frame;
        half.origin.x=frame.origin.x==0?frame.size.width:0;
        CGRect paper=((MPFill *)view).picture.frame;
        paper.origin.x=half.size.width-CGRectGetMaxX(paper);
        MPFill *blank=[[MPFill alloc] initWithFrame:half]; blank.mask=15;
        blank.picture=[[UIView alloc] initWithFrame:paper];
        blank.picture.backgroundColor=[UIColor colorWithWhite:.97 alpha:1];
        [blank addSubview:blank.picture]; [blank fit:paper]; [blank paint:_background];
        [zoom.blank removeFromSuperview]; zoom.blank=blank; [zoom.picture addSubview:blank];
    }
    if([_pages isKindOfClass:MPPDFPages.class]) {
        UIView *picture=[self doubleAt:i]?((MPFill *)view).picture:zoom.picture;
        zoom.zoomChanged=^(MPZoom *source,CGFloat scale){
            MPReader *owner=reader;
            if(!owner||!owner->_count) return;
            if(source!=(owner->_pairs[@(owner->_slot[owner->_current])]?:owner->_views[@(owner->_current)])) return;
            owner->_documentZoom=scale;
            [owner syncPDFPages];
        };
        [zoom registerPDF:(MPPDFPages *)_pages page:i picture:picture crop:MPPDFCrop(image) sizing:_pdfFit paired:[self doubleAt:i]];
    }
}
@end

UIViewController *Reader(NSDictionary *book,NSArray *feed,NSDictionary *chapter) {
    MPReader *vc=[MPReader new]; vc.book=book; vc.feed=feed; vc.chapter=chapter;
    vc.modalPresentationStyle=UIModalPresentationFullScreen; return vc;
}

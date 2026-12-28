#import "MPUI.h"
#import "../core/MPLayout.h"

@interface MPZoom : UIScrollView <UIScrollViewDelegate>
@property(strong) UIView *picture;
@property(copy) dispatch_block_t sharper;
@property CGFloat ratio;
@end
@implementation MPZoom
- (instancetype)initWithFrame:(CGRect)frame {
    if((self=[super initWithFrame:frame])) {
        self.minimumZoomScale=1; self.maximumZoomScale=4;
        self.showsHorizontalScrollIndicator=NO; self.showsVerticalScrollIndicator=NO;
        self.delegate=self;
        _picture=[UIView new]; [self addSubview:_picture];
    }
    return self;
}
- (UIView *)viewForZoomingInScrollView:(UIScrollView *)sv { return _picture; }
- (void)scrollViewDidZoom:(UIScrollView *)sv {
    _picture.center=CGPointMake(MAX(self.bounds.size.width,self.contentSize.width)/2,MAX(self.bounds.size.height,self.contentSize.height)/2);
    if(self.zoomScale>1.2 && self.sharper) { dispatch_block_t load=self.sharper; self.sharper=nil; load(); }
}
- (void)show:(UIImage *)image {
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
    UIButton *_close,*_modeButton,*_prev,*_next,*_notice,*_end;
    UISlider *_slider;
    NSString *_mode;
    MPTask *_prepare;
    MPPages *_pages;
    NSMutableDictionary *_views,*_tasks,*_failures;
    NSCache *_cache;
    NSMutableSet *_prefetched;
    double *_tops,*_ratios;
    int _count,_current,_last,_generation,_episode;
    CGSize _size;
    BOOL _placing,_busy,_previousIdle;
    UITapGestureRecognizer *_side,*_middle,*_doubleTap;
}
- (BOOL)vertical { return [_mode isEqual:@"vertical"]; }
- (BOOL)rtl { return [_mode isEqual:@"rtl"]; }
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
    _prefetched=[NSMutableSet set]; _cache=[NSCache new]; _cache.totalCostLimit=56*1024*1024;
    _mode=Store.state[@"modes"][BookID(_book)]?:([_book[@"longStrip"] boolValue]?@"vertical":Prefs()[@"mode"]);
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
    _modeButton=Button(@"",self,@selector(modes));
    _prev=Button(L(@"Previous",@"Anterior"),self,@selector(previous));
    _next=Button(L(@"Next",@"Próximo"),self,@selector(advance));
    _slider=[UISlider new]; [_slider addTarget:self action:@selector(slide) forControlEvents:UIControlEventValueChanged];
    for(UIView *v in @[_close,_heading,_modeButton]) [_top addSubview:v];
    for(UIView *v in @[_prev,_slider,_counter,_next]) [_bottom addSubview:v];
    self.view.tintColor=[UIColor colorWithRed:.98 green:.47 blue:.49 alpha:1];
    _side=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(turn:)];
    _middle=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(bars)];
    _doubleTap=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(zoom:)];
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
    [Store flush];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)cancel {
    _generation++; [_prefetched removeAllObjects];
    for(MPTask *t in _tasks.allValues) [t cancel];
    [_tasks removeAllObjects];
    for(UIView *v in _views.allValues) [v removeFromSuperview];
    [_views removeAllObjects]; [_failures removeAllObjects]; [_cache removeAllObjects];
}
- (void)dealloc {
    [_prepare cancel]; [self cancel]; free(_tops); free(_ratios);
}
- (void)didReceiveMemoryWarning { [super didReceiveMemoryWarning]; [_cache removeAllObjects]; ClearCovers(); }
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
    _chapter=ch; _count=0; _current=0; _last=-1;
    _top.hidden=NO; _bottom.hidden=YES; _scroll.hidden=YES; _notice.hidden=NO;
    _heading.text=[NSString stringWithFormat:@"%@  ·  %@",_book[@"title"],ChapterTitle(ch)];
    [_notice setTitle:L(@"Opening chapter…",@"Abrindo capítulo…") forState:UIControlStateNormal];
    _pages=[Sources pages:ch]; _busy=YES;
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
        if(!vc->_tops||!vc->_ratios) { [vc->_notice setTitle:Reason(-4) forState:UIControlStateNormal]; return; }
        vc->_count=count;
        NSDictionary *saved=Store.state[@"progress"][MPKey(ch)];
        vc->_current=MPResume([saved[@"p"] intValue],count,[saved[@"read"] boolValue]);
        vc->_scroll.hidden=NO; vc->_notice.hidden=YES; vc->_bottom.hidden=NO;
        vc->_next.enabled=[vc neighbor:YES]!=nil; vc->_prev.enabled=[vc neighbor:NO]!=nil;
        vc->_slider.maximumValue=MAX(1,count-1); vc->_slider.enabled=count>1;
        vc->_size=CGSizeZero; [vc.view setNeedsLayout];
    };
    if(_pages) _prepare=[_pages prepare:prepared]; else prepared(nil,-8);
}
- (void)bars { _top.hidden=!_top.hidden; _bottom.hidden=_top.hidden; }
- (void)modes {
    NSArray *ids=@[@"rtl",@"ltr",@"vertical"];
    Choose(self,L(@"Reading mode",@"Modo de leitura"),@[ModeName(ids[0]),ModeName(ids[1]),ModeName(ids[2])],^(NSUInteger i){
        self->_mode=ids[i]; Store.state[@"modes"][BookID(self.book)]=ids[i]; [Store changed];
        self->_size=CGSizeZero; [self.view setNeedsLayout];
    });
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize size=self.view.bounds.size; CGFloat w=size.width,h=size.height;
    if(!w||!h||CGSizeEqualToSize(_size,size)) return;
    _size=size; _placing=YES;
    _scroll.frame=self.view.bounds; _notice.frame=CGRectInset(self.view.bounds,60,100);
    _top.frame=CGRectMake(0,0,w,58); _bottom.frame=CGRectMake(0,h-62,w,62);
    _close.frame=CGRectMake(4,0,86,58); _heading.frame=CGRectMake(94,0,w-294,58);
    _modeButton.frame=CGRectMake(w-194,0,188,58); [_modeButton setTitle:ModeName(_mode) forState:UIControlStateNormal];
    _prev.frame=CGRectMake(self.rtl?w-112:0,0,112,62); _next.frame=CGRectMake(self.rtl?0:w-112,0,112,62);
    _slider.frame=CGRectMake(118,0,w-354,62); _counter.frame=CGRectMake(w-226,0,110,62);
    if(!_count) { _placing=NO; return; }
    [self cancel];
    _scroll.pagingEnabled=!self.vertical; _scroll.directionalLockEnabled=YES;
    [_end setTitle:[NSString stringWithFormat:L(@"End of %@\n\n%@",@"Fim de %@\n\n%@"),ChapterTitle(_chapter),_next.enabled?L(@"Next chapter",@"Próximo capítulo"):L(@"Close",@"Fechar")] forState:UIControlStateNormal];
    [self geometry]; _scroll.contentOffset=[self position:_current];
    _placing=NO; [self update];
}
- (CGPoint)position:(int)i {
    return self.vertical?CGPointMake(0,_tops[i]):CGPointMake(MPSlot(i,_count,self.rtl)*_size.width,0);
}
- (CGRect)frame:(int)i {
    CGPoint pos=[self position:i];
    CGFloat w=self.vertical?MIN(768,_size.width):_size.width;
    return CGRectMake(pos.x+(_size.width-w)/2,pos.y,w,self.vertical&&i<_count?_tops[i+1]-_tops[i]:_size.height);
}
- (void)geometry {
    if(self.vertical) {
        _tops[0]=0;
        for(int i=0;i<_count;i++) _tops[i+1]=_tops[i]+MPHeight(_size.width,_ratios[i]);
        _scroll.contentSize=CGSizeMake(_size.width,_tops[_count]+_size.height);
    } else _scroll.contentSize=CGSizeMake(_size.width*(_count+1),_size.height);
    _end.frame=[self frame:_count];
    for(NSNumber *k in _views) ((UIView *)_views[k]).frame=[self frame:k.intValue];
}
- (void)go:(int)i animate:(BOOL)animate {
    if(!_count) return;
    [_scroll setContentOffset:[self position:MAX(0,MIN(_count,i))] animated:animate];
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
    } else [self go:_current+(self.rtl?-step:step) animate:YES];
}
- (void)zoom:(UITapGestureRecognizer *)g {
    MPZoom *z=_views[@(_current)];
    if(![z isKindOfClass:MPZoom.class]) return;
    if(z.zoomScale>1) [z setZoomScale:1 animated:YES];
    else {
        CGPoint pt=[g locationInView:z.picture];
        [z zoomToRect:CGRectMake(pt.x-_size.width/4,pt.y-_size.height/4,_size.width/2,_size.height/2) animated:YES];
    }
}
- (void)scrollViewDidScroll:(UIScrollView *)sv {
    if(_placing||!_count||sv!=_scroll||_size.width<=0) return;
    _current=self.vertical?MPAt(sv.contentOffset.y+0.5,_tops,_count):MPNearest(sv.contentOffset.x,_size.width,_count,self.rtl);
    [self update];
}
- (void)record {
    if(_current>=_count||_last==_current) return;
    UIView *v=_views[@(_current)];
    if(!v||v.tag!=1) return;
    _last=_current;
    Store.state[@"lastKey"][BookID(_book)]=MPKey(_chapter);
    [Store record:MPKey(_chapter) page:_current count:_count];
}
- (void)update {
    if(_placing||!_count) return;
    int page=MIN(_count-1,_current);
    if(!_slider.tracking) _slider.value=self.rtl?_count-1-page:page;
    _counter.text=[NSString stringWithFormat:@"%d / %d",page+1,_count];
    int lo=MAX(0,_current-1),hi=MIN(_count-1,_current+1);
    if(self.vertical) {
        lo=MPAt(_scroll.contentOffset.y-.6*_size.height,_tops,_count);
        hi=MIN(_count-1,MPAt(_scroll.contentOffset.y+1.6*_size.height,_tops,_count));
    }
    for(NSNumber *k in _views.allKeys) if(k.intValue<lo||k.intValue>hi) {
        [_views[k] removeFromSuperview]; [_views removeObjectForKey:k];
    }
    int start=MAX(0,MIN(lo,_current-2)),stop=MIN(_count-1,MAX(hi,_current+3));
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
            placeholder.frame=[self frame:i]; placeholder.enabled=_failures[k]!=nil;
            placeholder.accessibilityIdentifier=k.stringValue;
            _views[k]=placeholder; [_scroll addSubview:placeholder];
        }
    }
    [self record];
    for(int i=_current;i<=stop;i++) [self load:i];
    for(int i=_current-1;i>=start;i--) [self load:i];
}
- (void)retry:(UIButton *)sender {
    NSNumber *key=@(sender.accessibilityIdentifier.intValue);
    [_failures removeObjectForKey:key]; [_views removeObjectForKey:key]; [sender removeFromSuperview]; [self update];
}
- (void)load:(int)i {
    NSNumber *key=@(i);
    if(!_views[key]&&[_prefetched containsObject:key]) return;
    if(_tasks.count>=3||_tasks[key]||_failures[key]||[_cache objectForKey:key]||[_views[key] tag]==1) return;
    int gen=_generation;
    __weak MPReader *weak=self;
    MPTask *marker=[MPTask new]; _tasks[key]=marker;
    MPTask *request=[_pages page:i reply:^(id data,NSInteger e){
        MPReader *vc=weak; if(!vc||gen!=vc->_generation||!vc->_tasks[key]) return;
        if(e) { [vc finish:i image:nil error:e]; return; }
        CGFloat w=vc.vertical?MIN(768,vc->_size.width):vc->_size.width;
        MPTask *ticket=vc->_tasks[key];
        Decode(data,w,vc.vertical?0:vc->_size.height,NO,NO,^(UIImage *img){
            MPReader *owner=weak;
            if(owner&&gen==owner->_generation&&owner->_tasks[key]==ticket) [owner finish:i image:img error:img?0:-5];
        });
    }];
    if(_tasks[key]==marker) _tasks[key]=request;
}
- (void)finish:(int)i image:(UIImage *)image error:(NSInteger)e {
    NSNumber *key=@(i);
    [_tasks removeObjectForKey:key];
    if(image) {
        [_prefetched addObject:key];
        [_cache setObject:image forKey:key cost:(NSUInteger)(image.size.width*image.size.height*4)];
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
    [self update];
}
- (void)show:(UIImage *)image at:(int)i {
    CGRect frame=[self frame:i]; UIView *view;
    if(self.vertical) {
        view=[[UIView alloc] initWithFrame:frame]; SetPicture(view,image);
    } else {
        MPZoom *zoom=[[MPZoom alloc] initWithFrame:frame]; [zoom show:image]; view=zoom;
        __weak MPZoom *weak=zoom;
        __weak MPPages *provider=_pages;
        zoom.sharper=^{
            [provider page:i reply:^(id data,NSInteger error){
                if(!weak||error) return;
                Decode(data,2048,2048,YES,NO,^(UIImage *larger){
                    MPZoom *z=weak; if(z&&larger&&z.zoomScale>1.2) SetPicture(z.picture,larger);
                });
            }];
        };
    }
    view.tag=1; _views[@(i)]=view; [_scroll addSubview:view];
}
@end

UIViewController *Reader(NSDictionary *book,NSArray *feed,NSDictionary *chapter) {
    MPReader *vc=[MPReader new]; vc.book=book; vc.feed=feed; vc.chapter=chapter;
    vc.modalPresentationStyle=UIModalPresentationFullScreen; return vc;
}

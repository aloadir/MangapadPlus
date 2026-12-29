// Navigation methods shared by MPReader and the headless stress runner.
- (BOOL)vertical { return [_mode isEqual:@"vertical"]; }
- (BOOL)rtl { return [_mode hasPrefix:@"rtl"]; }
- (BOOL)paired { return [_mode isEqual:@"rtl2"] || [_mode isEqual:@"ltr2"]; }
- (BOOL)doubleAt:(int)i {
    return i>=0&&i<_count&&(_blank[_slot[i]]||_first[_slot[i]+1]-_first[_slot[i]]==2);
}
- (NSDictionary *)neighbor:(BOOL)forward {
    if([_chapter[@"kind"] isEqual:@"file"]) {
        NSInteger i=[_feed indexOfObject:_chapter];
        if(i==NSNotFound) return nil;
        i+=forward?1:-1;
        return i>=0&&i<(NSInteger)_feed.count?_feed[i]:nil;
    }
    return MPNeighbor(_feed,_chapter,forward);
}
- (void)buildSpreads {
    _spreads=MPPlanSpreads(_count,_ratios,self.paired,_shift,_before,_blank,_first,_slot);
    [self geometry];
    [_scroll setContentOffset:[self position:_current] animated:NO];
}
- (void)settle {
    if(_conserve&&!_reflow&&!_placing&&!_turning&&!_scroll.dragging&&!_scroll.decelerating) [self update];
    if(!_reflow||_placing||!_count||_scroll.dragging||_scroll.decelerating||_turning) return;
    MPZoom *active=_pairs[@(_slot[_current])]?:_views[@(_current)];
    if([active isKindOfClass:MPZoom.class]&&([active pdfBusy]||active.isZooming||(!active.zoomChanged&&active.zoomScale>1.001))) return;
    _reflow=NO; _placing=YES;
    [self stopRequests]; [self clearPages]; [self buildSpreads];
    _placing=NO; [self update];
}
- (void)scrollViewDidEndDragging:(UIScrollView *)sv willDecelerate:(BOOL)decelerate {
    if(!decelerate) [self settle];
}
- (void)scrollViewWillBeginDragging:(UIScrollView *)sv { _turning=NO; if(_conserve) [self update]; }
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
    if(_conserve&&_turning) [self update];
    [_scroll setContentOffset:target animated:_turning];
    if(!_turning) { [self settle]; [self update]; }
}
- (void)slide {
    int i=(int)round(_slider.value);
    [self go:self.rtl?_count-1-i:i animate:NO];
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

// Public catalog cards and chapter links only. Never execute scripts from the page.
static id stage19(NSString *sid,NSString *url,MPOperation op,NSString *key,xmlXPathContextPtr ctx,NSInteger *error) {
    BOOL br=[sid isEqual:@"brscans"];
    NSString *lang=br?@"pt-br":@"en";
    NSURL *base=[NSURL URLWithString:url];
    BOOL popular=op==MPCatalog&&base.path.length<=1;
    if(op==MPDetails) {
        NSString *title=field(ctx,"//h1");
        if(!title.length) return nil;
        NSString *poster=field(ctx,br?"//img[contains(@alt,'thumbnail')]/@src":"//img[@data-src]/@data-src");
        poster=first(poster,field(ctx,"//meta[@property='og:image']/@content"));
        NSMutableDictionary *book=[series(sid,key,title,webURL(poster,url),lang) mutableCopy];
        book[@"desc"]=field(ctx,"//meta[@name='description']/@content");
        return book;
    }
    const char *selector;
    if(op==MPImages) selector=br?"//img[@data-page-index]":
        "//picture/img[@data-src or @src] | //chapter-page//img | //img[contains(@class,'js-page') or contains(@alt,' Page ')]";
    else if(op==MPChapters) selector=br?"//a[contains(@href,'/chapter/') and .//p]":"//a[starts-with(@href,'/chapters/')]";
    else if(popular) selector=br?"(//h2[contains(.,'Top Mang')])[1]/following::a[starts-with(@href,'/manga/') and .//img]":
        "//h4[contains(.,'Trending')]/following::a[starts-with(@href,'/manga/') and .//img]";
    else selector=br?"//a[starts-with(@href,'/manga/') and .//img]":
        "//a[starts-with(@href,'/manga/') and (.//img or .//div[contains(@class,'font-bold')])]";
    xmlXPathObjectPtr nodes=xmlXPathEvalExpression(BAD_CAST selector,ctx);
    if(!nodes) return nil;
    xmlNodePtr saved=ctx->node;
    NSMutableArray *out=[NSMutableArray array];
    NSMutableSet *seen=[NSMutableSet set];
    for(int i=0;nodes->nodesetval&&i<nodes->nodesetval->nodeNr;i++) {
        ctx->node=nodes->nodesetval->nodeTab[i];
        if(op==MPImages) {
            NSString *src=first(field(ctx,"@data-src"),field(ctx,"@src"));
            NSString *image=webURL(src,url);
            if(!image.length||(br&&field(ctx,"@data-page-index").integerValue!=i+1)) {
                [out removeAllObjects]; break;
            }
            [out addObject:image]; continue;
        }
        NSURL *link=[NSURL URLWithString:webURL(field(ctx,"@href"),url)];
        if(![link.host isEqual:base.host]) continue;
        NSString *ident=link.path;
        if(br) {
            if(![ident hasPrefix:@"/manga/"]) continue;
            ident=[ident substringFromIndex:7];
            if(op==MPChapters&&![ident hasPrefix:[key stringByAppendingString:@"/chapter/"]]) continue;
        } else if([ident hasSuffix:@"/"]) ident=[ident substringToIndex:ident.length-1];
        if(!MPRoute(sid,@"",op==MPCatalog?MPDetails:MPImages,ident,nil,1,lang)||[seen containsObject:ident]) continue;
        if(op==MPChapters) {
            NSString *label=br?first(field(ctx,".//p/span[1]"),field(ctx,".//p")):field(ctx,"normalize-space(.)");
            if(!label.length) continue;
            [out addObject:chapter(sid,key,ident,label,number(label),lang)];
        } else {
            NSString *title=br?field(ctx,".//img/@alt"):field(ctx,".//div[contains(@class,'font-bold')]");
            if(!br) title=first(title,field(ctx,"following-sibling::a[1]//div[contains(@class,'font-bold')]"));
            title=first(title,field(ctx,".//img/@alt"));
            if(!title.length) continue;
            NSString *poster=posterFrom(ctx,url);
            if(!poster.length) poster=webURL(field(ctx,"../preceding-sibling::*[1]//img/@data-src"),url);
            [out addObject:series(sid,ident,title,poster,lang)];
        }
        [seen addObject:ident];
    }
    ctx->node=saved;
    xmlXPathFreeObject(nodes);
    if(op==MPImages) {
        if(!out.count) { *error=-7; return nil; }
        return out;
    }
    if(!out.count&&!(op==MPCatalog&&!br&&key.length&&field(ctx,"//text()[contains(.,'No results')]").length)) return nil;
    BOOL more=op==MPCatalog&&!br&&!popular&&field(ctx,"//a[@rel='next' or contains(.,'Next')]/@href").length;
    return batch(out,more,op==MPChapters);
}

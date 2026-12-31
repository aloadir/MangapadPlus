// Public catalog cards and chapter links only. Never execute scripts from the page.
static id stage19(NSString *sid,NSString *url,MPOperation op,NSString *key,xmlXPathContextPtr ctx,NSInteger *error) {
    NSString *lang=@"en";
    NSURL *base=[NSURL URLWithString:url];
    BOOL popular=op==MPCatalog&&base.path.length<=1;
    if(op==MPDetails) {
        NSString *title=field(ctx,"//h1");
        if(!title.length) return nil;
        NSString *poster=field(ctx,"//img[@data-src]/@data-src");
        poster=first(poster,field(ctx,"//meta[@property='og:image']/@content"));
        NSMutableDictionary *book=[series(sid,key,title,webURL(poster,url),lang) mutableCopy];
        book[@"desc"]=field(ctx,"//meta[@name='description']/@content");
        return book;
    }
    const char *selector;
    if(op==MPImages) selector=
        "//picture/img[@data-src or @src] | //chapter-page//img | //img[contains(@class,'js-page') or contains(@alt,' Page ')]";
    else if(op==MPChapters) selector="//a[starts-with(@href,'/chapters/')]";
    else if(popular) selector=
        "//h4[contains(.,'Trending')]/following::a[starts-with(@href,'/manga/') and .//img]";
    else selector=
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
            if(!image.length) {
                [out removeAllObjects]; break;
            }
            [out addObject:image]; continue;
        }
        NSURL *link=[NSURL URLWithString:webURL(field(ctx,"@href"),url)];
        if(![link.host isEqual:base.host]) continue;
        NSString *ident=link.path;
        if([ident hasSuffix:@"/"]) ident=[ident substringToIndex:ident.length-1];
        if(!MPRoute(sid,@"",op==MPCatalog?MPDetails:MPImages,ident,nil,1,lang)||[seen containsObject:ident]) continue;
        if(op==MPChapters) {
            NSString *label=field(ctx,"normalize-space(.)");
            if(!label.length) continue;
            [out addObject:chapter(sid,key,ident,label,number(label),lang)];
        } else {
            NSString *title=field(ctx,".//div[contains(@class,'font-bold')]");
            if(!title.length&&[field(ctx,"following-sibling::a[1]/@href") isEqual:field(ctx,"@href")])
                title=field(ctx,"normalize-space(following-sibling::a[1]//div[contains(@class,'font-bold')])");
            if(!title.length) {
                title=field(ctx,".//img/@alt");
                NSUInteger half=title.length/2;
                NSString *slug=[ident.lastPathComponent stringByReplacingOccurrencesOfString:@"-" withString:@" "];
                if(![slug.lowercaseString isEqual:title.lowercaseString]&&half&&title.length%2&&[title characterAtIndex:half]==' '&&
                   [[title substringToIndex:half] isEqual:[title substringFromIndex:half+1]])
                    title=[title substringToIndex:half];
            }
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
    if(!out.count&&!(op==MPCatalog&&key.length&&field(ctx,"//text()[contains(.,'No results')]").length)) return nil;
    BOOL more=op==MPCatalog&&!popular&&field(ctx,"//a[@rel='next' or contains(.,'Next')]/@href").length;
    return batch(out,more,op==MPChapters);
}

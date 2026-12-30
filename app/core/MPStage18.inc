// Included by MPParse.m. Keep per-provider identifiers compatible with the shared reader.
static NSString *captureText(NSString *pattern,NSString *text);
static NSString *ballCover(NSDictionary *image) {
    NSString *path=[string(map(image[@"cover"])[@"path"]) stringByReplacingOccurrencesOfString:@"\\" withString:@"/"];
    if(path.length) return webURL(path,@"https://bulbasaur.poke-black-and-white.net/covers/");
    for(NSString *name in @[@"file",@"cdn_mangadex",@"cdn_mangaupdate",@"cdn_mangaupdates"]) {
        NSString *url=webURL(string(image[name]),@"https://mangaball.net/");
        if(url.length) return url;
    }
    return @"";
}

static id stage18API(NSString *sid,NSString *url,MPOperation op,NSString *key,NSString *lang,NSDictionary *root,NSInteger *error) {
    BOOL ball=[sid isEqual:@"mangaball"];
    NSString *cdn=ball?@"https://mangaball.net/":@"https://cdn.atsu.moe/static/";
    NSMutableArray *out=[NSMutableArray array];
    if(op==MPImages) {
        NSDictionary *record=map(ball?map(root[@"data"])[@"chapter"]:root[@"readChapter"]);
        for(id row in array(record[@"pages"])) {
            NSString *path=string(ball?row:map(row)[@"image"]);
            NSString *src=webURL(path,cdn);
            // A promotional page is not a downloadable chapter. Never save a partial manifest.
            if(!src.length||[src containsString:@"/static/promo/"]) { *error=-7; return nil; }
            [out addObject:src];
        }
        if(!out.count) { *error=-7; return nil; }
        return out;
    }
    if(op==MPChapters) {
        NSArray *rows=array(root[ball?@"data":@"chapters"]);
        if(!rows) return nil;
        for(id row in rows) {
            NSDictionary *r=map(row);
            NSString *code=[string(r[@"lang"]).lowercaseString stringByReplacingOccurrencesOfString:@"_" withString:@"-"];
            if(ball&&![lang isEqual:code]) continue;
            NSString *ident=string(r[@"id"]), *num=string(r[@"number"]);
            if(!ball) ident=[NSString stringWithFormat:@"%@/%@",key,ident];
            if(!MPRoute(sid,@"",MPImages,ident,nil,1,lang)) continue;
            NSString *title=first(string(r[ball?@"name":@"title"]),num);
            NSMutableDictionary *item=[chapter(sid,key,ident,title,num,lang) mutableCopy];
            item[@"group"]=string(map(r[@"group"])[@"name"]);
            [out addObject:item];
        }
        return batch(out,NO,YES);
    }
    BOOL search=!ball&&key.length&&op==MPCatalog;
    NSArray *rows=op==MPDetails?@[map(root[ball?@"data":@"mangaPage"])]:array(root[ball?@"data":search?@"hits":@"items"]);
    if(!rows) return nil;
    for(id row in rows) {
        NSDictionary *r=search?map(map(row)[@"document"]):map(row);
        NSString *ident=string(r[@"id"]), *title=string(r[ball?@"name":@"title"]);
        if(!title.length||!MPRoute(sid,@"",MPDetails,ident,nil,1,lang)) continue;
        NSString *poster=first(string(r[@"posterMedium"]),first(string(r[@"largeImage"]),string(map(r[@"poster"])[@"largeImage"])));
        NSString *cover=ball?ballCover(map(r[@"image"])):webURL(poster,cdn);
        NSMutableDictionary *item=[series(sid,ident,title,cover,lang) mutableCopy];
        if(op==MPDetails) {
            item[@"author"]=string(map([array(r[@"authors"]) firstObject])[@"name"]);
            item[@"desc"]=ball?first(string([array(r[@"description"]) firstObject]),string(r[@"description"])):string(r[@"synopsis"]);
            return item;
        }
        [out addObject:item];
    }
    if(op==MPDetails||(rows.count&&!out.count)) return nil;
    NSInteger page=[captureText(@"[?&]page=([0-9]+)",url) integerValue];
    BOOL more=ball?page<string(map(root[@"pagination"])[@"total_pages"]).integerValue:
        search?page*24<string(root[@"found"]).integerValue:rows.count==24;
    NSDictionary *result=batch(out,more,NO);
    if(!ball) return result;
    NSMutableDictionary *catalog=[result mutableCopy];
    catalog[@"pageCount"]=@(string(map(root[@"pagination"])[@"total_pages"]).integerValue);
    return catalog;
}

static NSString *captureText(NSString *pattern,NSString *text) {
    NSRegularExpression *regex=[NSRegularExpression regularExpressionWithPattern:pattern options:0 error:NULL];
    NSTextCheckingResult *match=[regex firstMatchInString:text options:0 range:NSMakeRange(0,text.length)];
    return match?[text substringWithRange:[match rangeAtIndex:1]]:@"";
}

// Only read the literal image array referenced by the reader. Never evaluate site code.
static NSArray *katanaPages(NSString *script) {
    NSString *name=captureText(@"data-src['\"]\\s*,\\s*([A-Za-z0-9_]+)",script);
    if(!name.length) return nil;
    NSString *pattern=[NSString stringWithFormat:@"\\b(?:var|let|const)\\s+%@\\s*=\\s*\\[([^\\]]+)\\]",name];
    NSString *body=captureText(pattern,script);
    NSMutableArray *pages=[NSMutableArray array];
    for(NSString *entry in [body componentsSeparatedByString:@","]) {
        if(!trim(entry).length) continue;
        NSString *path=captureText(@"^['\"]([^'\"]+)['\"]$",trim(entry));
        path=[path stringByReplacingOccurrencesOfString:@"\\/" withString:@"/"];
        if(![path hasPrefix:@"https://"]||!webURL(path,@"https://mangakatana.com/").length) return nil;
        [pages addObject:webURL(path,@"https://mangakatana.com/")];
    }
    return pages.count?pages:nil;
}

static id katana(NSString *url,MPOperation op,NSString *key,xmlXPathContextPtr ctx,NSInteger *error) {
    NSString *sid=@"mangakatana";
    // An exact search can redirect straight to the series page.
    if(op==MPCatalog&&key.length&&field(ctx,"//h1[contains(@class,'heading')]").length) {
        NSURL *link=[NSURL URLWithString:webURL(field(ctx,"//link[@rel='canonical']/@href"),url)];
        if(![link.host isEqual:@"mangakatana.com"]||!MPRoute(sid,@"",MPDetails,link.path,nil,1,@"en")) return nil;
        NSDictionary *book=katana(link.absoluteString,MPDetails,link.path,ctx,error);
        return book?batch(@[book],NO,NO):nil;
    }
    if(op==MPDetails) {
        NSString *title=field(ctx,"//h1[contains(@class,'heading')]");
        if(!title.length) return nil;
        NSMutableDictionary *book=[series(sid,key,title,webURL(field(ctx,"//*[contains(@class,'cover')]//img/@src"),url),@"en") mutableCopy];
        book[@"desc"]=field(ctx,"//*[contains(@class,'summary')]/p");
        book[@"author"]=field(ctx,"//*[contains(@class,'author')]");
        return book;
    }
    const char *selector=op==MPImages?"//script[not(@src)]":op==MPChapters?
        "//tr//*[contains(@class,'chapter')]//a[@href]":"//*[@id='book_list']//h3/a[@href]";
    xmlXPathObjectPtr nodes=xmlXPathEvalExpression(BAD_CAST selector,ctx);
    if(!nodes) return nil;
    xmlNodePtr saved=ctx->node;
    NSMutableArray *out=[NSMutableArray array];
    NSMutableString *script=[NSMutableString string];
    NSMutableSet *seen=[NSMutableSet set];
    for(int i=0;nodes->nodesetval&&i<nodes->nodesetval->nodeNr;i++) {
        ctx->node=nodes->nodesetval->nodeTab[i];
        if(op==MPImages) { [script appendFormat:@"%@\n",field(ctx,".")]; continue; }
        NSURL *link=[NSURL URLWithString:webURL(field(ctx,"@href"),url)];
        NSString *path=link.path, *title=field(ctx,".");
        if(![link.host isEqual:@"mangakatana.com"]||!title.length||[seen containsObject:path]) continue;
        if(!MPRoute(sid,@"",op==MPCatalog?MPDetails:MPImages,path,nil,1,@"en")) continue;
        [seen addObject:path];
        if(op==MPCatalog) [out addObject:series(sid,path,title,posterFrom(ctx,url),@"en")];
        else if([path hasPrefix:[key stringByAppendingString:@"/"]])
            [out addObject:chapter(sid,key,path,title,number(link.lastPathComponent),@"en")];
    }
    ctx->node=saved;
    xmlXPathFreeObject(nodes);
    if(op==MPImages) { *error=-7; return katanaPages(script); }
    if(!out.count&&(op!=MPCatalog||!field(ctx,"//*[@id='book_list']/@id").length)) return nil;
    return batch(out,op==MPCatalog&&field(ctx,"//a[contains(@class,'next') and contains(@class,'page-numbers')]/@href").length,op==MPChapters);
}

#import "MPSources.h"
#include <libxml/HTMLparser.h>
#include <libxml/xpath.h>

static NSDictionary *map(id v) { return [v isKindOfClass:NSDictionary.class]?v:@{}; }
static NSArray *array(id v) { return [v isKindOfClass:NSArray.class]?v:nil; }
static NSString *string(id v) { return [v isKindOfClass:NSNumber.class]?[v stringValue]:MPText(v); }
static NSString *trim(NSString *v) { return [v stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; }
static NSString *first(NSString *a,NSString *b) { return a.length?a:b; }
static NSString *absolute(NSString *s,NSString *base) {
    if(!s.length) return @"";
    NSURL *url=[[NSURL URLWithString:s relativeToURL:[NSURL URLWithString:base]] absoluteURL];
    if(![url.scheme isEqual:@"https"] || url.user || url.password || !url.host.length || (url.port && url.port.integerValue!=443)) return @"";
    return url.absoluteString;
}
static NSString *number(NSString *name) {
    NSRange r=[name rangeOfString:@"[0-9]+([.,][0-9]+)?" options:NSRegularExpressionSearch];
    return r.location==NSNotFound?@"":[[name substringWithRange:r] stringByReplacingOccurrencesOfString:@"," withString:@"."];
}
static NSDictionary *series(NSString *sid,NSString *key,NSString *title,NSString *cover,NSString *lang) {
    return @{@"source":sid,@"ident":key,@"title":title,@"coverURL":cover,@"langs":@[lang],
             @"author":@"",@"desc":@"",@"status":@"",@"originalLang":@"",@"longStrip":@NO};
}
static NSDictionary *chapter(NSString *sid,NSString *parent,NSString *key,NSString *name,NSString *num,NSString *lang) {
    return @{@"source":sid,@"kind":sid,@"mangaId":parent,@"ident":key,@"title":name,@"lang":lang,
             @"number":num,@"volume":@"",@"group":@"",@"readableAt":@"",@"externalURL":@"",
             @"pages":@0,@"pageCountUnknown":@YES};
}
static NSDictionary *batch(NSArray *items,BOOL more,BOOL feed) {
    return @{@"items":feed?MPSorted(items):items,@"received":@(items.count),@"hasMore":@(more&&items.count)};
}
static NSString *xmlString(xmlChar *raw) {
    if(!raw) return @"";
    NSString *s=[NSString stringWithUTF8String:(const char *)raw];
    xmlFree(raw);
    return trim(s?:@"");
}
static NSString *field(xmlXPathContextPtr ctx,const char *expr) {
    xmlXPathObjectPtr o=xmlXPathEvalExpression(BAD_CAST expr,ctx);
    if(!o) return @"";
    NSString *result=xmlString(xmlXPathCastToString(o));
    xmlXPathFreeObject(o);
    return result;
}
static NSString *plain(NSString *s) {
    if(!s.length) return @"";
    NSData *data=[s dataUsingEncoding:NSUTF8StringEncoding];
    htmlDocPtr d=htmlReadMemory(data.bytes,(int)data.length,NULL,"UTF-8",HTML_PARSE_NONET|HTML_PARSE_NOERROR|HTML_PARSE_NOWARNING);
    if(!d) return @"";
    NSString *out=xmlString(xmlNodeGetContent(xmlDocGetRootElement(d)));
    xmlFreeDoc(d);
    return out;
}
static id json(NSString *sid,NSString *url,MPOperation op,NSString *key,NSString *lang,id raw) {
    BOOL fire=[sid isEqual:@"mangafire"];
    NSDictionary *root=map(raw);
    id payload=fire?root[@"data"]:raw;
    BOOL more=fire?[map(root[@"meta"])[@"has_more"] isEqual:@YES]:MPText(root[@"next"]).length>0;
    NSArray *rows=array(payload);
    if(op==MPDetails) rows=@[map(payload)];
    if(!fire && op==MPCatalog && !rows) rows=array(root[@"results"]);
    if(!fire && op==MPChapters) rows=array(root[@"chapters"]);
    if(op==MPImages) rows=fire?array(map(map(payload)[@"pages"])[@"items"]):array(root[@"pages"]);
    if(!rows) return nil;
    NSMutableArray *out=[NSMutableArray array];
    for(id row in rows) {
        NSDictionary *d=map(row);
        NSString *ident=string(d[@"id"]), *title=MPText(d[@"title"]);
        if(op==MPImages) {
            NSDictionary *images=map(d[@"images"]);
            NSString *image=fire?MPText(d[@"url"]):first(MPText(images[@"translated"]),MPText(images[@"original"]));
            NSString *resolved=absolute(image,url);
            if(!resolved.length) return nil;
            [out addObject:resolved];
        } else if(op==MPChapters) {
            if(!ident.length) continue;
            NSString *num=fire?string(d[@"number"]):number(title);
            NSMutableDictionary *ch=[chapter(sid,key,ident,fire?MPText(d[@"name"]):title,num,lang) mutableCopy];
            ch[@"volume"]=string(d[@"volume"]);
            id date=d[@"created_at"];
            if([date isKindOfClass:NSNumber.class]) {
                NSDateFormatter *fmt=[NSDateFormatter new];
                fmt.locale=[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
                fmt.timeZone=[NSTimeZone timeZoneForSecondsFromGMT:0];
                fmt.dateFormat=@"yyyy-MM-dd'T'HH:mm:ss'Z'";
                ch[@"readableAt"]=[fmt stringFromDate:[NSDate dateWithTimeIntervalSince1970:[date doubleValue]]];
            } else ch[@"readableAt"]=MPText(date);
            [out addObject:ch];
        } else {
            if(fire) {
                NSString *slug=MPText(d[@"url"]).lastPathComponent;
                ident=[slug containsString:@"."]?[slug componentsSeparatedByString:@"."].lastObject:[slug componentsSeparatedByString:@"-"].firstObject;
            }
            if(op==MPDetails) ident=key;
            if(!ident.length||!title.length) continue;
            NSString *image=fire?MPText(map(d[@"poster"])[@"large"]):MPText(map(d[@"thumbnail"])[@"original"]);
            NSMutableDictionary *m=[series(sid,ident,title,absolute(image,url),lang) mutableCopy];
            m[@"desc"]=fire?plain(MPText(d[@"synopsis_html"])):MPText(d[@"description"]);
            m[@"status"]=MPText(d[@"status"]);
            NSMutableArray *authors=[NSMutableArray array];
            for(id author in array(d[@"authors"])) if(MPText(map(author)[@"name"]).length) [authors addObject:map(author)[@"name"]];
            m[@"author"]=[authors componentsJoinedByString:@", "];
            [out addObject:m];
        }
    }
    if(rows.count&&!out.count) return nil;
    if(op==MPDetails) return out.firstObject;
    if(op==MPImages) return out.count?out:nil;
    return batch(out,more,op==MPChapters);
}

static id html(NSString *sid,NSString *url,MPOperation op,NSString *key,NSString *lang,xmlXPathContextPtr ctx,NSInteger *error) {
    BOOL weeb=[sid isEqual:@"weebcentral"], go=[sid isEqual:@"mangago"];
    if(field(ctx,"//form[contains(@action,'challenge')] | //*[@id='challenge-form' or @id='captcha']/@id").length) {
        *error=-3; return nil;
    }
    if(op==MPDetails) {
        NSString *title=first(field(ctx,"//h1"),field(ctx,"//meta[@property='og:title']/@content"));
        if(!title.length) return nil;
        NSString *poster=absolute(field(ctx,"//meta[@property='og:image']/@content"),url);
        NSMutableDictionary *m=[series(sid,key,title,poster,lang) mutableCopy];
        m[@"desc"]=first(field(ctx,"//meta[@name='description']/@content"),field(ctx,"//*[contains(@class,'manga_summary') or @id='fullcontent']"));
        m[@"author"]=field(ctx,"//*[contains(@class,'detail-info-right-say')]//a | //li[strong[contains(.,'Author')]]//a");
        return m;
    }
    const char *path;
    if(op==MPCatalog) {
        path=weeb?"//article//a[contains(@href,'/series/')]":go?"//a[contains(@href,'/read-manga/') and (contains(@class,'thm-effect') or @title or .//img)]":
            "//ul[contains(@class,'manga-list-')]//li//a[contains(@href,'/manga/')]";
    } else if(op==MPChapters) {
        path=weeb?"//a[contains(@href,'/chapters/')]":go?"//a[contains(@class,'chico')]":
            "//ul[contains(@class,'detail-main-list')]//li//a[@href]";
    } else {
        path=weeb?"//section[contains(@x-data,'scroll')]/img":go?
            "//*[@id='viewer' or @id='manga_reader']//img[@src or @data-original]":
            "//*[@id='viewer']//img | //img[@data-original]";
    }
    xmlXPathObjectPtr matches=xmlXPathEvalExpression(BAD_CAST path,ctx);
    if(!matches) return nil;
    xmlNodeSetPtr nodes=matches->nodesetval;
    BOOL more=field(ctx,"//a[@rel='next']/@href | //button[contains(@hx-get,'offset')]/@hx-get | //a[contains(@class,'active')]/following-sibling::a[2]/@href | //*[@class='current']/following-sibling::li[1]/a/@href").length>0;
    NSMutableSet *seen=[NSMutableSet set];
    NSMutableArray *out=[NSMutableArray array];
    for(int i=0;nodes&&i<nodes->nodeNr;i++) {
        ctx->node=nodes->nodeTab[i];
        if(op==MPImages) {
            NSString *image=absolute(first(field(ctx,"@data-original"),field(ctx,"@src")),url);
            if(!image.length) { [out removeAllObjects]; break; }
            [out addObject:image]; continue;
        }
        NSURL *link=[NSURL URLWithString:absolute(field(ctx,"@href"),url)];
        NSString *ident=link.path;
        if(![link.host isEqual:[NSURL URLWithString:url].host]||!ident.length||[seen containsObject:ident]) continue;
        if(!MPRoute(sid,@"",op==MPCatalog?MPDetails:MPImages,ident,nil,1,lang)) continue;
        NSString *name=first(field(ctx,"@title"),first(field(ctx,".//img/@alt"),field(ctx,"normalize-space(.)")));
        if(!name.length) continue;
        if(op==MPCatalog) {
            NSString *img=first(field(ctx,".//img/@data-src"),field(ctx,".//img/@src"));
            [out addObject:series(sid,ident,name,absolute(img,url),lang)];
        } else {
            NSString *label=first(field(ctx,".//p[1]"),name);
            NSRange r=[label rangeOfString:@"(ch(apter)?\\.?|episode)\\s*[0-9]+([.,][0-9]+)?" options:NSRegularExpressionSearch|NSCaseInsensitiveSearch];
            NSString *num=number(r.location==NSNotFound?label:[label substringWithRange:r]);
            [out addObject:chapter(sid,key,ident,label,num,lang)];
        }
        [seen addObject:ident];
    }
    xmlXPathFreeObject(matches);
    if(!out.count) {
        if(op==MPImages) *error=-7;
        if(op==MPCatalog && field(ctx,"//*[contains(@class,'no-results') or contains(@class,'no-result')]").length) return batch(@[],NO,NO);
        return nil;
    }
    if(op==MPImages) return out;
    return batch(out,more,op==MPChapters);
}
id MPParse(NSString *sid,NSString *url,MPOperation op,NSString *key,NSString *lang,NSData *data,NSInteger *error) {
    *error=-5;
    if(!data.length || data.length>8*1024*1024) return nil;
    id result=nil;
    if([sid isEqual:@"mangafire"]||[sid isEqual:@"brscans"]) {
        id raw=[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
        result=json(sid,url,op,key,lang,raw);
    } else {
        htmlDocPtr doc=htmlReadMemory(data.bytes,(int)data.length,NULL,"UTF-8",HTML_PARSE_NONET|HTML_PARSE_NOERROR|HTML_PARSE_NOWARNING);
        if(!doc) return nil;
        xmlXPathContextPtr ctx=xmlXPathNewContext(doc);
        if(ctx) {
            result=html(sid,url,op,key,lang,ctx,error);
            xmlXPathFreeContext(ctx);
        }
        xmlFreeDoc(doc);
    }
    if(result) *error=0;
    return result;
}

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
static id cubari(NSString *key,MPOperation op,NSDictionary *raw,NSInteger *error) {
    NSDictionary *chapters=map(raw[@"chapters"]);
    NSString *title=first(MPText(raw[@"title"]),MPText(raw[@"name"]));
    if(!chapters.count) return nil;
    if(op==MPDetails && title.length) {
        NSMutableDictionary *m=[series(@"cubari",key,title,absolute(MPText(raw[@"cover"]),@"https://cubari.moe/"),@"und") mutableCopy];
        m[@"desc"]=MPText(raw[@"description"]); m[@"author"]=MPText(raw[@"author"]);
        return m;
    }
    NSMutableArray *out=[NSMutableArray array];
    if(op==MPChapters) {
        for(NSString *n in chapters) {
            if(!n.length||[n containsString:@"#"]) continue;
            NSString *ident=[key stringByAppendingFormat:@"#%@",n];
            [out addObject:chapter(@"cubari",key,ident,MPText(map(chapters[n])[@"title"]),n,@"und")];
        }
        return batch(out,NO,YES);
    }
    if(op!=MPImages) return nil;
    NSDictionary *groups=map(map(chapters[[key componentsSeparatedByString:@"#"].lastObject])[@"groups"]);
    for(NSString *group in [groups.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        NSArray *pages=array(groups[group]);
        for(id item in pages) {
            NSString *src=first(MPText(item),MPText(map(item)[@"src"]));
            if(![src hasPrefix:@"https://"]||!absolute(src,@"https://cubari.moe/").length) { [out removeAllObjects]; break; }
            [out addObject:src];
        }
        if(out.count) return out;
    }
    *error=-7; return nil;
}
static NSString *webURL(NSString *raw,NSString *base) {
    if(!raw.length||[raw hasPrefix:@"data:"]) return @"";
    NSMutableCharacterSet *allowed=[NSCharacterSet.URLQueryAllowedCharacterSet mutableCopy];
    [allowed addCharactersInString:@"%#"];
    return absolute([raw stringByAddingPercentEncodingWithAllowedCharacters:allowed],base);
}
static NSString *posterFrom(xmlXPathContextPtr ctx,NSString *url) {
    const char *paths[]={".//img/@data-src",".//img/@data-original",".//img/@src",
        "ancestor::*[self::article or self::li or self::div or self::tr][.//img][1]//img/@data-src",
        "ancestor::*[self::article or self::li or self::div or self::tr][.//img][1]//img/@src"};
    for(int i=0;i<5;i++) {
        NSString *src=webURL(field(ctx,paths[i]),url);
        if(src.length) return src;
    }
    return @"";
}
#include "MPStage18.inc"
#include "MPStage19.inc"

static id extraSite(NSString *sid,NSString *url,MPOperation op,NSString *key,NSString *lang,xmlXPathContextPtr ctx,NSInteger *error) {
    BOOL freak=[sid isEqual:@"mangafreak"], demon=[sid isEqual:@"mangademon"];
    NSURL *base=[NSURL URLWithString:url];
    if(op==MPDetails) {
        NSString *title=first(field(ctx,"//h1/text()[normalize-space()]"),field(ctx,"//h1"));
        if(!title.length) title=field(ctx,"//meta[@property='og:title']/@content");
        if(!title.length) return nil;
        NSString *cover=field(ctx,"//*[@id='manga-page' or contains(@class,'manga_series_image')]//img/@src | //img[contains(@src,'thumb.mghcdn.com')]/@src");
        cover=first(cover,field(ctx,"//meta[@property='og:image']/@content"));
        NSMutableDictionary *item=[series(sid,key,title,webURL(cover,url),lang) mutableCopy];
        item[@"desc"]=first(field(ctx,"//*[@id='manga-info-rightColumn']//div[contains(@class,'white-font')] | //*[contains(@class,'manga_series_description')]"),field(ctx,"//meta[@name='description' or @property='og:description']/@content"));
        item[@"author"]=field(ctx,"//*[@id='manga-info-stats']//div[li[contains(.,'Author')]]/li[2] | //a[contains(@href,'/author/')]");
        return item;
    }
    const char *xpath;
    if(op==MPCatalog) {
        xpath=freak?"//a[contains(@href,'Manga/')]":demon?"//a[contains(@href,'manga/') and not(ancestor::*[contains(@class,'updates-element') and .//*[contains(@class,'toffee-badge')]])]":"//a[contains(@href,'/manga/')]";
        if(freak&&[base.path isEqual:@"/"]&&field(ctx,"//a[@datamanga]/@href").length)
            xpath="//a[@datamanga and contains(@href,'Manga/')]";
    } else if(op==MPChapters) {
        xpath=freak?"//a[contains(@href,'Read1_')]":demon?"//*[@id='chapters-list']//a[contains(@class,'chplinks')]":"//a[contains(@href,'/chapter/')]";
    } else {
        xpath=freak?"//img[starts-with(@id,'gohere') or (contains(@src,'images.mangafreak') and contains(@alt,' Page '))]":
            demon?"//img[contains(@class,'imgholder')]":
            "//img[contains(@src,'imgx.mghcdn') or contains(@data-src,'imgx.mghcdn') or contains(@alt,' - #')]";
    }
    xmlXPathObjectPtr match=xmlXPathEvalExpression(BAD_CAST xpath,ctx);
    if(!match) return nil;
    xmlNodeSetPtr nodes=match->nodesetval;
    NSMutableArray *out=[NSMutableArray array];
    NSMutableSet *seen=[NSMutableSet set];
    for(int i=0;nodes&&i<nodes->nodeNr;i++) @autoreleasepool {
        ctx->node=nodes->nodeTab[i];
        if(op==MPImages) {
            NSString *src=first(webURL(field(ctx,"@data-src"),url),webURL(field(ctx,"@src"),url));
            if(!src.length) { [out removeAllObjects]; break; }
            if(![seen containsObject:src]) { [seen addObject:src]; [out addObject:src]; }
            continue;
        }
        NSString *href=webURL(field(ctx,"@href"),url);
        NSURL *link=[NSURL URLWithString:href];
        if(![link.host.lowercaseString isEqual:base.host.lowercaseString]) continue;
        NSString *origin=[NSString stringWithFormat:@"https://%@",link.host];
        if(![href hasPrefix:origin]) continue;
        NSString *ident=[[href substringFromIndex:origin.length] componentsSeparatedByString:@"#"].firstObject;
        if(op==MPCatalog||!demon) ident=[ident componentsSeparatedByString:@"?"].firstObject;
        if([ident hasSuffix:@"/"]) ident=[ident substringToIndex:ident.length-1];
        if(!ident.length||[seen containsObject:ident]||!MPRoute(sid,@"",op==MPCatalog?MPDetails:MPImages,ident,nil,1,lang)) continue;
        NSString *name=field(ctx,"normalize-space(.)");
        if(op==MPCatalog) {
            NSString *slug=[ident.lastPathComponent.stringByRemovingPercentEncoding stringByReplacingOccurrencesOfString:freak?@"_":@"-" withString:@" "];
            NSString *heading=field(ctx,".//h1 | .//h2 | .//h3 | .//h4 | .//*[contains(@class,'seach-right')]/div[1]");
            name=first(heading,first(name,first(field(ctx,"@title"),field(ctx,".//img/@alt"))));
            if(demon) {
                NSString *full=first(field(ctx,"@title"),field(ctx,".//*[@title][1]/@title"));
                NSString *label=first(heading,field(ctx,"normalize-space(.//span[1])"));
                if(full.length) name=full;
                else if([name containsString:@"..."]||[name containsString:@"…"]) name=slug;
                else if(label.length) name=label;
                else name=first(field(ctx,"normalize-space(text()[normalize-space()][1])"),name);
            }
            if(!name.length||[name hasPrefix:@"#"]||[name.lowercaseString hasSuffix:@" manga"]) name=slug;
            if(!name.length) continue;
            [out addObject:series(sid,ident,name,posterFrom(ctx,url),lang)];
        } else {
            NSString *num=@"";
            if(freak) {
                if(![ident hasPrefix:[NSString stringWithFormat:@"/Read1_%@_",key.lastPathComponent]]) continue;
                num=number([ident componentsSeparatedByString:@"_"].lastObject);
            } else if(!demon) {
                if(![ident hasPrefix:[NSString stringWithFormat:@"/chapter/%@/",key.lastPathComponent]]) continue;
                num=number(ident.lastPathComponent);
                // MangaHub can also link a chapter label to an unrelated numeric ID.
                // Only use the matching canonical link supplied in the same listing.
                NSRange label=[name rangeOfString:@"^(#|Chapter\\s+)\\s*[0-9]+(\\.[0-9]+)?" options:NSRegularExpressionSearch|NSCaseInsensitiveSearch];
                if(label.location!=NSNotFound&&[number([name substringWithRange:label]) doubleValue]!=num.doubleValue) continue;
                if(!num.length) continue;
            } else {
                name=first(field(ctx,"normalize-space(text()[normalize-space()][1])"),name);
                num=number(name);
            }
            if(!num.length) num=number(name);
            if(!name.length||[name isEqual:@"Start Reading"]) name=[@"Chapter " stringByAppendingString:num];
            [out addObject:chapter(sid,key,ident,name,num,lang)];
        }
        [seen addObject:ident];
    }
    xmlXPathFreeObject(match);
    if(op==MPImages) {
        if(!out.count) {
            *error=-7;
            MPEvent(sid,@"Source",-7,field(ctx,"//a[contains(@href,'/chapter/')]/@href").length?
                @"No reader images, chapter links present (possible series redirect)":
                @"No usable reader image references in HTML");
        }
        return out.count?out:nil;
    }
    if(!out.count) {
        if(op==MPCatalog&&key.length&&field(ctx,"//*[contains(@class,'no-result')] | //text()[contains(.,'No results') or contains(.,'No manga found')]").length) return batch(@[],NO,NO);
        return nil;
    }
    BOOL more=NO;
    if(op==MPCatalog) {
        if(freak) more=[base.path hasPrefix:@"/Latest_Releases"]&&field(ctx,"//a[normalize-space(.)='›' or @rel='next']/@href").length;
        else if(demon) more=!key.length&&field(ctx,"//a[contains(.,'Next') or @rel='next']/@href").length;
        else more=field(ctx,"//a[@rel='next' or contains(@href,'/page/')]/@href").length||out.count>=20;
    }
    return batch(out,more,op==MPChapters);
}
// Upgrade only known image links. Keep signed paths and queries intact.
static NSString *readerAsset(NSString *raw,NSString *base,NSString *sid) {
    if([raw hasPrefix:@"//"]) raw=[@"https:" stringByAppendingString:raw];
    if([raw hasPrefix:@"http://"]) {
        NSString *host=[NSURL URLWithString:raw].host.lowercaseString;
        BOOL fox=[sid isEqual:@"mangafox"];
        if(fox?([host isEqual:@"fmcdn.mfcdn.net"]||[host hasSuffix:@".mangafox.me"]):
               ([host isEqual:@"fmcdn.mangahere.com"]||[host hasSuffix:@".mangahere.org"]))
            raw=[@"https://" stringByAppendingString:[raw substringFromIndex:7]];
    }
    return webURL(raw,base);
}

static id html(NSString *sid,NSString *url,MPOperation op,NSString *key,NSString *lang,xmlXPathContextPtr ctx,NSInteger *error) {
    BOOL weeb=[sid isEqual:@"weebcentral"];
    BOOL mobileReader=[sid isEqual:@"mangafox"]||[sid isEqual:@"mangahere"];
    if(field(ctx,"//form[contains(@action,'challenge')] | //*[@id='challenge-form' or @id='captcha']/@id").length) {
        *error=-3; return nil;
    }
    if([sid isEqual:@"mangapill"]) return stage19(sid,url,op,key,ctx,error);
    if([sid isEqual:@"mangakatana"]) return katana(url,op,key,ctx,error);
    if([@[@"mangafreak",@"mangademon",@"mangahub"] containsObject:sid])
        return extraSite(sid,url,op,key,lang,ctx,error);
    if(op==MPDetails) {
        NSString *title=first(field(ctx,"//h1"),field(ctx,"//meta[@property='og:title']/@content"));
        if(mobileReader) title=first(field(ctx,"//*[contains(@class,'detail-info-right-title')]/text()[normalize-space()][1]"),
            first(title,field(ctx,"//*[contains(@class,'detail-info-right-title')]")));
        if(!title.length) return nil;
        NSString *raw=field(ctx,"//meta[@property='og:image']/@content");
        NSString *poster=mobileReader?readerAsset(raw,url,sid):absolute(raw,url);
        if(mobileReader&&!poster.length) poster=readerAsset(field(ctx,"//img[contains(@class,'detail-info-cover')]/@src"),url,sid);
        NSMutableDictionary *m=[series(sid,key,title,poster,lang) mutableCopy];
        m[@"desc"]=first(field(ctx,"//meta[@name='description']/@content"),field(ctx,"//*[contains(@class,'manga_summary') or @id='fullcontent']"));
        m[@"author"]=field(ctx,"//*[contains(@class,'detail-info-right-say')]//a | //li[strong[contains(.,'Author')]]//a");
        return m;
    }
    const char *path;
    if(op==MPCatalog) {
        path=weeb?"//article//a[contains(@href,'/series/')]":
            "//ul[contains(@class,'manga-list-')]//li//a[contains(@href,'/manga/')]";
    } else if(op==MPChapters) {
        path=weeb?"//a[contains(@href,'/chapters/')]":
            "//ul[contains(@class,'detail-main-list')]//li//a[@href]";
    } else {
        path=weeb?"//section[contains(@x-data,'scroll')]/img":
            (field(ctx,"//img[@data-original]/@data-original").length?
                "//img[@data-original and (contains(@class,'reader-page') or contains(@class,'lazy') or ancestor::*[@id='viewer'])]":
                "//*[@id='viewer']//img");
    }
    BOOL livre=[sid isEqual:@"mangalivre"], read=[sid isEqual:@"mangaread"];
    if(livre||read) {
        if(op==MPCatalog) path="//a[contains(@href,'/manga/') and (.//img or @title or parent::h2 or parent::h3 or parent::h4)]";
        else if(op==MPChapters) path=livre?
            "//a[contains(@href,'/capitulo/')]":"//a[contains(@href,'/manga/') and (contains(@href,'/chapter-') or ancestor::li[contains(@class,'wp-manga-chapter')])]";
        else path=livre?            "//img[starts-with(@alt,'Página ') or contains(@class,'reader-page') or ancestor::*[@id='reader']]":
            "//img[starts-with(@id,'image-') or contains(@class,'wp-manga-chapter-img') or ancestor::*[contains(@class,'page-break') or contains(@class,'reading-content')]]";
    }
    if(read&&op==MPImages&&field(ctx,"//img[starts-with(@id,'image-')]/@id").length)
        path="//img[starts-with(@id,'image-')]";
    xmlXPathObjectPtr matches=xmlXPathEvalExpression(BAD_CAST path,ctx);
    if(!matches) return nil;
    xmlNodeSetPtr nodes=matches->nodesetval;
    BOOL more=field(ctx,"//a[@rel='next']/@href | //button[contains(@hx-get,'offset')]/@hx-get | //a[contains(@class,'active')]/following-sibling::a[2]/@href | //*[@class='current']/following-sibling::li[1]/a/@href").length>0;
    NSMutableSet *seen=[NSMutableSet set];
    NSMutableArray *out=[NSMutableArray array];
    // The cover often precedes a separate heading. Pair by series URL, never position.
    NSMutableDictionary *headings=[NSMutableDictionary dictionary];
    if(read&&op==MPCatalog) {
        for(int i=0;nodes&&i<nodes->nodeNr;i++) {
            ctx->node=nodes->nodeTab[i];
            NSString *heading=field(ctx,"normalize-space(self::a[parent::h2 or parent::h3 or parent::h4])");
            if(!heading.length) continue;
            NSURL *link=[NSURL URLWithString:absolute(field(ctx,"@href"),url)];
            NSString *path=link.path;
            if([path hasSuffix:@"/"]) path=[path substringToIndex:path.length-1];
            if(path.length&&[link.host isEqual:[NSURL URLWithString:url].host]) headings[path]=heading;
        }
    }
    for(int i=0;nodes&&i<nodes->nodeNr;i++) {
        ctx->node=nodes->nodeTab[i];
        if(op==MPImages) {
            NSString *image=absolute(first(field(ctx,"@data-src"),first(field(ctx,"@data-original"),first(field(ctx,"@data-lazy-src"),field(ctx,"@src")))),url);
            if(mobileReader) {
                NSString *raw=first(field(ctx,"@data-original"),first(field(ctx,"@data-src"),field(ctx,"@src")));
                image=readerAsset(raw,url,sid);
            }
            if(read) {
                // Lazy loading can leave a non-image placeholder ahead of the public source.
                image=@"";
                const char *attrs[]={"@data-src","@data-original","@data-lazy-src","@src"};
                for(int a=0;a<4&&!image.length;a++) {
                    NSString *raw=field(ctx,attrs[a]);
                    if(!raw.length||[raw hasPrefix:@"data:"]) continue;
                    if([raw hasPrefix:@"http://www.mangaread.org/"]||[raw hasPrefix:@"http://mangaread.org/"])
                        raw=[@"https://" stringByAppendingString:[raw substringFromIndex:7]];
                    NSString *safe=[raw stringByReplacingOccurrencesOfString:@" " withString:@"%20"];
                    image=absolute(safe,url);
                    if(!image.length&&[safe hasPrefix:@"https://"]) {
                        NSMutableCharacterSet *allowed=[NSCharacterSet.URLQueryAllowedCharacterSet mutableCopy];
                        [allowed addCharactersInString:@"%"];
                        image=absolute([safe stringByAddingPercentEncodingWithAllowedCharacters:allowed],url);
                    }
                }
                if(image.length&&[seen containsObject:image]) continue;
                if(image.length) [seen addObject:image];
            }
            if(!image.length) { [out removeAllObjects]; break; }
            [out addObject:image]; continue;
        }
        NSURL *link=[NSURL URLWithString:absolute(field(ctx,"@href"),url)];
        NSString *ident=link.path;
        if((read||livre||mobileReader)&&[ident hasSuffix:@"/"]) ident=[ident substringToIndex:ident.length-1];
        if(![link.host isEqual:[NSURL URLWithString:url].host]||!ident.length||[seen containsObject:ident]) continue;
        if(!MPRoute(sid,@"",op==MPCatalog?MPDetails:MPImages,ident,nil,1,lang)) continue;
        NSString *name=first(field(ctx,"@title"),first(field(ctx,".//img/@alt"),field(ctx,"normalize-space(.)")));
        if(op==MPCatalog&&(livre||read)) {
            name=first(field(ctx,".//img/@alt"),first(field(ctx,".//h2 | .//h3 | .//div[contains(@class,'font-bold')]"),name));
            if(!name.length||[name hasPrefix:@"◆"]||[name containsString:@"LER AGORA"]) continue;
        }
        if(op==MPCatalog&&weeb) {
            NSString *label=field(ctx,"normalize-space(.//span[not(*)][normalize-space()][1])");
            if([name.lowercaseString hasSuffix:@" cover"]&&[name isEqual:field(ctx,".//img/@alt")]) {
                NSString *plain=trim([name substringToIndex:name.length-6]);
                if(plain.length) name=plain;
            } else if(!name.length) name=label;
        }
        if(op==MPCatalog&&read) {
            NSString *alt=field(ctx,".//img/@alt");
            NSString *label=first(headings[ident],first(field(ctx,"@title"),field(ctx,"normalize-space(.//h3 | .//h4)")));
            if(label.length) name=label;
            else if([name isEqual:alt]) {
                for(NSString *prefix in @[@"Read Manhua ",@"Read Manhwa ",@"Read Manga "])
                    if([name.lowercaseString hasPrefix:prefix.lowercaseString]&&name.length>prefix.length) {
                        name=trim([name substringFromIndex:prefix.length]); break;
                    }
                if([name isEqual:ident.lastPathComponent]&&[name containsString:@"-"])
                    name=[name stringByReplacingOccurrencesOfString:@"-" withString:@" "];
            }
        }
        if((read||mobileReader)&&op==MPChapters&&![ident hasPrefix:[key hasSuffix:@"/"]?key:[key stringByAppendingString:@"/"]]) continue;
        if(!name.length) continue;
        if(op==MPCatalog) {
            NSString *img=first(field(ctx,".//img/@data-src"),field(ctx,".//img/@src"));
            if(!img.length&&(read||livre)) img=first(field(ctx,"ancestor::*[.//img][1]//img/@data-src"),field(ctx,"ancestor::*[.//img][1]//img/@src"));
            if(mobileReader) img=first(field(ctx,".//img/@data-original"),img);
            [out addObject:series(sid,ident,name,mobileReader?readerAsset(img,url,sid):absolute(img,url),lang)];
        } else {
            NSString *label=first(field(ctx,".//p[1]"),name);
            NSRange r=[label rangeOfString:@"(ch(apter)?\\.?|episode|capítulo)\\s*[0-9]+([.,][0-9]+)?" options:NSRegularExpressionSearch|NSCaseInsensitiveSearch];
            NSString *num=number(r.location==NSNotFound?label:[label substringWithRange:r]);
            [out addObject:chapter(sid,key,ident,label,num,lang)];
        }
        [seen addObject:ident];
    }
    xmlXPathFreeObject(matches);
    if(!out.count) {
        if(op==MPImages) *error=-7;
        // These sites return HTTP 200 even when a notice replaces the list.
        if(mobileReader&&op==MPChapters&&field(ctx,
            "//*[contains(concat(' ',normalize-space(@class),' '),' detail-main ')]//*[contains(concat(' ',normalize-space(@class),' '),' detail-block-content ')]/@class").length)
            *error=-17;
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
    if([sid isEqual:@"cubari"]) {
        result=cubari(key,op,map([NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]),error);
    } else if([sid isEqual:@"atsumaru"]||[sid isEqual:@"mangaball"]) {
        result=stage18API(sid,url,op,key,lang,map([NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]),error);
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

// Probe fixed catalog endpoints only. No scripts, redirects derived from markup or provider registration.
NSDictionary *MPCandidateURLs(void) {
    return @{
        @"mangafox":@"https://fanfox.net/directory/",
        @"mangahere":@"https://www.mangahere.cc/directory/1.htm",
        @"mangapill":@"https://mangapill.com/",
        @"mangademon":@"https://demonicscans.org/advanced.php?list=1&status=all&orderby=VIEWS%20DESC",
        @"mangahub":@"https://mangahub.io/popular",
        @"mangafreak":@"https://ww3.mangafreak.me/Latest_Releases",
        @"mangakatana":@"https://mangakatana.com/manga/page/1",
        @"atsumaru":@"https://atsu.moe/api/home2/popular?offset=0&limit=10&mediums=Comic&timeframe=daily",
        @"mangaball":@"https://mangaball.net/api/v1/title/search-advanced?page=1&limit=24&adult_mode=no_18&sort_by=views&sort_order=desc"
    };
}
NSUInteger MPCatalogCount(NSData *data,BOOL jsonAPI) {
    if(!data.length||data.length>4*1024*1024) return 0;
    if(jsonAPI) {
        NSDictionary *root=map([NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]);
        NSDictionary *nested=map(root[@"data"]);
        NSArray *rows=array(root[@"items"])?:array(root[@"data"])?:array(nested[@"items"])?:array(nested[@"results"]);
        NSUInteger count=0;
        for(id row in rows) if(map(row)[@"title"]||map(row)[@"name"]||map(row)[@"id"]) count++;
        return count;
    }
    htmlDocPtr doc=htmlReadMemory(data.bytes,(int)data.length,NULL,"UTF-8",HTML_PARSE_NONET|HTML_PARSE_NOERROR|HTML_PARSE_NOWARNING);
    if(!doc) return 0;
    xmlXPathContextPtr ctx=xmlXPathNewContext(doc);
    NSUInteger count=ctx?[field(ctx,"count(//a[contains(translate(@href,'MANGA','manga'),'/manga/') or starts-with(@href,'Manga/')])") integerValue]:0;
    if(ctx) xmlXPathFreeContext(ctx);
    xmlFreeDoc(doc);
    return count;
}

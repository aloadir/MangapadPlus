#import "MPSources.h"

static NSString *encode(NSString *s) {
    return [s stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet alphanumericCharacterSet]];
}
static BOOL token(NSString *s) {
    NSCharacterSet *safe=[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"];
    return s.length && [s rangeOfCharacterFromSet:safe.invertedSet].location==NSNotFound;
}

NSString *MPCubariKey(NSString *url) {
    NSURL *link=[NSURL URLWithString:[url stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]];
    NSArray *a=link.pathComponents;
    if(![link.scheme isEqual:@"https"]||![link.host.lowercaseString isEqual:@"cubari.moe"]||
       link.user||link.password||link.port||a.count<4||![a[1] isEqual:@"read"]||
       ![@[@"gist",@"catbox"] containsObject:a[2]]||!token(a[3])||[a[3] length]>256) return nil;
    return [NSString stringWithFormat:@"%@/%@",a[2],a[3]];
}
NSString *MPRoute(NSString *source, NSString *home, MPOperation op, NSString *value,
                  NSString *order, NSUInteger page, NSString *language) {
    if(page<1 || page>10000 || op<0 || op>MPImages) return nil;
    BOOL search=value.length>0, latest=[order isEqual:@"latest"];
    NSString *q=encode(value?:@""), *lang=encode(language?:@"en");
    unsigned long p=page;
    if([source isEqual:@"mangakatana"]) {
        if(op==MPCatalog) {
            if(search&&p==1) return [NSString stringWithFormat:@"%@/?search=%@",home,q];
            if(search) return [NSString stringWithFormat:@"%@/page/%lu?search=%@",home,p,q];
            return [NSString stringWithFormat:@"%@%@/page/%lu",home,latest?@"":@"/manga",p];
        }
        NSArray *ids=[value componentsSeparatedByString:@"/chapter/"];
        if(ids.count!=(op==MPImages?2:1)) return nil;
        NSCharacterSet *invalid=[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet];
        for(NSString *part in ids)
            if(!part.length||[part rangeOfCharacterFromSet:invalid].location!=NSNotFound) return nil;
        return [home stringByAppendingString:value];
    }
    if([source isEqual:@"atsumaru"]) {
        if(op==MPCatalog) {
            if(search) return [NSString stringWithFormat:@"%@/collections/manga/documents/search?q=%@&query_by=title,englishTitle,otherNames,authors,acronyms&include_fields=id,title,posterMedium&page=%lu&per_page=24",home,q,p];
            return [NSString stringWithFormat:@"%@/api/home2/%@?offset=%lu&limit=24&mediums=Comic%@",home,latest?@"recentlyUpdated":@"popular",(p-1)*24,latest?@"":@"&timeframe=daily"];
        }
        if(op==MPImages) {
            NSArray *parts=[value componentsSeparatedByString:@"/"];
            if(parts.count!=2||!token(parts[0])||!token(parts[1])) return nil;
            return [NSString stringWithFormat:@"%@/api/read/chapter?mangaId=%@&chapterId=%@",home,parts[0],parts[1]];
        }
        if(!token(value)) return nil;
        return [NSString stringWithFormat:@"%@/api/manga/%@%@",home,op==MPDetails?@"page?id=":@"allChapters?mangaId=",q];
    }
    if([source isEqual:@"mangaball"]) {
        if(op==MPCatalog) {
            NSString *filter=search?[@"keyword=" stringByAppendingString:q]:[NSString stringWithFormat:@"sort_by=%@&sort_order=desc",latest?@"lastupdate":@"views"];
            return [NSString stringWithFormat:@"%@/api/v1/title/search-advanced?page=%lu&limit=24&adult_mode=no_18&chapterLanguage=%@&%@",home,p,lang,filter];
        }
        if(!token(value)) return nil;
        if(op==MPChapters) return [home stringByAppendingString:@"/api/v1/chapter/chapter-listing-by-title-id"];
        return [NSString stringWithFormat:@"%@/api/v1/%@%@",home,op==MPDetails?@"title/detail/":@"chapter-detail?chapter_id=",q];
    }
    BOOL freak=[source isEqual:@"mangafreak"], demon=[source isEqual:@"mangademon"], hub=[source isEqual:@"mangahub"];
    if(freak||demon||hub) {
        if(op==MPCatalog) {
            if(freak) {
                if(search) return p==1?[home stringByAppendingFormat:@"/Find?search=%@",q]:nil;
                if(!latest) return p==1?[home stringByAppendingString:@"/"]:nil;
                return p==1?[home stringByAppendingString:@"/Latest_Releases"]:[home stringByAppendingFormat:@"/Latest_Releases/%lu",p];
            }
            if(demon) {
                if(search) return p==1?[home stringByAppendingFormat:@"/search.php?manga=%@",q]:nil;
                return [home stringByAppendingFormat:latest?@"/lastupdates.php?list=%lu":@"/advanced.php?list=%lu&status=all&orderby=VIEWS%%20DESC",p];
            }
            NSString *path=search?@"/search":latest?@"/updates":@"/popular";
            if(p>1) path=[path stringByAppendingFormat:@"/page/%lu",p];
            if(search) path=[path stringByAppendingFormat:@"?q=%@",q];
            return [home stringByAppendingString:path];
        }
        // Store the escaped relative path, including a Manga Demon chapter query when present.
        if(![value hasPrefix:@"/"]||[value hasPrefix:@"//"]||[value containsString:@"#"]||value.length>1024) return nil;
        NSString *decoded=value.stringByRemovingPercentEncoding;
        if(!decoded||[decoded containsString:@".."]||[decoded containsString:@"\\"]||[decoded hasPrefix:@"//"]||
           [decoded rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound) return nil;
        if(op!=MPImages) {
            if(![value hasPrefix:freak?@"/Manga/":@"/manga/"]||[value containsString:@"?"]||value.length<=7) return nil;
        } else if(freak) {
            if(![value hasPrefix:@"/Read1_"]||[value containsString:@"?"]) return nil;
        } else if(hub) {
            if(![value hasPrefix:@"/chapter/"]||[value containsString:@"?"]) return nil;
        } else if(![value.lowercaseString containsString:@"chapter"]&&![value.lowercaseString hasPrefix:@"/read"]) return nil;
        return [home stringByAppendingString:value];
    }
    if([source isEqual:@"cubari"]) {
        NSString *slug=[value componentsSeparatedByString:@"#"].firstObject;
        NSString *valid=MPCubariKey([@"https://cubari.moe/read/" stringByAppendingString:slug?:@""]);
        if(![valid isEqual:slug]||op==MPCatalog) return nil;
        NSArray *a=[slug componentsSeparatedByString:@"/"];
        return [NSString stringWithFormat:@"%@/read/api/%@/series/%@/",home,a[0],a[1]];
    }
    BOOL pill=[source isEqual:@"mangapill"], livre=[source isEqual:@"mangalivre"], read=[source isEqual:@"mangaread"];
    if(pill||livre||read) {
        if(op==MPCatalog) {
            if(pill) {
                if(!search&&!latest) return p==1?[home stringByAppendingString:@"/"]:nil;
                if(!search&&latest) return [NSString stringWithFormat:@"%@/chapters?page=%lu",home,p];
                return [NSString stringWithFormat:@"%@/search?q=%@&page=%lu",home,q,p];
            }
            NSString *base=p==1?home:[home stringByAppendingFormat:@"/page/%lu",p];
            if(search) return [NSString stringWithFormat:@"%@/?s=%@%@",base,q,read?@"&post_type=wp-manga":@""];
            if(livre&&!latest) return p==1?[home stringByAppendingString:@"/manga/?ordem=popular"]:
                [NSString stringWithFormat:@"%@/manga/page/%lu/?ordem=popular",home,p];
            if(read) return [base stringByAppendingFormat:@"/?m_orderby=%@",latest?@"latest":@"views"];
            return [base stringByAppendingString:@"/"];
        }
        if(!value.length||[value containsString:@".."]||[value containsString:@"?"]||[value containsString:@"#"]) return nil;
        NSArray *parts=[value hasSuffix:@"/"]?[[value substringToIndex:value.length-1] pathComponents]:value.pathComponents;
        NSString *prefix=op!=MPImages?@"/manga/":pill?@"/chapters/":livre?@"/capitulo/":@"/manga/";
        if(![value hasPrefix:prefix]||parts.count!=((pill||(read&&op==MPImages))?4:3)) return nil;
        NSString *path=[home stringByAppendingString:value];
        return pill||[path hasSuffix:@"/"]?path:[path stringByAppendingString:@"/"];
    }
    if([source isEqual:@"brscans"]) {
        if(op==MPCatalog) return p==1?[home stringByAppendingString:search||latest?@"/mangas":@"/"]:nil;
        NSString *pattern=op==MPImages?@"^[0-9]+/chapter/[0-9]+$":@"^[0-9]+$";
        if(!value.length||[value rangeOfString:pattern options:NSRegularExpressionSearch].length!=value.length) return nil;
        return [home stringByAppendingFormat:@"/manga/%@",value];
    }
    BOOL weeb=[source isEqual:@"weebcentral"];
    if(!weeb&&![source isEqual:@"mangafox"]&&![source isEqual:@"mangahere"]) return nil;
    if(op==MPCatalog) {
        if(weeb) return [NSString stringWithFormat:@"%@/search/data?text=%@&limit=32&offset=%lu&display_mode=Full%%20Display&sort=%@",home,q,(p-1)*32,latest?@"Latest%20Updates":@"Popularity"];
        if(search) return [NSString stringWithFormat:@"%@/search?title=%@&stype=1&page=%lu",home,q,p];
        NSString *suffix=[source isEqual:@"mangahere"]?[NSString stringWithFormat:@"%lu.htm",p]:
            (p==1?@"":[NSString stringWithFormat:@"%lu.html",p]);
        return [NSString stringWithFormat:@"%@/directory/%@%@",home,suffix,latest?@"?latest":@""];
    }
    if([value containsString:@".."]||[value containsString:@"?"]||[value containsString:@"#"]) return nil;
    if(weeb) {
        if(op==MPImages) return [value hasPrefix:@"/chapters/"]?[NSString stringWithFormat:@"%@%@/images?is_prev=False&reading_style=long_strip",home,value]:nil;
        if(![value hasPrefix:@"/series/"]) return nil;
        NSString *ident=[value componentsSeparatedByString:@"/"][2];
        if(!token(ident)) return nil;
        return op==MPDetails?[home stringByAppendingString:value]:[NSString stringWithFormat:@"%@/series/%@/full-chapter-list",home,ident];
    }
    if(![value hasPrefix:@"/manga/"]) return nil;
    if(op!=MPImages) {
        NSString *address=[home stringByAppendingString:value];
        return [address hasSuffix:@"/"]?address:[address stringByAppendingString:@"/"];
    }
    NSString *mobile=[source isEqual:@"mangafox"]?@"https://m.fanfox.net":@"https://m.mangahere.cc";
    NSString *path=[value substringFromIndex:7];
    if([path hasSuffix:@".html"]) path=[path stringByDeletingLastPathComponent];
    return [NSString stringWithFormat:@"%@/roll_manga/%@/",mobile,[path stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]]];
}

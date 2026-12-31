#import "MPCore.h"

NSArray *MPAppLanguages(void) {
    return @[@"en",@"pt-br",@"es",@"it",@"pl",@"fr",@"de"];
}
NSArray *MPAppLanguageNames(void) {
    return @[@"English",@"Português (Brasil)",@"Español (Latinoamérica)",@"Italiano",@"Polski",@"Français",@"Deutsch"];
}
NSString *MPDetectLanguage(NSArray *preferred) {
    for(NSString *tag in preferred) {
        NSString *base=[[tag.lowercaseString componentsSeparatedByCharactersInSet:
            [NSCharacterSet characterSetWithCharactersInString:@"-_"]] firstObject];
        if([base isEqual:@"pt"]) return @"pt-br";
        if([MPAppLanguages() containsObject:base]) return base;
    }
    return @"en";
}

// Keep only the selected translation table resident on older devices.
NSDictionary *MPStrings(NSString *code) {
    static NSString *current;
    static NSDictionary *table;
    @synchronized([MPStore class]) {
        if([current isEqual:code]) return table;
        if(![MPAppLanguages() containsObject:code]||[code isEqual:@"en"]||[code isEqual:@"pt-br"]) return @{};
#ifdef MP_TEST
        NSString *dir=[NSProcessInfo processInfo].environment[@"MP_LOCALES"];
        NSString *path=[dir stringByAppendingPathComponent:[code stringByAppendingString:@".json"]];
#else
        NSString *path=[[NSBundle mainBundle] pathForResource:[@"ui-" stringByAppendingString:code] ofType:@"json"];
#endif
        NSData *data=path?[NSData dataWithContentsOfFile:path]:nil;
        id entries=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
        table=[entries isKindOfClass:NSDictionary.class]?entries:@{};
        current=[code copy];
        return table;
    }
}

NSString *MPTranslate(NSString *code,NSString *en,NSString *pt) {
    if([code isEqual:@"pt-br"]) return pt;
    if(!code||[code isEqual:@"en"]) return en;
    return MPStrings(code)[en]?:en;
}

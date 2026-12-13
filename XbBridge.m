#import "XbBridge.h"
#import <UIKit/UIKit.h>

@interface XbBridge ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *jsonCache;
@property (nonatomic, strong) NSTimer *wakeTimer;
@end

@implementation XbBridge

- (instancetype)init {
    if ((self = [super init])) {
        _jsonCache = [NSMutableDictionary dictionary];
    }
    return self;
}

#pragma mark - WKScriptMessageHandler

- (void)userContentController:(WKUserContentController *)userContentController
      didReceiveScriptMessage:(WKScriptMessage *)message {
    if (![message.body isKindOfClass:[NSDictionary class]]) return;
    NSDictionary *body = (NSDictionary *)message.body;
    NSString *kind = [body[@"kind"] isKindOfClass:[NSString class]] ? body[@"kind"] : @"";
    NSString *msgId = [body[@"id"] isKindOfClass:[NSString class]] ? body[@"id"] : nil;

    if ([kind isEqualToString:@"sendMessage"]) {
        NSDictionary *msg = [body[@"msg"] isKindOfClass:[NSDictionary class]] ? body[@"msg"] : @{};
        __weak typeof(self) weakSelf = self;
        [self handleMessage:msg sendResponse:^(NSDictionary *reply) {
            [weakSelf resolveId:msgId withReply:(reply ?: @{@"ok": @NO})];
        }];
    }
}

#pragma mark - Message router (mirrors bg.js)

- (void)handleMessage:(NSDictionary *)msg sendResponse:(void (^)(NSDictionary *))reply {
    NSString *type = [msg[@"type"] isKindOfClass:[NSString class]] ? msg[@"type"] : @"";

    if ([type isEqualToString:@"xb:boot"]) {
        reply(@{ @"ok": @YES, @"homes": @[], @"questions": @{},
                 @"emojis": [NSNull null], @"deferred": @YES });
        return;
    }

    if ([type isEqualToString:@"xb:pack"]) {
        id d3 = [self jsonObject:@"d3.json"];
        if ([d3 isKindOfClass:[NSDictionary class]]) reply(@{ @"ok": @YES, @"emojis": d3 });
        else reply(@{ @"ok": @NO, @"error": @"emojis-not-found" });
        return;
    }

    if ([type isEqualToString:@"xb:catalog"]) {
        id d2 = [self jsonObject:@"d2.json"];
        NSArray *homes = [self homesLight];
        id questions = ([d2 isKindOfClass:[NSDictionary class]]) ? d2 : @{};
        reply(@{ @"ok": @YES, @"homes": homes, @"questions": questions });
        return;
    }

    if ([type isEqualToString:@"xb:home"]) {
        NSDictionary *home = [self homeFullByName:msg[@"name"]];
        if (home) reply(@{ @"ok": @YES, @"home": home });
        else reply(@{ @"ok": @NO, @"error": @"home-not-found" });
        return;
    }

    if ([type isEqualToString:@"xb:prefetch"]) {
        [self jsonObject:@"d1.json"];
        [self jsonObject:@"d2.json"];
        [self jsonObject:@"d3.json"];
        reply(@{ @"ok": @YES });
        return;
    }

    if ([type isEqualToString:@"xb-clipboard-write"]) {
        NSString *text = [msg[@"text"] isKindOfClass:[NSString class]] ? msg[@"text"] : @"";
        dispatch_async(dispatch_get_main_queue(), ^{
            [UIPasteboard generalPasteboard].string = text;
            reply(@{ @"ok": @YES });
        });
        return;
    }

    if ([type isEqualToString:@"xbAgSchedule"]) {
        double when = [msg[@"when"] respondsToSelector:@selector(doubleValue)] ? [msg[@"when"] doubleValue] : 0;
        double nowMs = [[NSDate date] timeIntervalSince1970] * 1000.0;
        double seconds = (when > nowMs + 300.0) ? ((when - nowMs) / 1000.0) : 0.8;
        [self scheduleWakeAfter:seconds];
        reply(@{ @"ok": @YES });
        return;
    }

    if ([type isEqualToString:@"xbAgClear"]) {
        [self cancelWake];
        reply(@{ @"ok": @YES });
        return;
    }

    if ([type isEqualToString:@"xb:injectMain"]) {
        [self injectApp];
        reply(@{ @"ok": @YES });
        return;
    }

    if ([type isEqualToString:@"xb:input"]) {
        [self handleInput:msg reply:reply];
        return;
    }

    reply(@{ @"ok": @NO, @"error": @"unsupported" });
}

#pragma mark - Data packs

- (NSString *)resourcePath:(NSString *)filename {
    NSBundle *b = [NSBundle mainBundle];
    NSString *p = [b pathForResource:[filename stringByDeletingPathExtension]
                              ofType:[filename pathExtension]];
    if (p) return p;
    NSString *alt = [[b resourcePath] stringByAppendingPathComponent:
                     [@"Resources" stringByAppendingPathComponent:filename]];
    if ([[NSFileManager defaultManager] fileExistsAtPath:alt]) return alt;
    return nil;
}

- (NSString *)bundledText:(NSString *)filename {
    NSString *p = [self resourcePath:filename];
    if (!p) return nil;
    return [NSString stringWithContentsOfFile:p encoding:NSUTF8StringEncoding error:NULL];
}

- (id)jsonObject:(NSString *)filename {
    NSString *key = [filename lowercaseString];
    id cached = self.jsonCache[key];
    if (cached) return cached;
    NSString *p = [self resourcePath:filename];
    if (!p) return nil;
    NSData *data = [NSData dataWithContentsOfFile:p];
    if (!data) return nil;
    NSError *err = nil;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:&err];
    if (!obj || err) return nil;
    self.jsonCache[key] = obj;
    return obj;
}

- (NSArray *)homesLight {
    id d1 = [self jsonObject:@"d1.json"];
    if (![d1 isKindOfClass:[NSArray class]]) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (id h in (NSArray *)d1) {
        if (![h isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *hh = (NSDictionary *)h;
        NSString *name = [hh[@"name"] isKindOfClass:[NSString class]] ? hh[@"name"] : @"";
        NSString *bson = [hh[@"bson_data"] isKindOfClass:[NSString class]] ? hh[@"bson_data"] : @"";
        NSString *img = [hh[@"img"] isKindOfClass:[NSString class]] ? hh[@"img"] : @"";
        [out addObject:@{
            @"name": name,
            @"bundled": @YES,
            @"hasBson": @(bson.length > 0),
            @"hasImg": @(img.length > 0),
            @"img": @""
        }];
    }
    return out;
}

- (NSDictionary *)homeFullByName:(id)nameObj {
    if (![nameObj isKindOfClass:[NSString class]]) return nil;
    NSString *key = [(NSString *)nameObj stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (key.length == 0) return nil;
    id d1 = [self jsonObject:@"d1.json"];
    if (![d1 isKindOfClass:[NSArray class]]) return nil;
    for (id h in (NSArray *)d1) {
        if (![h isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *hh = (NSDictionary *)h;
        if ([hh[@"name"] isKindOfClass:[NSString class]] && [hh[@"name"] isEqualToString:key]) {
            NSString *img = [hh[@"img"] isKindOfClass:[NSString class]] ? hh[@"img"] : @"";
            NSString *bson = [hh[@"bson_data"] isKindOfClass:[NSString class]] ? hh[@"bson_data"] : @"";
            return @{ @"name": hh[@"name"], @"img": img, @"bson_data": bson, @"bundled": @YES };
        }
    }
    return nil;
}

#pragma mark - Input (best-effort; iOS has no CDP)

- (void)handleInput:(NSDictionary *)msg reply:(void (^)(NSDictionary *))reply {
    NSString *op = [msg[@"op"] isKindOfClass:[NSString class]] ? msg[@"op"] : @"";
    if ([op isEqualToString:@"click"]) {
        double x = [msg[@"x"] respondsToSelector:@selector(doubleValue)] ? [msg[@"x"] doubleValue] : 0;
        double y = [msg[@"y"] respondsToSelector:@selector(doubleValue)] ? [msg[@"y"] doubleValue] : 0;
        NSString *js = [NSString stringWithFormat:
            @"(function(){try{var el=document.elementFromPoint(%f,%f);if(!el)return false;"
             "var o={bubbles:true,cancelable:true,clientX:%f,clientY:%f,view:window};"
             "['mousedown','mouseup','click'].forEach(function(t){try{el.dispatchEvent(new MouseEvent(t,o));}catch(e){}});"
             "return true;}catch(e){return false;}})()", x, y, x, y];
        [self evaluate:js completion:^(id result, NSError *error) {
            reply(@{ @"ok": @YES, @"via": @"js" });
        }];
        return;
    }
    if ([op isEqualToString:@"attach"] || [op isEqualToString:@"detach"]) {
        reply(@{ @"ok": @YES, @"via": @"none" });
        return;
    }
    reply(@{ @"ok": @NO, @"error": @"unsupported-op" });
}

#pragma mark - App injection

- (void)injectApp {
    static BOOL injected = NO;
    if (injected) return;
    injected = YES;
    NSString *src = [self bundledText:@"app.js"];
    if (!src) { injected = NO; return; }
    [self evaluate:src completion:nil];
}

#pragma mark - Alarms

- (void)scheduleWakeAfter:(NSTimeInterval)seconds {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.wakeTimer invalidate];
        self.wakeTimer = [NSTimer scheduledTimerWithTimeInterval:MAX(0.05, seconds)
                                                          repeats:NO
                                                            block:^(NSTimer *timer) {
            [self pushEvent:@{ @"type": @"xbAgWake" }];
        }];
    });
}

- (void)cancelWake {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.wakeTimer invalidate];
        self.wakeTimer = nil;
    });
}

#pragma mark - JS plumbing

- (void)evaluate:(NSString *)js completion:(void (^)(id _Nullable, NSError * _Nullable))completion {
    if (!self.webView || !js) {
        if (completion) completion(nil, nil);
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.webView evaluateJavaScript:js completionHandler:completion];
    });
}

- (NSString *)jsStringLiteral:(NSString *)s {
    NSData *d = [NSJSONSerialization dataWithJSONObject:(s ?: @"") options:0 error:NULL];
    if (!d) return @"\"\"";
    return [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
}

- (void)resolveId:(NSString *)msgId withReply:(NSDictionary *)reply {
    if (!msgId || !self.webView) return;
    NSData *rd = [NSJSONSerialization dataWithJSONObject:reply options:0 error:NULL];
    if (!rd) return;
    NSString *replyJson = [[NSString alloc] initWithData:rd encoding:NSUTF8StringEncoding];
    NSString *lit = [self jsStringLiteral:replyJson];
    NSString *js = [NSString stringWithFormat:@"window.__xbBridgeResolve(%@, JSON.parse(%@));",
                    [self jsStringLiteral:msgId], lit];
    [self evaluate:js completion:nil];
}

- (void)pushEvent:(NSDictionary *)event {
    if (!self.webView) return;
    NSData *d = [NSJSONSerialization dataWithJSONObject:event options:0 error:NULL];
    if (!d) return;
    NSString *json = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
    NSString *lit = [self jsStringLiteral:json];
    NSString *js = [NSString stringWithFormat:@"window.__xbBridgeDispatch(JSON.parse(%@));", lit];
    [self evaluate:js completion:nil];
}

@end

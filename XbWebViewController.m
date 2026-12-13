#import "XbWebViewController.h"
#import "XbBridge.h"

// The MSP2 web client entry point. Matches the extension's host permission:
//   https://*.moviestarplanet2.com/*
static NSString * const kHomeURL = @"https://www.moviestarplanet2.com/";

// Desktop user agent so MSP2 serves the full web client (where the extension
// works) instead of a mobile/"get the app" page.
static NSString * const kDesktopUserAgent =
    @"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
    @"AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Safari/605.1.15";

@implementation XbWebViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    self.title = @"6x0k Space";

    WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
    WKUserContentController *ucc = [[WKUserContentController alloc] init];

    self.bridge = [[XbBridge alloc] init];

    // Injection order matters: the chrome shim must exist before seed/stub/boot,
    // and app.js is the heavy main tool (matches the extension's content scripts).
    NSArray *scriptNames = @[@"bridge.js", @"seed.js", @"stub.js", @"boot.js", @"app.js"];
    for (NSString *name in scriptNames) {
        NSString *src = [self bundledText:name];
        if (!src) continue;
        WKUserScript *us = [[WKUserScript alloc] initWithSource:src
                                                  injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                               forMainFrameOnly:NO];
        [ucc addUserScript:us];
    }

    [ucc addScriptMessageHandler:self.bridge name:@"xbBridge"];
    config.userContentController = ucc;
    config.allowsInlineMediaPlayback = YES;
    if (@available(iOS 10.0, *)) {
        config.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
    }

    self.webView = [[WKWebView alloc] initWithFrame:self.view.bounds configuration:config];
    self.webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.webView.navigationDelegate = self;
    self.webView.UIDelegate = self;
    self.webView.customUserAgent = kDesktopUserAgent;
    self.webView.allowsBackForwardNavigationGestures = YES;
    self.webView.scrollView.minimumZoomScale = 1.0;
    self.webView.scrollView.maximumZoomScale = 4.0;
    self.webView.opaque = NO;
    self.webView.backgroundColor = [UIColor blackColor];

    self.bridge.webView = self.webView;

    [self.view addSubview:self.webView];

    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
                                                      target:self
                                                      action:@selector(reloadPressed)];

    [self.webView loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:kHomeURL]]];
}

- (void)reloadPressed {
    if (self.webView.URL) {
        [self.webView reload];
    } else {
        [self.webView loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:kHomeURL]]];
    }
}

- (NSString *)bundledText:(NSString *)filename {
    NSBundle *b = [NSBundle mainBundle];
    NSString *p = [b pathForResource:[filename stringByDeletingPathExtension]
                              ofType:[filename pathExtension]];
    if (p) {
        return [NSString stringWithContentsOfFile:p encoding:NSUTF8StringEncoding error:NULL];
    }
    // Fallback: Resources may have been staged into a Resources/ subfolder.
    NSString *alt = [[b resourcePath] stringByAppendingPathComponent:
                     [@"Resources" stringByAppendingPathComponent:filename]];
    if ([[NSFileManager defaultManager] fileExistsAtPath:alt]) {
        return [NSString stringWithContentsOfFile:alt encoding:NSUTF8StringEncoding error:NULL];
    }
    return nil;
}

#pragma mark - WKNavigationDelegate

- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction
                                                       decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    // Open everything inside the webview (no external browser).
    decisionHandler(WKNavigationActionPolicyAllow);
}

#pragma mark - WKUIDelegate

- (WKWebView *)webView:(WKWebView *)webView
createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration
   forNavigationAction:(WKNavigationAction *)navigationAction
        windowFeatures:(WKWindowFeatures *)windowFeatures {
    if (navigationAction.targetFrame == nil || !navigationAction.targetFrame.isMainFrame) {
        [webView loadRequest:navigationAction.request];
    }
    return nil;
}

- (void)webView:(WKWebView *)webView
runJavaScriptAlertPanelWithMessage:(NSString *)message
initiatedByFrame:(WKFrameInfo *)frame
completionHandler:(void (^)(void))completionHandler {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:nil message:message
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault
                                         handler:^(UIAlertAction *a) { completionHandler(); }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)webView:(WKWebView *)webView
runJavaScriptConfirmPanelWithMessage:(NSString *)message
initiatedByFrame:(WKFrameInfo *)frame
completionHandler:(void (^)(BOOL))completionHandler {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:nil message:message
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel
                                         handler:^(UIAlertAction *a) { completionHandler(NO); }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault
                                         handler:^(UIAlertAction *a) { completionHandler(YES); }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)webView:(WKWebView *)webView
runJavaScriptTextInputPanelWithPrompt:(NSString *)prompt
    defaultText:(NSString *)defaultText
initiatedByFrame:(WKFrameInfo *)frame
completionHandler:(void (^)(NSString *))completionHandler {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:nil message:prompt
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = defaultText; }];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel
                                         handler:^(UIAlertAction *a) { completionHandler(nil); }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault
                                         handler:^(UIAlertAction *a) {
        completionHandler(ac.textFields.firstObject.text ?: @"");
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

@end

#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

@class XbBridge;

@interface XbWebViewController : UIViewController <WKNavigationDelegate, WKUIDelegate>

@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) XbBridge *bridge;

@end

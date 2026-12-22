#import "STWelcome.h"
#import "GGConfig.h"
#import "GGSettings.h"
#import <QuartzCore/QuartzCore.h>

static BOOL STWelcomeShowing;
@interface STWelcome : UIViewController
@property(nonatomic, strong) CAGradientLayer *gradient;
@property(nonatomic, strong) NSArray<CAShapeLayer *> *circles;
@property(nonatomic, copy) void (^finished)(void);
@end
@implementation STWelcome
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor=[UIColor colorWithRed:0.02 green:0.08 blue:0.20 alpha:1];
    if (@available(iOS 13.0,*)) self.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    self.gradient=[CAGradientLayer layer];
    self.gradient.colors=@[(id)[UIColor colorWithRed:0.04 green:0.21 blue:0.48 alpha:1].CGColor,(id)[UIColor colorWithRed:0.015 green:0.045 blue:0.12 alpha:1].CGColor];
    self.gradient.startPoint=CGPointZero; self.gradient.endPoint=CGPointMake(1,1); [self.view.layer addSublayer:self.gradient];
    NSMutableArray *circles=[NSMutableArray array];
    for (NSUInteger i=0;i<5;++i) { CAShapeLayer *circle=[CAShapeLayer layer]; circle.fillColor=[UIColor colorWithRed:0.17 green:0.53 blue:1 alpha:i%2 ? 0.14 : 0.08].CGColor; circle.strokeColor=[UIColor colorWithRed:0.5 green:0.8 blue:1 alpha:0.10].CGColor; circle.lineWidth=1; [self.view.layer addSublayer:circle]; [circles addObject:circle]; }
    self.circles=circles;
    UILabel *brand=[UILabel new]; brand.text=@"STARTOK"; brand.textColor=[UIColor colorWithRed:0.7 green:0.85 blue:1 alpha:1]; brand.font=[UIFont systemFontOfSize:13 weight:UIFontWeightBold]; brand.textAlignment=NSTextAlignmentCenter; brand.translatesAutoresizingMaskIntoConstraints=NO; [self.view addSubview:brand];
    UIImageView *star=[UIImageView new]; star.translatesAutoresizingMaskIntoConstraints=NO; star.contentMode=UIViewContentModeScaleAspectFit;
    if (@available(iOS 13.0,*)) star.image=[UIImage systemImageNamed:@"sparkles"];
    star.tintColor=[UIColor colorWithRed:0.66 green:0.86 blue:1 alpha:1]; [self.view addSubview:star];
    UILabel *title=[UILabel new]; title.text=@"Добро пожаловать\nв Startok"; title.numberOfLines=0; title.font=[UIFont systemFontOfSize:34 weight:UIFontWeightBold]; title.textColor=UIColor.whiteColor;
    UILabel *detail=[UILabel new]; detail.text=@"Ваш стиль. Ваше пространство.\nНастройте оформление и приватность под себя."; detail.numberOfLines=0; detail.font=[UIFont systemFontOfSize:16]; detail.textColor=[UIColor colorWithRed:0.65 green:0.75 blue:0.88 alpha:1];
    UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem]; [button setTitle:@"Продолжить  →" forState:UIControlStateNormal]; [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal]; button.titleLabel.font=[UIFont systemFontOfSize:18 weight:UIFontWeightSemibold]; button.backgroundColor=[UIColor colorWithRed:0.12 green:0.44 blue:1 alpha:1]; button.layer.cornerRadius=20; [button.heightAnchor constraintEqualToConstant:58].active=YES; [button addTarget:self action:@selector(continueTapped) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *stack=[[UIStackView alloc] initWithArrangedSubviews:@[title,detail,button]]; stack.axis=UILayoutConstraintAxisVertical; stack.spacing=20; stack.translatesAutoresizingMaskIntoConstraints=NO; [self.view addSubview:stack];
    UILayoutGuide *safe=self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[[brand.topAnchor constraintEqualToAnchor:safe.topAnchor constant:24],[brand.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],[star.widthAnchor constraintEqualToConstant:112],[star.heightAnchor constraintEqualToConstant:112],[star.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],[star.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor constant:-110],[stack.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:28],[stack.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-28],[stack.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-26]]];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews]; [CATransaction begin]; [CATransaction setDisableActions:YES]; self.gradient.frame=self.view.bounds;
    CGFloat w=self.view.bounds.size.width,h=self.view.bounds.size.height;
    const CGFloat x[]={-0.18,0.64,0.2,0.8,-0.2}, y[]={0.04,0.18,0.34,0.57,0.72}, sizes[]={0.9,0.65,0.48,0.52,0.72};
    for (NSUInteger i=0;i<self.circles.count;++i) self.circles[i].path=[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x[i]*w,y[i]*h,sizes[i]*w,sizes[i]*w)].CGPath;
    [CATransaction commit];
}
- (void)viewDidDisappear:(BOOL)animated { [super viewDidDisappear:animated]; STWelcomeShowing=NO; }
- (void)continueTapped { GGSetPreference(@"welcomeVersion",@10); void (^finished)(void)=self.finished; self.finished=nil; [self dismissViewControllerAnimated:YES completion:finished]; }
- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }
@end
void STPresentWelcome(UIViewController *presenter, BOOL force) {
    if (STWelcomeShowing || !NSThread.isMainThread || !presenter.view.window || presenter.presentedViewController || UIApplication.sharedApplication.applicationState!=UIApplicationStateActive || (!force && GGInteger(@"welcomeVersion",0)>=10)) return;
    for (UIViewController *owner=presenter; owner; owner=owner.parentViewController) if (owner.isBeingDismissed || owner.presentedViewController) return;
    STWelcomeShowing=YES;
    STWelcome *welcome=[STWelcome new]; welcome.modalPresentationStyle=UIModalPresentationFullScreen;
    __weak UIViewController *weakPresenter=presenter;
    welcome.finished=^{ UIViewController *owner=weakPresenter; if (owner.view.window && !owner.presentedViewController) GGPresentSettings(owner); };
    [presenter presentViewController:welcome animated:YES completion:nil];
}

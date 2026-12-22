#import "STComments.h"
#import "GGConfig.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

// Exact class names observed in the supplied 34.1.0 Mach-O class-name sections.
static NSArray<NSString *> *STCommentControllers(void) { return @[@"TTKCommentPanelViewController",@"TTNCommentListViewController",@"TikTokCommentInputViewController"]; }
static char STCommentSnapshot, STCommentBackground, STCopyGestureKey, STCommentInteraction, STCommentHandle;
@interface STCommentPlate : UIView
@property(nonatomic,strong) UIView *inside;
@end
@implementation STCommentPlate
- (instancetype)init { self=[super init]; if(self) { _inside=[UIView new]; _inside.backgroundColor=[UIColor colorWithRed:0.065 green:0.13 blue:0.19 alpha:1]; _inside.layer.cornerRadius=16; [self addSubview:_inside]; self.userInteractionEnabled=NO; } return self; }
- (void)layoutSubviews { [super layoutSubviews]; self.inside.frame=CGRectInset(self.bounds,10,3); }
@end
@interface STComments () <UIGestureRecognizerDelegate>
@end
@implementation STComments
+ (instancetype)shared { static STComments *value; static dispatch_once_t once; dispatch_once(&once,^{value=[STComments new];}); return value; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other { return YES; }
- (void)copyText:(UITapGestureRecognizer *)gesture {
    if (gesture.state!=UIGestureRecognizerStateRecognized || !GGFlag(@"commentCopyGesture",NO) || ![gesture.view isKindOfClass:UILabel.class]) return;
    UILabel *label=(UILabel *)gesture.view; if (!label.text.length) return;
    UIPasteboard.generalPasteboard.string=label.text;
    UILabel *toast=[[UILabel alloc] initWithFrame:CGRectMake(28,MAX(20,label.window.bounds.size.height-label.window.safeAreaInsets.bottom-110),MAX(0,label.window.bounds.size.width-56),44)];
    toast.text=@"Текст скопирован"; toast.textAlignment=NSTextAlignmentCenter; toast.textColor=UIColor.whiteColor; toast.backgroundColor=[UIColor colorWithRed:0.12 green:0.31 blue:0.48 alpha:1]; toast.layer.cornerRadius=18; toast.clipsToBounds=YES; toast.userInteractionEnabled=NO; [label.window addSubview:toast];
    [UIView animateWithDuration:0.2 delay:1.2 options:0 animations:^{toast.alpha=0;} completion:^(BOOL done){[toast removeFromSuperview];}];
}
- (void)applyToController:(UIViewController *)controller {
    BOOL known=NO;
    for (NSString *name in STCommentControllers()) { Class cls=NSClassFromString(name); if(cls && [controller isKindOfClass:cls]) known=YES; }
    if(!known || !controller.isViewLoaded) return;
    BOOL enabled=GGEnabled() && GGFlag(@"commentTheme",YES);
    UIView *root=controller.view;
    NSMutableArray *stack=[NSMutableArray arrayWithObject:root]; NSUInteger budget=1200;
    while(stack.count && budget--) {
        UIView *view=stack.lastObject; [stack removeLastObject];
        if([view isKindOfClass:STCommentPlate.class] || [view.accessibilityIdentifier hasPrefix:@"Startok."]) continue;
        NSDictionary *saved=objc_getAssociatedObject(view,&STCommentSnapshot);
        if(enabled && !saved) { saved=@{@"background":view.backgroundColor ?: NSNull.null,@"radius":@(view.layer.cornerRadius),@"tint":view.tintColor ?: NSNull.null}; objc_setAssociatedObject(view,&STCommentSnapshot,saved,OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        if(enabled) {
            CGFloat red=0,green=0,blue=0,alpha=0;
            BOOL light=[view.backgroundColor getRed:&red green:&green blue:&blue alpha:&alpha] && red>0.65 && green>0.65 && blue>0.65 && alpha>0.05;
            if(view==root) {view.backgroundColor=[UIColor colorWithRed:0.035 green:0.085 blue:0.13 alpha:1]; view.layer.cornerRadius=24;}
            else if(light) view.backgroundColor=UIColor.clearColor;
        } else if(saved) {view.backgroundColor=saved[@"background"]==NSNull.null ? nil:saved[@"background"]; view.layer.cornerRadius=[saved[@"radius"] doubleValue]; view.tintColor=saved[@"tint"]==NSNull.null ? nil:saved[@"tint"]; objc_setAssociatedObject(view,&STCommentSnapshot,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
        if([view isKindOfClass:UITableViewCell.class]) {
            UITableViewCell *cell=(UITableViewCell *)view;
            id old=objc_getAssociatedObject(cell,&STCommentBackground);
            if(enabled && !old) {objc_setAssociatedObject(cell,&STCommentBackground,cell.backgroundView ?: NSNull.null,OBJC_ASSOCIATION_RETAIN_NONATOMIC); cell.backgroundView=[STCommentPlate new];}
            else if(!enabled && old) {cell.backgroundView=old==NSNull.null ? nil:old; objc_setAssociatedObject(cell,&STCommentBackground,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
        }
        if([view isKindOfClass:UILabel.class] || [view isKindOfClass:UITextView.class] || [view isKindOfClass:UITextField.class]) {
            UIColor *original=objc_getAssociatedObject(view,@selector(copyText:));
            UIColor *color=[view isKindOfClass:UILabel.class] ? ((UILabel *)view).textColor:[view isKindOfClass:UITextView.class] ? ((UITextView *)view).textColor:((UITextField *)view).textColor;
            if(enabled && !original) {original=color ?: UIColor.blackColor; objc_setAssociatedObject(view,@selector(copyText:),original,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
            UIColor *target=enabled ? UIColor.whiteColor:original;
            if(target) {if([view isKindOfClass:UILabel.class]) ((UILabel *)view).textColor=target; else if([view isKindOfClass:UITextView.class]) ((UITextView *)view).textColor=target; else ((UITextField *)view).textColor=target;}
            if(!enabled) objc_setAssociatedObject(view,@selector(copyText:),nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if([view isKindOfClass:UITextView.class] || [view isKindOfClass:UITextField.class]) {
            if(enabled) {view.backgroundColor=[UIColor colorWithRed:0.09 green:0.18 blue:0.26 alpha:1]; view.layer.cornerRadius=18; view.tintColor=GGAccent();}
        }
        if([view isKindOfClass:UILabel.class]) {
            UILabel *label=(UILabel *)view;
            UIGestureRecognizer *gesture=objc_getAssociatedObject(label,&STCopyGestureKey);
            BOOL copy=GGFlag(@"commentCopyGesture",NO) && label.text.length>=8;
            if(copy && !gesture) {
                objc_setAssociatedObject(label,&STCommentInteraction,@(label.userInteractionEnabled),OBJC_ASSOCIATION_RETAIN_NONATOMIC); label.userInteractionEnabled=YES;
                UITapGestureRecognizer *tap=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(copyText:)]; tap.numberOfTouchesRequired=2; tap.cancelsTouchesInView=NO; tap.delegate=self; [label addGestureRecognizer:tap]; objc_setAssociatedObject(label,&STCopyGestureKey,tap,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            } else if(!copy && gesture) { [label removeGestureRecognizer:gesture]; label.userInteractionEnabled=[objc_getAssociatedObject(label,&STCommentInteraction) boolValue]; objc_setAssociatedObject(label,&STCopyGestureKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        }
        if(stack.count+view.subviews.count<1200) [stack addObjectsFromArray:view.subviews];
    }
    UIView *handle=objc_getAssociatedObject(root,&STCommentHandle);
    if(enabled) {
        if(!handle) {handle=[UIView new]; handle.userInteractionEnabled=NO; handle.accessibilityIdentifier=@"Startok.comment.handle"; handle.backgroundColor=[UIColor colorWithWhite:1 alpha:0.25]; handle.layer.cornerRadius=2; [root addSubview:handle]; objc_setAssociatedObject(root,&STCommentHandle,handle,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
        handle.frame=CGRectMake((root.bounds.size.width-34)/2,6,34,4);
    } else {[handle removeFromSuperview]; objc_setAssociatedObject(root,&STCommentHandle,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
}
@end

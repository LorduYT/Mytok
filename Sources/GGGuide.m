#import "GGGuide.h"
#import "GGConfig.h"
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

@interface GGGuide () <UITextFieldDelegate>
@property(nonatomic, strong) NSArray<NSDictionary *> *catalog;
@property(nonatomic, strong) UITextView *answer;
@property(nonatomic, strong) UITextField *question;
@property(nonatomic, strong) AVSpeechSynthesizer *speech;
@end

@implementation GGGuide
- (instancetype)initWithCatalog:(NSArray<NSDictionary *> *)catalog {
    self = [super init]; if (self) self.catalog = catalog; return self;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = @"Помощник Startok";
    self.view.backgroundColor = [UIColor colorWithRed:0.14 green:0.22 blue:0.28 alpha:1];
    self.speech = [AVSpeechSynthesizer new];
    self.answer = [UITextView new]; self.answer.editable = NO;
    self.answer.backgroundColor = [UIColor colorWithRed:0.07 green:0.12 blue:0.16 alpha:1];
    self.answer.textColor = UIColor.whiteColor; self.answer.font = [UIFont systemFontOfSize:17];
    self.answer.layer.cornerRadius = 18;
    self.answer.textContainerInset = UIEdgeInsetsMake(20, 16, 20, 16);
    self.answer.text = @"Привет, бро. Я офлайн-помощник по функциям Startok.\n\nНапиши название функции: призрак, аватар, скачивание, прочтение, синхронизация. Я покажу, что реализовано и что пока недоступно.\n\nЭто справочник с поиском, не облачная языковая модель. Сообщения и данные аккаунта никуда не отправляются.";
    self.question = [UITextField new]; self.question.placeholder = @"О какой функции рассказать?";
    self.question.borderStyle = UITextBorderStyleRoundedRect; self.question.backgroundColor = UIColor.whiteColor;
    self.question.textColor = UIColor.blackColor; self.question.delegate = self; self.question.returnKeyType = UIReturnKeySearch;
    UIButton *send = [UIButton buttonWithType:UIButtonTypeSystem]; [send setTitle:@"Рассказать" forState:UIControlStateNormal];
    [send setTitleColor:GGAccent() forState:UIControlStateNormal]; [send addTarget:self action:@selector(ask) forControlEvents:UIControlEventTouchUpInside];
    UIButton *voice = [UIButton buttonWithType:UIButtonTypeSystem]; [voice setTitle:@"Прочитать вслух" forState:UIControlStateNormal];
    [voice setTitleColor:GGAccent() forState:UIControlStateNormal]; [voice addTarget:self action:@selector(speak) forControlEvents:UIControlEventTouchUpInside];
    NSArray *views = @[self.question, send, self.answer, voice];
    for (UIView *view in views) { view.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:view]; }
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.question.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12], [self.question.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16], [self.question.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16], [self.question.heightAnchor constraintEqualToConstant:48],
        [send.topAnchor constraintEqualToAnchor:self.question.bottomAnchor constant:4], [send.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor], [send.heightAnchor constraintEqualToConstant:40],
        [self.answer.topAnchor constraintEqualToAnchor:send.bottomAnchor constant:8], [self.answer.leadingAnchor constraintEqualToAnchor:self.question.leadingAnchor], [self.answer.trailingAnchor constraintEqualToAnchor:self.question.trailingAnchor],
        [voice.topAnchor constraintEqualToAnchor:self.answer.bottomAnchor constant:8], [voice.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor], [voice.heightAnchor constraintEqualToConstant:44], [voice.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-12]
    ]];
}
- (BOOL)textFieldShouldReturn:(UITextField *)textField { [self ask]; return YES; }
- (void)ask {
    [self.question resignFirstResponder];
    NSString *query = [self.question.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!query.length || query.length > 200) return;
    NSArray *tokens = [query.lowercaseString componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSMutableArray *answers = [NSMutableArray array];
    for (NSDictionary *row in self.catalog) {
        NSString *text = [NSString stringWithFormat:@"%@ %@", row[@"title"], row[@"detail"]]; BOOL match = NO;
        for (NSString *token in tokens) if (token.length >= 3 && [text rangeOfString:token options:NSCaseInsensitiveSearch].location != NSNotFound) { match = YES; break; }
        if (!match) continue;
        NSString *state = [row[@"kind"] isEqual:@"pending"] ? @"Пока недоступно" : [row[@"kind"] isEqual:@"native"] ? @"Настройка исходного DarkTik, требует проверки" : @"Реализовано в коде; проверка на устройстве ещё требуется";
        [answers addObject:[NSString stringWithFormat:@"%@\n%@\n%@", row[@"title"], state, row[@"detail"]]];
        if (answers.count == 6) break;
    }
    self.answer.text = answers.count ? [answers componentsJoinedByString:@"\n\n────────\n\n"] : @"Не нашёл совпадение. Попробуй короткое название: призрак, аватар, прочтение, тема, скачивание. Я отвечаю только по каталогу функций этого мода.";
}
- (void)speak {
    [self.speech stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    AVSpeechUtterance *utterance = [AVSpeechUtterance speechUtteranceWithString:self.answer.text];
    utterance.voice = [AVSpeechSynthesisVoice voiceWithLanguage:@"ru-RU"]; utterance.rate = 0.47;
    [self.speech speakUtterance:utterance];
}
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated]; [self.speech stopSpeakingAtBoundary:AVSpeechBoundaryImmediate]; }
@end

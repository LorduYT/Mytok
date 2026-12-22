#import "STStreaks.h"
#import "GGConfig.h"
#include "STStreakInput.h"
#include <math.h>

NSString *STCanonicalHandle(NSString *text) {
    if (![text isKindOfClass:NSString.class]) return nil;
    NSString *trimmed = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    char normalized[65];
    return STNormalizeHandle(trimmed.UTF8String, normalized) ? [NSString stringWithUTF8String:normalized] : nil;
}
static NSDictionary<NSString *, NSNumber *> *STEntries(void) {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:[GGPreferencePrefix stringByAppendingString:@"streakUsers"]];
    if (![stored isKindOfClass:NSDictionary.class] || [stored count]>200) return @{};
    NSMutableDictionary *valid = [NSMutableDictionary dictionary];
    for (id key in stored) {
        NSString *handle = STCanonicalHandle(key); id value = stored[key];
        if (!handle || ![value isKindOfClass:NSNumber.class]) continue;
        double number = [value doubleValue];
        if (isfinite(number) && number>=0 && number<=999999 && floor(number)==number) valid[handle]=@((unsigned)number);
    }
    return valid;
}
NSNumber *STStreakCount(NSString *username) { NSString *key=STCanonicalHandle(username); return key ? STEntries()[key] : nil; }

@interface STStreaks ()
@property(nonatomic, strong) NSArray<NSString *> *handles;
@end
@implementation STStreaks
- (instancetype)init { return [super initWithStyle:UITableViewStyleGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad]; self.title=@"Огоньки по юзернейму";
    if (@available(iOS 13.0,*)) self.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    self.tableView.backgroundColor=[UIColor colorWithRed:0.10 green:0.17 blue:0.23 alpha:1];
    self.tableView.rowHeight=68; self.tableView.tintColor=GGAccent();
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(add)];
    [self reload];
}
- (void)reload { self.handles=[STEntries().allKeys sortedArrayUsingSelector:@selector(compare:)]; [self.tableView reloadData]; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.handles.count; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section { return @"Введите @юзернейм и число от 0 до 999999. Огонёк виден только у вас в распознанном профиле этого пользователя. Это не настоящая серия TikTok. Нажмите строку для изменения; смахните для удаления."; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *handle=self.handles[indexPath.row];
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.backgroundColor=[UIColor colorWithRed:0.07 green:0.13 blue:0.19 alpha:1];
    cell.textLabel.text=[@"@" stringByAppendingString:handle]; cell.textLabel.textColor=UIColor.whiteColor;
    cell.detailTextLabel.text=[NSString stringWithFormat:@"🔥 %@ · локальное украшение",STEntries()[handle]]; cell.detailTextLabel.textColor=GGAccent();
    cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator; return cell;
}
- (void)add { [self edit:nil]; }
- (void)error:(NSString *)message { UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"Startok" message:message preferredStyle:UIAlertControllerStyleAlert]; [alert addAction:[UIAlertAction actionWithTitle:@"Понятно" style:UIAlertActionStyleDefault handler:nil]]; [self presentViewController:alert animated:YES completion:nil]; }
- (void)edit:(NSString *)handle {
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"Визуальный огонёк" message:@"Укажите юзернейм и своё число огоньков." preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) { field.placeholder=@"@username"; field.text=handle ? [@"@" stringByAppendingString:handle] : nil; field.autocapitalizationType=UITextAutocapitalizationTypeNone; field.autocorrectionType=UITextAutocorrectionTypeNo; }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) { field.placeholder=@"Количество: 0–999999"; field.keyboardType=UIKeyboardTypeNumberPad; field.text=handle ? STEntries()[handle].stringValue : @"1"; }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Сохранить" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *key=STCanonicalHandle(alert.textFields[0].text); unsigned count=0;
        if (!key || !STParseStreakCount(alert.textFields[1].text.UTF8String,&count)) { [self error:@"Юзернейм: латиница, цифры, точка или подчёркивание, до 64 символов. Количество — целое от 0 до 999999."]; return; }
        NSMutableDictionary *entries=[STEntries() mutableCopy];
        if (handle) [entries removeObjectForKey:handle];
        if (!entries[key] && entries.count>=200) { [self error:@"Можно сохранить до 200 пользователей."]; return; }
        entries[key]=@(count); GGSetPreference(@"streakUsers",entries); GGSetPreference(@"visualFlame",@YES); [self reload];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath { [tableView deselectRowAtIndexPath:indexPath animated:YES]; [self edit:self.handles[indexPath.row]]; }
- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style!=UITableViewCellEditingStyleDelete) return;
    NSMutableDictionary *entries=[STEntries() mutableCopy]; [entries removeObjectForKey:self.handles[indexPath.row]]; GGSetPreference(@"streakUsers",entries); [self reload];
}
@end

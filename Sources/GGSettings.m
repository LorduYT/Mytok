#import "GGSettings.h"
#import "GGConfig.h"
#import "GGTheme.h"
#import <objc/runtime.h>
#include <stdlib.h>

@protocol GGNativeModel <NSObject>
@property(nonatomic, readonly) NSString *prefKey;
@end

@protocol GGNativeCellFactory <NSObject>
- (instancetype)initWithData:(id)data reuseIdentifier:(NSString *)identifier viewController:(UIViewController *)controller;
@end

@interface GGSettings ()
@property(nonatomic, strong) UIViewController *nativeController;
@property(nonatomic, strong) NSMutableDictionary<NSString *, id> *models;
@property(nonatomic, strong) NSMutableArray<NSString *> *downloadKeys;
@end

void GGPresentSettings(UIViewController *presenter) {
    if (!presenter || presenter.presentedViewController || [presenter isKindOfClass:GGSettings.class]) return;
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:[GGSettings new]];
    navigation.modalPresentationStyle = UIModalPresentationPageSheet;
    [presenter presentViewController:navigation animated:YES completion:nil];
}

@implementation GGSettings
- (instancetype)init {
    UITableViewStyle style = UITableViewStyleGrouped;
    if (@available(iOS 13.0, *)) style = UITableViewStyleInsetGrouped;
    return [super initWithStyle:style];
}

- (void)collectModels:(id)object depth:(NSUInteger)depth budget:(NSUInteger *)budget {
    if (!object || !*budget || depth > 6) return;
    --*budget;
    Class modelClass = NSClassFromString(@"DarkTikCell");
    if (modelClass && [object isKindOfClass:modelClass] && [object respondsToSelector:@selector(prefKey)]) {
        NSString *key = [(id<GGNativeModel>)object prefKey];
        if ([key isKindOfClass:NSString.class] && key.length < 100) self.models[key] = object;
    } else if ([object isKindOfClass:NSArray.class]) {
        for (id item in object) {
            if (!*budget) break;
            [self collectModels:item depth:depth + 1 budget:budget];
        }
    } else if ([object isKindOfClass:NSDictionary.class]) {
        for (id item in [object allValues]) {
            if (!*budget) break;
            [self collectModels:item depth:depth + 1 budget:budget];
        }
    }
}

- (void)loadNativeModels {
    self.models = [NSMutableDictionary dictionary];
    self.downloadKeys = [NSMutableArray array];
    Class owner = NSClassFromString(@"DarkAppTikSettingsViewController");
    Class cell = NSClassFromString(@"DarkTikCelTable");
    if (!owner || ![owner isSubclassOfClass:UIViewController.class] ||
        !cell || ![cell isSubclassOfClass:UITableViewCell.class]) return;
    SEL initializer = @selector(initWithData:reuseIdentifier:viewController:);
    NSMethodSignature *signature = [cell instanceMethodSignatureForSelector:initializer];
    if (!signature || signature.numberOfArguments != 5 || signature.methodReturnType[0] != '@') return;
    self.nativeController = [[owner alloc] init];
    [self.nativeController loadViewIfNeeded];
    NSUInteger budget = 2000;
    for (Class c = owner; c && [NSStringFromClass(c) hasPrefix:@"Dark"]; c = class_getSuperclass(c)) {
        unsigned int count = 0;
        Ivar *ivars = class_copyIvarList(c, &count);
        for (unsigned int i = 0; i < count && budget; ++i) {
            const char *type = ivar_getTypeEncoding(ivars[i]);
            if (type && type[0] == '@') [self collectModels:object_getIvar(self.nativeController, ivars[i]) depth:0 budget:&budget];
        }
        free(ivars);
    }
    for (NSString *key in @[@"downloadButton", @"downloadWithoutWatermark", @"downloadWithoutWatermarkw", @"downloadWithoutWatermarke"]) {
        if (self.models[key]) [self.downloadKeys addObject:key];
    }
    GGLog([NSString stringWithFormat:@"Native preference models discovered: %@", self.models.allKeys]);
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Gorilla Glass";
    if (@available(iOS 13.0, *)) self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = [UIColor colorWithRed:0.035 green:0.047 blue:0.065 alpha:1];
    self.tableView.backgroundColor = self.view.backgroundColor;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 68;
    self.tableView.tintColor = GGAccent();
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(close)];
    [self loadNativeModels];
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 5; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 1;
        case 1: return 2;
        case 2: return 1;
        case 3: return MAX((NSInteger)self.downloadKeys.count, 1);
        default: return 2;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"Оформление", @"Ghost Mode", @"Реклама", @"Скачивание", @"Исходный мод и проверка"][section];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch (section) {
        case 0: return @"Полупрозрачное стекло и скругления. Это имитация Liquid Glass через UIKit blur. Изменения штатных панелей зависят от найденных компонентов экрана.";
        case 1: return @"Эти функции ещё не реализованы. Сохранение удалённых сообщений требует предварительного получения и локального хранения. Переключателей с мнимым действием нет.";
        case 2: return @"Используется настройка noads из исходного DarkTik. Её фактическое действие в рекомендациях на устройстве ещё не проверено.";
        case 3: return @"Показаны только настройки, обнаруженные в меню исходного мода. Их значения сохраняет сам DarkTik; отсутствие водяного знака пока не проверено.";
        default: return @"Сборка IPA и проверка на реальном iPhone — отдельные этапы. Лента, профиль и сообщения сохраняют штатные элементы; оформление навигационных панелей применяется при их обнаружении.";
    }
}

- (UITableViewCell *)basicCell:(NSString *)title detail:(NSString *)detail {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.textLabel.text = title;
    cell.textLabel.textColor = UIColor.whiteColor;
    cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.text = detail;
    cell.detailTextLabel.numberOfLines = 0;
    cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.65 alpha:1];
    cell.backgroundColor = [UIColor colorWithWhite:0.13 alpha:0.72];
    return cell;
}

- (UITableViewCell *)nativeCellForKey:(NSString *)key fallback:(NSString *)title {
    id model = self.models[key];
    if (!model) {
        UITableViewCell *cell = [self basicCell:title detail:@"Настройка не найдена в исходном моде"];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    Class cls = NSClassFromString(@"DarkTikCelTable");
    id object = [(id<GGNativeCellFactory>)[cls alloc] initWithData:model reuseIdentifier:[@"GGNative-" stringByAppendingString:key] viewController:self.nativeController];
    if (![object isKindOfClass:UITableViewCell.class]) return [self basicCell:title detail:@"Ячейка исходного мода недоступна"];
    UITableViewCell *cell = object;
    cell.backgroundColor = [UIColor colorWithWhite:0.13 alpha:0.72];
    cell.tintColor = GGAccent();
    // Keep the original label and control: their meaning belongs to DarkTik.
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        UITableViewCell *cell = [self basicCell:@"Стеклянные панели" detail:@"Оформление панелей и меню Gorilla Glass"];
        UISwitch *toggle = [UISwitch new];
        toggle.on = GGEnabled();
        toggle.onTintColor = GGAccent();
        [toggle addTarget:self action:@selector(themeChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    if (indexPath.section == 1) {
        UITableViewCell *cell = [self basicCell:indexPath.row == 0 ? @"Не отправлять прочтение" : @"Сохранять удалённые сообщения" detail:@"Недоступно: механизм сообщений ещё не исследован"];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.textColor = [UIColor colorWithWhite:0.55 alpha:1];
        return cell;
    }
    if (indexPath.section == 2) return [self nativeCellForKey:@"noads" fallback:@"Скрывать рекламу"];
    if (indexPath.section == 3) {
        if (!self.downloadKeys.count) return [self basicCell:@"Скачивание" detail:@"Настройки скачивания не найдены в исходном меню"];
        return [self nativeCellForKey:self.downloadKeys[indexPath.row] fallback:@"Скачивание"];
    }
    UITableViewCell *cell = [self basicCell:indexPath.row == 0 ? @"Открыть настройки DarkTik" : @"Поделиться диагностикой" detail:indexPath.row == 0 ? @"Полное меню исходного мода" : @"Версия приложения и обнаруженные компоненты"];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)themeChanged:(UISwitch *)sender {
    [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:GGEnabledKey];
    [[GGTheme shared] refresh];
    [NSNotificationCenter.defaultCenter postNotificationName:GGThemeChangedNotification object:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 4) return;
    if (indexPath.row == 0) {
        if (self.nativeController) [self.navigationController pushViewController:self.nativeController animated:YES];
        return;
    }
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    NSString *report = [NSString stringWithFormat:@"Gorilla Glass diagnostic\nApp: %@ (%@)\niOS: %@\nDarkTik settings class: %@\nNative preference models: %@\nGlass enabled: %@\nGhost Mode: not implemented\nDevice behavior: requires manual verification\n",
        info[@"CFBundleShortVersionString"], info[@"CFBundleVersion"], UIDevice.currentDevice.systemVersion,
        self.nativeController ? NSStringFromClass(self.nativeController.class) : @"missing", self.models.allKeys,
        GGEnabled() ? @"yes" : @"no"];
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[report] applicationActivities:nil];
    share.popoverPresentationController.sourceView = [tableView cellForRowAtIndexPath:indexPath];
    share.popoverPresentationController.sourceRect = share.popoverPresentationController.sourceView.bounds;
    [self presentViewController:share animated:YES completion:nil];
}
@end

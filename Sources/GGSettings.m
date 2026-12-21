#import "GGSettings.h"
#import "GGConfig.h"
#import "GGTheme.h"
#import "GGPrivacy.h"
#import "GGNativeBridge.h"
#import <LocalAuthentication/LocalAuthentication.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static char GGNativeOwnerKey;

@interface GGSettings () <UISearchResultsUpdating>
@property(nonatomic, copy) NSString *page;
@property(nonatomic, strong) NSArray<NSDictionary *> *rows;
@property(nonatomic, strong) UISearchController *search;
- (instancetype)initWithPage:(NSString *)page;
@end

static NSDictionary *GGRow(NSString *identifier, NSString *title, NSString *detail, NSString *kind, NSString *symbol) {
    return @{@"id": identifier, @"title": title, @"detail": detail, @"kind": kind, @"symbol": symbol};
}

static NSArray<NSDictionary *> *GGCategories(void) {
    return @[
        GGRow(@"ghost", @"Ghost Mode", @"Защита экрана и блокировка", @"category", @"eye.slash.fill"),
        GGRow(@"appearance", @"Оформление", @"Стекло, цвета и плотность", @"category", @"paintpalette.fill"),
        GGRow(@"feed", @"Лента и видео", @"Воспроизведение и элементы ленты", @"category", @"play.rectangle.fill"),
        GGRow(@"downloads", @"Скачивание", @"Параметры исходного DarkTik", @"category", @"arrow.down.circle.fill"),
        GGRow(@"ads", @"Реклама", @"Настройки рекламы исходного мода", @"category", @"shield.lefthalf.filled"),
        GGRow(@"interaction", @"Действия", @"Подтверждения и взаимодействия", @"category", @"hand.tap.fill"),
        GGRow(@"profile", @"Профиль", @"Найденные настройки профиля", @"category", @"person.crop.circle.fill"),
        GGRow(@"other", @"Другие настройки DarkTik", @"Все остальные найденные параметры", @"category", @"slider.horizontal.3"),
        GGRow(@"favorites", @"Избранное", @"Сохранённые функции", @"category", @"star.fill"),
        GGRow(@"system", @"Система", @"Жесты, диагностика и сброс", @"category", @"gearshape.fill")
    ];
}

static NSArray<NSDictionary *> *GGLocalFeatures(NSString *page) {
    if ([page isEqual:@"ghost"]) return @[
        GGRow(@"switcherShield", @"Скрывать предпросмотр", @"Шторка при сворачивании приложения", @"toggle", @"rectangle.on.rectangle"),
        GGRow(@"recordingShield", @"Шторка при записи экрана", @"Закрывать содержимое при захвате или трансляции экрана", @"toggle", @"record.circle"),
        GGRow(@"authLock", @"Блокировка приложения", @"Face ID, Touch ID или код-пароль iOS", @"toggle", @"lock.fill"),
        GGRow(@"lockDelay", @"Задержка блокировки", @"Сколько можно находиться в фоне до блокировки", @"choice", @"timer"),
        GGRow(@"curtain", @"Закрыть экран сейчас", @"Нажатие на шторку возвращает к приложению", @"action", @"eye.slash"),
        GGRow(@"receipt", @"Не отправлять прочтение", @"Недоступно: отправка подтверждений на этой сборке не исследована", @"pending", @"message.fill"),
        GGRow(@"deletedMessages", @"Сохранять удалённые сообщения", @"Недоступно: получение и удаление сообщений не исследованы", @"pending", @"tray.full.fill")
    ];
    if ([page isEqual:@"appearance"]) return @[
        GGRow(@"enabled", @"Стеклянные панели", @"Оформление обнаруженных панелей TikTok", @"toggle", @"sparkles"),
        GGRow(@"accent", @"Акцентный цвет", @"Лёд, розовый, лаванда или мята", @"choice", @"circle.lefthalf.filled"),
        GGRow(@"material", @"Материал стекла", @"Тонкий, мягкий или плотный", @"choice", @"square.stack.3d.up"),
        GGRow(@"radius", @"Скругление панели", @"Капсула, мягкие углы или прямоугольник", @"choice", @"capsule"),
        GGRow(@"compact", @"Компактные строки", @"Меньше отступы в меню мода", @"toggle", @"list.bullet"),
        GGRow(@"haptics", @"Тактильный отклик", @"Вибрация при выборе категории", @"toggle", @"waveform")
    ];
    if ([page isEqual:@"system"]) return @[
        GGRow(@"gesture", @"Открывать двумя пальцами", @"Удержание экрана в течение секунды", @"toggle", @"hand.point.up.left.fill"),
        GGRow(@"logging", @"Диагностический журнал", @"Технические события без содержимого сообщений", @"toggle", @"doc.text"),
        GGRow(@"nativeSettings", @"Настройки DarkTik", @"Открыть полное исходное меню", @"action", @"slider.horizontal.3"),
        GGRow(@"diagnostics", @"Поделиться диагностикой", @"Версия iOS и обнаруженные параметры", @"action", @"square.and.arrow.up"),
        GGRow(@"reset", @"Сбросить Gorilla Glass", @"Только настройки этого модуля; DarkTik не затрагивается", @"action", @"arrow.counterclockwise")
    ];
    return @[];
}

void GGPresentSettings(UIViewController *presenter) {
    if (!NSThread.isMainThread || !presenter || presenter.presentedViewController || [presenter isKindOfClass:GGSettings.class]) return;
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:[[GGSettings alloc] initWithPage:@"root"]];
    navigation.modalPresentationStyle = UIModalPresentationPageSheet;
    [presenter presentViewController:navigation animated:YES completion:nil];
}

@implementation GGSettings
- (instancetype)init { return [self initWithPage:@"root"]; }
- (instancetype)initWithPage:(NSString *)page {
    UITableViewStyle style = UITableViewStyleGrouped;
    if (@available(iOS 13.0, *)) style = UITableViewStyleInsetGrouped;
    self = [super initWithStyle:style];
    if (self) self.page = page;
    return self;
}

- (NSArray<NSDictionary *> *)featuresForPage:(NSString *)page {
    NSMutableArray *result = [GGLocalFeatures(page) mutableCopy];
    for (GGNativeFeature *feature in GGNativeBridge.shared.features) {
        if (![feature.category isEqual:page]) continue;
        NSMutableDictionary *row = [GGRow([@"native:" stringByAppendingString:feature.key], feature.title,
            @"Настройка DarkTik · действие на устройстве ещё не проверено", @"native", @"slider.horizontal.3") mutableCopy];
        row[@"feature"] = feature;
        [result addObject:row];
    }
    return result;
}

- (NSArray<NSDictionary *> *)allFeatures {
    NSMutableArray *result = [NSMutableArray array];
    for (NSDictionary *category in GGCategories()) {
        NSString *identifier = category[@"id"];
        if (![identifier isEqual:@"favorites"]) [result addObjectsFromArray:[self featuresForPage:identifier]];
    }
    return result;
}

- (NSArray<NSString *> *)favoriteIDs {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:[GGPreferencePrefix stringByAppendingString:@"favorites"]];
    if (![stored isKindOfClass:NSArray.class]) return @[];
    NSMutableArray *result = [NSMutableArray array];
    for (id item in stored) if ([item isKindOfClass:NSString.class] && [item length] < 200 && result.count < 200) [result addObject:item];
    return result;
}

- (void)reloadRows {
    NSString *query = [self.search.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    BOOL searching = query.length > 0;
    NSArray *source = searching ? [self allFeatures] : [self.page isEqual:@"root"] ? GGCategories() :
        [self.page isEqual:@"favorites"] ? [self allFeatures] : [self featuresForPage:self.page];
    NSMutableArray *filtered = [NSMutableArray array];
    NSArray *favorites = [self favoriteIDs];
    for (NSDictionary *row in source) {
        if (!searching && [self.page isEqual:@"favorites"] && ![favorites containsObject:row[@"id"]]) continue;
        NSString *text = [NSString stringWithFormat:@"%@ %@", row[@"title"], row[@"detail"]];
        if (searching && [text rangeOfString:query options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location == NSNotFound) continue;
        [filtered addObject:row];
    }
    self.rows = filtered;
    self.tableView.rowHeight = GGFlag(@"compact", NO) ? 76 : 94;
    self.tableView.tintColor = GGAccent();
    self.tableView.tableFooterView = [self footer];
    [self.tableView reloadData];
}

- (UIView *)footer {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 110)];
    label.numberOfLines = 0;
    label.font = [UIFont systemFontOfSize:12];
    label.textAlignment = NSTextAlignmentCenter;
    label.textColor = [UIColor colorWithWhite:0.54 alpha:1];
    if (!self.rows.count) label.text = [self.page isEqual:@"favorites"] ? @"Пока пусто. Смахните функцию влево,\nчтобы добавить её в избранное." : @"Совместимые параметры не найдены.\nИсходное меню доступно в разделе «Система».";
    else label.text = [self.page isEqual:@"ghost"] ? @"Защита экрана действует локально.\nОна не скрывает сетевую активность, онлайн или просмотры.\nШторка записи реагирует на уведомления iOS." : @"Gorilla Glass · TikTok 34.1.0\nСмахните функцию влево, чтобы добавить в избранное.";
    return label;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [GGNativeBridge.shared load];
    self.title = @"Gorilla Glass";
    for (NSDictionary *category in GGCategories()) if ([category[@"id"] isEqual:self.page]) self.title = category[@"title"];
    if (@available(iOS 13.0, *)) self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = [UIColor colorWithRed:0.035 green:0.045 blue:0.065 alpha:1];
    self.tableView.backgroundColor = self.view.backgroundColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    if ([self.page isEqual:@"root"]) {
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(close)];
        self.search = [[UISearchController alloc] initWithSearchResultsController:nil];
        self.search.searchResultsUpdater = self;
        self.search.obscuresBackgroundDuringPresentation = NO;
        self.search.searchBar.placeholder = @"Поиск функций";
        self.navigationItem.searchController = self.search;
        self.navigationItem.hidesSearchBarWhenScrolling = NO;
        self.definesPresentationContext = YES;
        UILabel *hero = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 320, 70)];
        hero.text = @"  Твой TikTok. Твои настройки.\n  Категории, приватность и стеклянный интерфейс";
        hero.numberOfLines = 2;
        hero.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
        hero.textColor = [UIColor colorWithWhite:0.65 alpha:1];
        self.tableView.tableHeaderView = hero;
    }
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(preferencesChanged:) name:GGThemeChangedNotification object:nil];
    [self reloadRows];
}

- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self reloadRows]; }
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)preferencesChanged:(NSNotification *)note { [self reloadRows]; }
- (void)updateSearchResultsForSearchController:(UISearchController *)controller { [self reloadRows]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.rows.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 1; }
- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section { return 4; }
- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section { return 4; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *row = self.rows[indexPath.section];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.backgroundColor = [UIColor colorWithRed:0.10 green:0.12 blue:0.16 alpha:0.90];
    cell.layer.cornerRadius = 20;
    cell.layer.borderWidth = 0.6;
    cell.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.09].CGColor;
    cell.layer.masksToBounds = YES;
    cell.textLabel.text = row[@"title"];
    cell.textLabel.numberOfLines = 2;
    cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    cell.textLabel.textColor = UIColor.whiteColor;
    cell.detailTextLabel.text = row[@"detail"];
    cell.detailTextLabel.numberOfLines = 2;
    cell.detailTextLabel.font = [UIFont systemFontOfSize:11.5];
    cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.60 alpha:1];
    if (@available(iOS 13.0, *)) cell.imageView.image = [UIImage systemImageNamed:row[@"symbol"]];
    cell.imageView.tintColor = GGAccent();
    NSString *kind = row[@"kind"];
    if ([kind isEqual:@"toggle"]) {
        UISwitch *control = [UISwitch new];
        control.accessibilityIdentifier = row[@"id"];
        control.accessibilityLabel = row[@"title"];
        BOOL fallback = [@[@"enabled", @"switcherShield", @"haptics", @"gesture", @"logging"] containsObject:row[@"id"]];
        control.on = GGFlag(row[@"id"], fallback);
        control.onTintColor = GGAccent();
        [control addTarget:self action:@selector(toggled:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = control;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if ([kind isEqual:@"native"]) {
        UISwitch *control = [GGNativeBridge.shared controlForFeature:row[@"feature"]];
        if (control) {
            GGNativeFeature *feature = row[@"feature"];
            // UIControl does not retain its targets. Keep DarkTik's original
            // target cell alive for exactly as long as this wrapper cell.
            objc_setAssociatedObject(cell, &GGNativeOwnerKey, feature.nativeCell, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            control.onTintColor = GGAccent();
            cell.accessoryView = control;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else {
            cell.detailTextLabel.text = @"Открыть в исходных настройках DarkTik";
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
    } else if ([kind isEqual:@"pending"]) {
        cell.textLabel.textColor = [UIColor colorWithWhite:0.52 alpha:1];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Gorilla Glass" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Понятно" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)toggled:(UISwitch *)control {
    NSString *key = control.accessibilityIdentifier;
    if ([key isEqual:@"authLock"] && control.on) {
        LAContext *context = [LAContext new];
        if (![context canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:nil]) {
            control.on = NO;
            [self message:@"Сначала настройте код-пароль в настройках iOS."];
            return;
        }
    }
    GGSetPreference(key, @(control.on));
}

- (void)choose:(NSDictionary *)row anchor:(UIView *)anchor {
    NSString *key = row[@"id"];
    NSArray *titles;
    NSArray *values;
    if ([key isEqual:@"accent"]) { titles = @[@"Лёд", @"Розовый", @"Лаванда", @"Мята"]; values = @[@0, @1, @2, @3]; }
    else if ([key isEqual:@"material"]) { titles = @[@"Тонкий", @"Мягкий", @"Плотный"]; values = @[@0, @1, @2]; }
    else if ([key isEqual:@"radius"]) { titles = @[@"Капсула", @"Мягкие углы", @"Прямоугольник"]; values = @[@0, @1, @2]; }
    else { titles = @[@"Сразу", @"30 секунд", @"1 минута", @"5 минут"]; values = @[@0, @30, @60, @300]; }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:row[@"title"] message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSUInteger i = 0; i < titles.count; ++i) {
        NSNumber *value = values[i];
        NSString *title = [titles[i] stringByAppendingString:GGInteger(key, 0) == value.integerValue ? @" ✓" : @""];
        [alert addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { GGSetPreference(key, value); }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    alert.popoverPresentationController.sourceView = anchor ?: self.view;
    alert.popoverPresentationController.sourceRect = (anchor ?: self.view).bounds;
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)shareDiagnostics:(UIView *)anchor {
    NSMutableArray *keys = [NSMutableArray array];
    for (GGNativeFeature *feature in GGNativeBridge.shared.features) [keys addObject:feature.key];
    NSString *text = [NSString stringWithFormat:@"Gorilla Glass v4\nTikTok 34.1.0 (341018)\niOS: %@\nNative preference models: %@\nGlass: %@\nRead-receipt blocking: unavailable\nDeleted-message archive: unavailable\nNo message contents or account identifiers included.\n",
        UIDevice.currentDevice.systemVersion, keys, GGEnabled() ? @"on" : @"off"];
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[text] applicationActivities:nil];
    share.popoverPresentationController.sourceView = anchor ?: self.view;
    share.popoverPresentationController.sourceRect = (anchor ?: self.view).bounds;
    [self presentViewController:share animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *row = self.rows[indexPath.section];
    NSString *kind = row[@"kind"], *identifier = row[@"id"];
    UIView *anchor = [tableView cellForRowAtIndexPath:indexPath];
    if ([kind isEqual:@"category"]) {
        if (GGFlag(@"haptics", YES)) [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
        [self.navigationController pushViewController:[[GGSettings alloc] initWithPage:identifier] animated:YES];
    } else if ([kind isEqual:@"choice"]) [self choose:row anchor:anchor];
    else if ([kind isEqual:@"pending"]) [self message:row[@"detail"]];
    else if ([kind isEqual:@"native"] || [identifier isEqual:@"nativeSettings"]) {
        UIViewController *native = GGNativeBridge.shared.controller;
        if (native && !native.parentViewController && !native.presentingViewController) [self.navigationController pushViewController:native animated:YES];
        else if (!native) [self message:@"Исходное меню DarkTik не обнаружено."];
    } else if ([identifier isEqual:@"curtain"]) [GGPrivacy.shared showManualCurtain];
    else if ([identifier isEqual:@"diagnostics"]) [self shareDiagnostics:anchor];
    else if ([identifier isEqual:@"reset"]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Сбросить настройки Gorilla Glass?" message:@"Настройки TikTok и DarkTik сохранятся." preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Сбросить" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
            for (NSString *key in defaults.dictionaryRepresentation) if ([key hasPrefix:GGPreferencePrefix]) [defaults removeObjectForKey:key];
            [NSNotificationCenter.defaultCenter postNotificationName:GGThemeChangedNotification object:nil];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
    }
}

- (NSArray<UITableViewRowAction *> *)tableView:(UITableView *)tableView editActionsForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *row = self.rows[indexPath.section];
    if ([row[@"kind"] isEqual:@"category"] || [row[@"kind"] isEqual:@"pending"]) return @[];
    NSString *identifier = row[@"id"];
    BOOL saved = [[self favoriteIDs] containsObject:identifier];
    UITableViewRowAction *action = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal title:saved ? @"Убрать ★" : @"В избранное ★" handler:^(UITableViewRowAction *item, NSIndexPath *path) {
        NSMutableArray *favorites = [[self favoriteIDs] mutableCopy];
        if ([favorites containsObject:identifier]) [favorites removeObject:identifier]; else [favorites addObject:identifier];
        GGSetPreference(@"favorites", favorites);
        [self.tableView setEditing:NO animated:YES];
    }];
    action.backgroundColor = [UIColor colorWithRed:0.2 green:0.4 blue:0.5 alpha:1];
    return @[action];
}
@end

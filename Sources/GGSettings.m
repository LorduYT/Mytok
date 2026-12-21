#import "GGSettings.h"
#import "GGConfig.h"
#import "GGTheme.h"
#import "GGPrivacy.h"
#import "GGNativeBridge.h"
#import "GGGuide.h"
#import <LocalAuthentication/LocalAuthentication.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static char GGNativeOwnerKey;

@interface GGSettings () <UISearchResultsUpdating, UIDocumentPickerDelegate>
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
        GGRow(@"appearance", @"Оформление", @"Акцент, синяя панель, шрифт", @"category", @"paintpalette.fill"),
        GGRow(@"profile", @"Профиль", @"Sky Slate, аватар и украшения", @"category", @"person.crop.circle.fill"),
        GGRow(@"feed", @"Лента и видео", @"Воспроизведение и параметры ленты", @"category", @"play.rectangle.fill"),
        GGRow(@"chats", @"Чаты", @"Сообщения и защита", @"category", @"bubble.left.and.bubble.right.fill"),
        GGRow(@"comments", @"Комментарии", @"Текст, загрузка и голосовые", @"category", @"text.bubble.fill"),
        GGRow(@"streaks", @"Огонёк", @"Продление и визуальные огоньки", @"category", @"flame.fill"),
        GGRow(@"ghost", @"Приватность", @"Призрак и локальная защита экрана", @"category", @"eye.slash.fill"),
        GGRow(@"downloads", @"Скачивание", @"Без водяного знака • настройки DarkTik", @"category", @"arrow.down.circle.fill"),
        GGRow(@"decorations", @"Украшения", @"Радужный ник, метки и счётчики", @"category", @"sparkles"),
        GGRow(@"sync", @"Синхронизация", @"Обмен темами и совместимость", @"category", @"arrow.triangle.2.circlepath"),
        GGRow(@"assistant", @"Помощник", @"Справочник по функциям с озвучкой", @"category", @"questionmark.bubble.fill"),
        GGRow(@"ads", @"Реклама", @"Параметры исходного мода", @"category", @"shield.lefthalf.filled"),
        GGRow(@"interaction", @"Действия", @"Ссылки, подтверждения и очистка", @"category", @"hand.tap.fill"),
        GGRow(@"other", @"Другие настройки DarkTik", @"Остальные найденные параметры", @"category", @"slider.horizontal.3"),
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
        GGRow(@"deletedMessages", @"Сохранять удалённые сообщения", @"Недоступно: получение и удаление сообщений не исследованы", @"pending", @"tray.full.fill"),
        GGRow(@"offlinePresence", @"Показывать, что я вышел", @"Недоступно: обработчики сетевого статуса не подтверждены", @"pending", @"person.crop.circle.badge.xmark"),
        GGRow(@"hideTyping", @"Скрывать «печатает»", @"Недоступно: отправка состояния набора ещё не исследована", @"pending", @"ellipsis.bubble"),
        GGRow(@"privateProfileViews", @"Скрытый просмотр профилей", @"Недоступно: регистрация просмотров на сервере не исследована", @"pending", @"person.crop.rectangle")
    ];
    if ([page isEqual:@"appearance"]) return @[
        GGRow(@"profileGradient", @"Градиент профиля", @"Sky Slate: диагональ, вертикаль или однотонный фон", @"choice", @"square.fill"),
        GGRow(@"modeIcon", @"Иконка Walltok mode", @"Облако, луна или огонёк в нижней панели", @"choice", @"cloud.fill"),
        GGRow(@"enabled", @"Стеклянные панели", @"Оформление обнаруженных панелей TikTok", @"toggle", @"sparkles"),
        GGRow(@"accent", @"Акцентный цвет", @"Лёд, розовый, лаванда или мята", @"choice", @"circle.lefthalf.filled"),
        GGRow(@"material", @"Материал стекла", @"Тонкий, мягкий или плотный", @"choice", @"square.stack.3d.up"),
        GGRow(@"radius", @"Скругление панели", @"Капсула, мягкие углы или прямоугольник", @"choice", @"capsule"),
        GGRow(@"compact", @"Компактные строки", @"Меньше отступы в меню мода", @"toggle", @"list.bullet"),
        GGRow(@"haptics", @"Тактильный отклик", @"Вибрация при выборе категории", @"toggle", @"waveform")
    ];
    if ([page isEqual:@"profile"]) return @[
        GGRow(@"avatarShape", @"Форма аватара", @"Круг, скруглённый квадрат или квадрат", @"choice", @"person.crop.square"),
        GGRow(@"avatarScale", @"Размер аватара", @"Компактный, обычный или увеличенный", @"choice", @"arrow.up.left.and.arrow.down.right"),
        GGRow(@"profileFont", @"Шрифт ника", @"Системный, округлый или моноширинный", @"choice", @"textformat")
    ];
    if ([page isEqual:@"decorations"]) return @[
        GGRow(@"rainbowNames", @"Радужный ник", @"Локальный градиент на нике в профиле", @"toggle", @"rainbow"),
        GGRow(@"profileBadge", @"Метка Walltok", @"Локальная галочка Walltok; не статус администратора TikTok", @"toggle", @"checkmark.seal"),
        GGRow(@"visualLikes", @"Множитель лайков профиля", @"Только отображение распознанного счётчика; серверные числа сохраняются", @"choice", @"heart.fill"),
        GGRow(@"visualViews", @"Множитель просмотров видео", @"Недоступно: точный элемент счётчика видео не подтверждён", @"pending", @"eye"),
        GGRow(@"likeAnimation", @"Анимация лайка", @"Недоступно: обработчик анимации этой сборки не подтверждён", @"pending", @"heart.circle")
    ];
    if ([page isEqual:@"streaks"]) return @[
        GGRow(@"visualFlame", @"Визуальный огонёк", @"Локальное украшение рядом с ником; не продлевает серию", @"toggle", @"flame.fill"),
        GGRow(@"autoStreak", @"Автопродление огонька", @"Недоступно: протокол продления не исследован", @"pending", @"flame"),
        GGRow(@"offlineStreak", @"Продление с закрытым приложением", @"Недоступно: нужен серверный механизм и подтверждённая авторизация", @"pending", @"clock.arrow.circlepath"),
        GGRow(@"streakStory", @"Огонёк в истории чата", @"Недоступно: публикация истории не подключена", @"pending", @"bubble.left")
    ];
    if ([page isEqual:@"chats"]) return @[
        GGRow(@"chatLock", @"Защита отдельного чата", @"Недоступно: вход в конкретный чат не подтверждён. Блокировка всего приложения есть в «Приватность»", @"pending", @"lock.shield"),
        GGRow(@"deletedChat", @"История удалённых сообщений", @"Недоступно: требуется получать и сохранять сообщения до удаления", @"pending", @"tray.full")
    ];
    if ([page isEqual:@"comments"]) return @[
        GGRow(@"voiceComments", @"Голосовые в комментариях", @"Недоступно: отправка такого типа комментария не подключена", @"pending", @"mic.fill"),
        GGRow(@"allComments", @"Открывать все комментарии", @"Недоступно: загрузка страниц комментариев не подключена", @"pending", @"text.bubble"),
        GGRow(@"fullComments", @"Длинные комментарии целиком", @"Недоступно: источник полного текста и сворачивание не подтверждены", @"pending", @"text.alignleft"),
        GGRow(@"wordFilters", @"Запрещённые слова", @"Недоступно: фильтр не подключён; серверную модерацию локальный переключатель не отключает", @"pending", @"text.badge.xmark")
    ];
    if ([page isEqual:@"feed"]) return @[
        GGRow(@"videoFPS", @"Видео 60 / 120 FPS", @"Недоступно: частота экрана не создаёт дополнительные кадры в исходном видео", @"pending", @"speedometer")
    ];
    if ([page isEqual:@"sync"]) return @[
        GGRow(@"exportTheme", @"Поделиться темой", @"Экспорт визуальных настроек в JSON", @"action", @"square.and.arrow.up"),
        GGRow(@"importTheme", @"Импортировать тему", @"Загрузить настройки оформления из JSON", @"action", @"square.and.arrow.down"),
        GGRow(@"liveSync", @"Синхронизация между пользователями", @"Недоступно: общий сервер и учётные записи Walltok не подключены", @"pending", @"person.2.fill")
    ];
    if ([page isEqual:@"assistant"]) return @[
        GGRow(@"guide", @"Помощник по функциям", @"Офлайн-поиск объяснений и озвучка системным голосом", @"action", @"questionmark.bubble"),
        GGRow(@"cloudAI", @"Облачный ИИ и особый голос", @"Не подключены: нужен провайдер и отдельная настройка голоса. Офлайн-справочник доступен выше", @"pending", @"waveform")
    ];
    if ([page isEqual:@"interaction"]) return @[
        GGRow(@"openLink", @"Открыть ссылку", @"Вручную открыть HTTP/HTTPS-ссылку в браузере", @"action", @"link"),
        GGRow(@"bulkDelete", @"Очистить репосты, лайки и сохранённое", @"Недоступно: операции аккаунта не подключены; ничего не удаляется автоматически", @"pending", @"trash")
    ];
    if ([page isEqual:@"system"]) return @[
        GGRow(@"gesture", @"Открывать двумя пальцами", @"Удержание экрана в течение секунды", @"toggle", @"hand.point.up.left.fill"),
        GGRow(@"logging", @"Диагностический журнал", @"Технические события без содержимого сообщений", @"toggle", @"doc.text"),
        GGRow(@"nativeSettings", @"Настройки DarkTik", @"Открыть полное исходное меню", @"action", @"slider.horizontal.3"),
        GGRow(@"diagnostics", @"Поделиться диагностикой", @"Версия iOS и обнаруженные параметры", @"action", @"square.and.arrow.up"),
        GGRow(@"reset", @"Сбросить Walltok mode", @"Только настройки этого модуля; DarkTik не затрагивается", @"action", @"arrow.counterclockwise")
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
    self.tableView.rowHeight = [self.page isEqual:@"root"] ? 68 : GGFlag(@"compact", NO) ? 76 : 94;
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
    else label.text = [self.page isEqual:@"ghost"] ? @"Защита экрана действует локально.\nОна не скрывает сетевую активность, онлайн или просмотры.\nШторка записи реагирует на уведомления iOS." : @"Walltok mode · TikTok 34.1.0\nСмахните функцию влево, чтобы добавить в избранное.";
    return label;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [GGNativeBridge.shared load];
    self.title = @"Настройки мода";
    for (NSDictionary *category in GGCategories()) if ([category[@"id"] isEqual:self.page]) self.title = category[@"title"];
    if (@available(iOS 13.0, *)) self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = [UIColor colorWithRed:0.20 green:0.28 blue:0.33 alpha:1];
    self.tableView.backgroundColor = self.view.backgroundColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.navigationController.navigationBar.prefersLargeTitles = NO;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    if ([self.page isEqual:@"root"]) {
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(close)];
        self.search = [[UISearchController alloc] initWithSearchResultsController:nil];
        self.search.searchResultsUpdater = self;
        self.search.obscuresBackgroundDuringPresentation = NO;
        self.search.searchBar.placeholder = @"Поиск по настройкам";
        self.navigationItem.searchController = self.search;
        self.navigationItem.hidesSearchBarWhenScrolling = NO;
        self.definesPresentationContext = YES;
        UILabel *hero = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 320, 70)];
        hero.text = @"  ☁  walltok\n  Walltok mode • настройки мода";
        hero.numberOfLines = 2;
        hero.font = [UIFont systemFontOfSize:18 weight:UIFontWeightBold];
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
- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section { return [self.page isEqual:@"root"] ? 0.1 : 4; }
- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section { return [self.page isEqual:@"root"] ? 0.1 : 4; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *row = self.rows[indexPath.section];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.backgroundColor = [UIColor colorWithRed:0.065 green:0.11 blue:0.15 alpha:0.98];
    cell.layer.cornerRadius = [self.page isEqual:@"root"] ? 8 : 18;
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
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Walltok mode" message:message preferredStyle:UIAlertControllerStyleAlert];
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

- (NSDictionary<NSString *, NSArray<NSNumber *> *> *)themeChoices {
    return @{@"enabled": @[@0,@1], @"accent": @[@0,@1,@2,@3], @"material": @[@0,@1,@2],
        @"radius": @[@0,@1,@2], @"compact": @[@0,@1], @"avatarShape": @[@0,@1,@2],
        @"avatarScale": @[@0,@1,@2], @"profileFont": @[@0,@1,@2], @"rainbowNames": @[@0,@1],
        @"profileBadge": @[@0,@1], @"visualFlame": @[@0,@1], @"profileGradient": @[@0,@1,@2], @"modeIcon": @[@0,@1,@2]};
}

- (void)exportTheme:(UIView *)anchor {
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    for (NSString *key in [self themeChoices]) {
        id value = [NSUserDefaults.standardUserDefaults objectForKey:[GGPreferencePrefix stringByAppendingString:key]];
        if ([value isKindOfClass:NSNumber.class] && [[self themeChoices][key] containsObject:value]) values[key] = value;
    }
    NSDictionary *document = @{@"format": @"walltok-theme", @"version": @1, @"values": values};
    NSData *data = [NSJSONSerialization dataWithJSONObject:document options:NSJSONWritingPrettyPrinted error:nil];
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"Walltok-theme-%@.json", NSUUID.UUID.UUIDString]]];
    if (![data writeToURL:url options:NSDataWritingAtomic error:nil]) { [self message:@"Не удалось создать файл темы."]; return; }
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    share.popoverPresentationController.sourceView = anchor ?: self.view;
    share.popoverPresentationController.sourceRect = (anchor ?: self.view).bounds;
    share.completionWithItemsHandler = ^(UIActivityType type, BOOL completed, NSArray *items, NSError *error) { [NSFileManager.defaultManager removeItemAtURL:url error:nil]; };
    [self presentViewController:share animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject; if (!url) return;
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSDictionary *attributes = [NSFileManager.defaultManager attributesOfItemAtPath:url.path error:nil];
    NSData *data = nil;
    if (attributes && [attributes fileSize] <= 256 * 1024) data = [NSData dataWithContentsOfURL:url];
    if (scoped) [url stopAccessingSecurityScopedResource];
    if (!data || data.length > 256 * 1024) { [self message:@"Файл недоступен или больше 256 КБ."]; return; }
    id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![parsed isKindOfClass:NSDictionary.class] || ![parsed[@"format"] isEqual:@"walltok-theme"] || ![parsed[@"version"] isEqual:@1] || ![parsed[@"values"] isKindOfClass:NSDictionary.class]) { [self message:@"Нужен файл темы Walltok версии 1."]; return; }
    NSDictionary *values = parsed[@"values"], *allowed = [self themeChoices];
    if (values.count > allowed.count) { [self message:@"В файле есть неподдерживаемые настройки."]; return; }
    for (id key in values) if (![key isKindOfClass:NSString.class] || ![values[key] isKindOfClass:NSNumber.class] || ![allowed[key] containsObject:values[key]]) { [self message:@"Файл содержит неподдерживаемый параметр или значение."]; return; }
    for (NSString *key in values) [NSUserDefaults.standardUserDefaults setObject:values[key] forKey:[GGPreferencePrefix stringByAppendingString:key]];
    [NSNotificationCenter.defaultCenter postNotificationName:GGThemeChangedNotification object:nil];
    [self message:@"Тема импортирована. Параметры защиты и данные аккаунта не менялись."];
}

- (void)openLink {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Открыть ссылку" message:@"Ссылка откроется в браузере." preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) { field.placeholder = @"https://"; field.keyboardType = UIKeyboardTypeURL; field.autocapitalizationType = UITextAutocapitalizationTypeNone; }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Открыть" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *text = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSURLComponents *parts = [NSURLComponents componentsWithString:text];
        if (![@[@"https", @"http"] containsObject:parts.scheme.lowercaseString] || !parts.host.length || !parts.URL) { [self message:@"Введите полную HTTP/HTTPS-ссылку."]; return; }
        [UIApplication.sharedApplication openURL:parts.URL options:@{} completionHandler:^(BOOL success) { if (!success) dispatch_async(dispatch_get_main_queue(), ^{ [self message:@"Не удалось открыть ссылку."]; }); }];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)choose:(NSDictionary *)row anchor:(UIView *)anchor {
    NSString *key = row[@"id"];
    NSArray *titles;
    NSArray *values;
    if ([key isEqual:@"accent"]) { titles = @[@"Синий", @"Розовый", @"Лаванда", @"Мята"]; values = @[@0, @1, @2, @3]; }
    else if ([key isEqual:@"material"]) { titles = @[@"Тонкий", @"Мягкий", @"Плотный"]; values = @[@0, @1, @2]; }
    else if ([key isEqual:@"radius"]) { titles = @[@"Капсула", @"Мягкие углы", @"Прямоугольник"]; values = @[@0, @1, @2]; }
    else if ([key isEqual:@"avatarShape"]) { titles = @[@"Круг", @"Скруглённый квадрат", @"Квадрат"]; values = @[@0, @1, @2]; }
    else if ([key isEqual:@"avatarScale"]) { titles = @[@"Компактный", @"Обычный", @"Увеличенный"]; values = @[@0, @1, @2]; }
    else if ([key isEqual:@"profileFont"]) { titles = @[@"Системный", @"Округлый", @"Моноширинный"]; values = @[@0, @1, @2]; }
    else if ([key isEqual:@"visualLikes"]) { titles = @[@"Без изменений", @"×2", @"×5", @"×10"]; values = @[@1, @2, @5, @10]; }
    else if ([key isEqual:@"profileGradient"]) { titles = @[@"Однотонный", @"Диагональ Sky Slate", @"Вертикальный"]; values = @[@0, @1, @2]; }
    else if ([key isEqual:@"modeIcon"]) { titles = @[@"Облако", @"Луна", @"Огонёк"]; values = @[@0, @1, @2]; }
    else { titles = @[@"Сразу", @"30 секунд", @"1 минута", @"5 минут"]; values = @[@0, @30, @60, @300]; }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:row[@"title"] message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSUInteger i = 0; i < titles.count; ++i) {
        NSNumber *value = values[i];
        NSString *title = [titles[i] stringByAppendingString:GGInteger(key, [key isEqual:@"visualLikes"] || [key isEqual:@"avatarScale"] || [key isEqual:@"profileGradient"] ? 1 : 0) == value.integerValue ? @" ✓" : @""];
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
    NSString *text = [NSString stringWithFormat:@"Walltok mode v8\nTikTok 34.1.0 (341018)\niOS: %@\nNative preference models: %@\nGlass: %@\nRead-receipt blocking: unavailable\nDeleted-message archive: unavailable\nNo message contents or account identifiers included.\n",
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
    } else if ([identifier isEqual:@"guide"]) [self.navigationController pushViewController:[[GGGuide alloc] initWithCatalog:[[self allFeatures] arrayByAddingObjectsFromArray:GGCategories()]] animated:YES];
    else if ([identifier isEqual:@"exportTheme"]) [self exportTheme:anchor];
    else if ([identifier isEqual:@"importTheme"]) { UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.json"] inMode:UIDocumentPickerModeImport]; picker.delegate = self; [self presentViewController:picker animated:YES completion:nil]; }
    else if ([identifier isEqual:@"openLink"]) [self openLink];
    else if ([identifier isEqual:@"curtain"]) [GGPrivacy.shared showManualCurtain];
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

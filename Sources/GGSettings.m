#import "GGSettings.h"
#import "GGConfig.h"
#import "GGTheme.h"
#import "GGPrivacy.h"
#import "GGNativeBridge.h"
#import "GGGuide.h"
#import "GGWalltok.h"
#import "STWelcome.h"
#import "STStreaks.h"
#import "STNotificationArchive.h"
#import <LocalAuthentication/LocalAuthentication.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>


@interface WTSettingsCell : UITableViewCell
@property(nonatomic) BOOL firstRow, lastRow;
@property(nonatomic, strong) UIView *plate, *line;
@end
@implementation WTSettingsCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    self = [super initWithStyle:style reuseIdentifier:identifier];
    if (self) {
        _plate = [UIView new]; _plate.userInteractionEnabled = NO;
        _plate.backgroundColor = [UIColor colorWithRed:0.065 green:0.11 blue:0.15 alpha:1];
        [self insertSubview:_plate atIndex:0];
        _line = [UIView new]; _line.backgroundColor = [UIColor colorWithWhite:1 alpha:0.07];
        [self.contentView addSubview:_line];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width, height = self.contentView.bounds.size.height;
    self.plate.frame = CGRectMake(14, 0, self.bounds.size.width-28, height);
    self.plate.layer.cornerRadius = (self.firstRow || self.lastRow) ? 14 : 0;
    self.plate.layer.maskedCorners = (self.firstRow ? kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner : 0) | (self.lastRow ? kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner : 0);
    self.imageView.frame = CGRectMake(28, (height-24)/2, 24, 24);
    self.imageView.contentMode = UIViewContentModeScaleAspectFit;
    CGFloat end = MIN(width-20, self.accessoryView ? self.accessoryView.frame.origin.x-10 : width-16);
    CGFloat textWidth = MAX(30, end-66);
    self.textLabel.frame = CGRectMake(66, height > 80 ? 10 : 12, textWidth, height > 80 ? 44 : 24);
    self.detailTextLabel.frame = CGRectMake(66, height > 80 ? 56 : 35, textWidth, height > 80 ? height-62 : 19);
    self.line.frame = CGRectMake(66, height-0.5, MAX(0, width-80), 0.5);
    self.line.hidden = self.lastRow;
}
@end

@interface GGSettings () <UISearchBarDelegate, UIDocumentPickerDelegate>
@property(nonatomic, copy) NSString *page;
@property(nonatomic, strong) NSArray<NSDictionary *> *rows;
@property(nonatomic, strong) UISearchBar *search;
- (instancetype)initWithPage:(NSString *)page;
@end

static NSDictionary *GGRow(NSString *identifier, NSString *title, NSString *detail, NSString *kind, NSString *symbol) {
    return @{@"id": identifier, @"title": title, @"detail": detail, @"kind": kind, @"symbol": symbol};
}

static NSArray<NSDictionary *> *GGCategories(void) {
    return @[
        GGRow(@"appearance", @"Оформление", @"Акцент, синяя панель, шрифт", @"category", @"paintpalette.fill"),
        GGRow(@"profile", @"Профиль", @"Sky Slate, аватар и шрифт", @"category", @"person.crop.circle.fill"),
        GGRow(@"feed", @"Лента и видео", @"Исходные настройки DarkTik", @"category", @"play.rectangle.fill"),
        GGRow(@"comments", @"Комментарии", @"Синяя панель и копирование текста", @"category", @"text.bubble.fill"),
        GGRow(@"streaks", @"Огонёк", @"Локальное украшение профиля", @"category", @"flame.fill"),
        GGRow(@"ghost", @"Режим призрака", @"Экран, блокировка и локальная приватность", @"category", @"eye.slash.fill"),
        GGRow(@"decorations", @"Украшения", @"Радужный ник, метки и счётчики", @"category", @"sparkles"),
        GGRow(@"sync", @"Темы", @"Сохранение и импорт оформления", @"category", @"arrow.triangle.2.circlepath"),
        GGRow(@"assistant", @"Помощник", @"Справочник по функциям с озвучкой", @"category", @"questionmark.bubble.fill"),
        GGRow(@"interaction", @"Действия", @"Открытие ссылок в браузере", @"category", @"hand.tap.fill"),
        GGRow(@"favorites", @"Избранное", @"Сохранённые функции", @"category", @"star.fill"),
        GGRow(@"system", @"Система", @"Жесты, диагностика и сброс", @"category", @"gearshape.fill")
    ];
}

static NSArray<NSDictionary *> *GGLocalFeatures(NSString *page) {
    if ([page isEqual:@"ghost"]) return @[
        GGRow(@"archiveNotifications", @"Сохранять входящие уведомления", @"Копии текстовых уведомлений в локальном архиве; не вся переписка", @"toggle", @"tray.and.arrow.down.fill"),
        GGRow(@"notificationArchive", @"Прочитать архив уведомлений", @"Поиск и копирование сохранённого текста без открытия чата", @"action", @"tray.full.fill"),
        GGRow(@"collectNotifications", @"Сохранить доступные уведомления", @"Импортировать оставшиеся уведомления из Центра уведомлений iOS", @"action", @"arrow.clockwise"),
        GGRow(@"idleCurtain", @"Шторка при бездействии", @"Выключено, 30 секунд, 1 или 5 минут", @"choice", @"timer"),
        GGRow(@"curtainGesture", @"Шторка тремя пальцами", @"Одно касание тремя пальцами закрывает экран", @"toggle", @"hand.raised.fill"),
        GGRow(@"lockOnExit", @"Блокировать при уходе из приложения", @"Сразу при потере активности; требуется блокировка приложения", @"toggle", @"lock.shield.fill"),
        GGRow(@"lockNow", @"Заблокировать сейчас", @"Разблокировка через Face ID, Touch ID или код iOS", @"action", @"lock.circle.fill"),
        GGRow(@"muteCovered", @"Отключать звук под шторкой", @"Для совместимых видео; звук возвращается после открытия", @"toggle", @"speaker.slash.fill"),
        GGRow(@"pauseCovered", @"Приостанавливать видео под шторкой", @"Для совместимых видео; запускать снова нужно вручную", @"toggle", @"pause.circle.fill"),
        GGRow(@"hideProfileName", @"Скрывать ник в профиле", @"Локально закрывает строку @ника", @"toggle", @"person.crop.circle.badge.xmark"),
        GGRow(@"hideProfileAvatar", @"Скрывать аватар в профиле", @"Локально делает аватар невидимым", @"toggle", @"person.crop.square"),
        GGRow(@"hideProfileStats", @"Скрывать счётчики профиля", @"Локально закрывает подписки, подписчиков и лайки", @"toggle", @"chart.bar.fill"),
        GGRow(@"clearClipboard", @"Очистить буфер обмена", @"Удаляет текущее содержимое системного буфера", @"action", @"doc.on.clipboard"),
        GGRow(@"switcherShield", @"Скрывать предпросмотр", @"Шторка при сворачивании приложения", @"toggle", @"rectangle.on.rectangle"),
        GGRow(@"recordingShield", @"Шторка при записи экрана", @"Закрывать содержимое при захвате или трансляции экрана", @"toggle", @"record.circle"),
        GGRow(@"authLock", @"Блокировка приложения", @"Face ID, Touch ID или код-пароль iOS", @"toggle", @"lock.fill"),
        GGRow(@"lockDelay", @"Задержка блокировки", @"Сколько можно находиться в фоне до блокировки", @"choice", @"timer"),
        GGRow(@"curtain", @"Закрыть экран сейчас", @"Нажатие на шторку возвращает к приложению", @"action", @"eye.slash"),
    ];
    if ([page isEqual:@"appearance"]) return @[
        GGRow(@"profileGradient", @"Градиент профиля", @"Sky Slate: диагональ, вертикаль или однотонный фон", @"choice", @"square.fill"),
        GGRow(@"modeIcon", @"Иконка Startok mode", @"Облако, луна или огонёк в нижней панели", @"choice", @"cloud.fill"),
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
        GGRow(@"profileBadge", @"Метка Startok", @"Локальная галочка Startok; не статус администратора TikTok", @"toggle", @"checkmark.seal"),
        GGRow(@"visualLikes", @"Множитель лайков профиля", @"Только отображение распознанного счётчика; серверные числа сохраняются", @"choice", @"heart.fill"),
    ];
    if ([page isEqual:@"comments"]) return @[
        GGRow(@"commentTheme", @"Оформление комментариев", @"Тёмно-синяя панель, карточки и скруглённое поле ввода", @"toggle", @"text.bubble.fill"),
        GGRow(@"commentCopyGesture", @"Копировать текст двумя пальцами", @"Коснитесь текста в комментариях двумя пальцами", @"toggle", @"doc.on.doc.fill")
    ];
    if ([page isEqual:@"streaks"]) return @[
        GGRow(@"streakUsers", @"Юзернеймы и число огоньков", @"Добавьте @username и выберите своё количество", @"action", @"person.crop.circle.badge.plus"),
        GGRow(@"visualFlame", @"Визуальный огонёк", @"Показывать настроенные огоньки в распознанных профилях", @"toggle", @"flame.fill"),
    ];
    if ([page isEqual:@"feed"]) return @[
        GGRow(@"nativeSettings", @"Открыть настройки DarkTik", @"Исходные функции видео, рекламы и скачивания", @"action", @"play.rectangle.fill")
    ];
    if ([page isEqual:@"sync"]) return @[
        GGRow(@"exportTheme", @"Поделиться темой", @"Экспорт визуальных настроек в JSON", @"action", @"square.and.arrow.up"),
        GGRow(@"importTheme", @"Импортировать тему", @"Загрузить настройки оформления из JSON", @"action", @"square.and.arrow.down"),
    ];
    if ([page isEqual:@"assistant"]) return @[
        GGRow(@"guide", @"Помощник по функциям", @"Офлайн-поиск объяснений и озвучка системным голосом", @"action", @"questionmark.bubble"),
    ];
    if ([page isEqual:@"interaction"]) return @[
        GGRow(@"openLink", @"Открыть ссылку", @"Вручную открыть HTTP/HTTPS-ссылку в браузере", @"action", @"link"),
    ];
    if ([page isEqual:@"system"]) return @[
        GGRow(@"welcome", @"Приветствие Startok", @"Открыть стартовый экран ещё раз", @"action", @"sparkles"),
        GGRow(@"gesture", @"Открывать двумя пальцами", @"Удержание экрана в течение секунды", @"toggle", @"hand.point.up.left.fill"),
        GGRow(@"logging", @"Диагностический журнал", @"Технические события без содержимого сообщений", @"toggle", @"doc.text"),
        GGRow(@"nativeSettings", @"Настройки DarkTik", @"Открыть полное исходное меню", @"action", @"slider.horizontal.3"),
        GGRow(@"diagnostics", @"Поделиться диагностикой", @"Версия iOS и обнаруженные параметры", @"action", @"square.and.arrow.up"),
        GGRow(@"reset", @"Сбросить Startok mode", @"Только настройки этого модуля; DarkTik не затрагивается", @"action", @"arrow.counterclockwise")
    ];
    return @[];
}

void GGPresentSettings(UIViewController *presenter) {
    if (!NSThread.isMainThread || !presenter || presenter.presentedViewController || [presenter isKindOfClass:GGSettings.class]) return;
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:[[GGSettings alloc] initWithPage:@"root"]];
    navigation.modalPresentationStyle = UIModalPresentationFullScreen;
    [presenter presentViewController:navigation animated:YES completion:nil];
}

@implementation GGSettings
- (instancetype)init { return [self initWithPage:@"root"]; }
- (instancetype)initWithPage:(NSString *)page {
    UITableViewStyle style = UITableViewStylePlain;
    self = [super initWithStyle:style];
    if (self) self.page = page;
    return self;
}

- (NSArray<NSDictionary *> *)featuresForPage:(NSString *)page {
    NSMutableArray *result = [NSMutableArray array];
    for (NSDictionary *row in GGLocalFeatures(page)) {
        if ([@[@"muteCovered", @"pauseCovered"] containsObject:row[@"id"]] && ![GGPrivacy.shared hasSupportedPlayer]) continue;
        if ([GGWalltok.shared supportsFeature:row[@"id"]]) [result addObject:row];
    }
    return result;
}

- (NSArray<NSDictionary *> *)allFeatures {
    NSMutableArray *result = [NSMutableArray array];
    NSMutableSet *identifiers = [NSMutableSet set];
    for (NSDictionary *category in GGCategories()) {
        NSString *identifier = category[@"id"];
        if (![identifier isEqual:@"favorites"]) for (NSDictionary *row in [self featuresForPage:identifier]) {
            if (![identifiers containsObject:row[@"id"]]) { [result addObject:row]; [identifiers addObject:row[@"id"]]; }
        }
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
    NSString *query = [self.search.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    BOOL searching = query.length > 0;
    NSArray *source = searching ? [self allFeatures] : [self.page isEqual:@"root"] ? GGCategories() :
        [self.page isEqual:@"favorites"] ? [self allFeatures] : [self featuresForPage:self.page];
    NSMutableArray *filtered = [NSMutableArray array];
    NSArray *favorites = [self favoriteIDs];
    for (NSDictionary *row in source) {
        if ([row[@"kind"] isEqual:@"category"] && ![@[@"favorites", @"system"] containsObject:row[@"id"]] && ![self featuresForPage:row[@"id"]].count) continue;
        if (!searching && [self.page isEqual:@"favorites"] && ![favorites containsObject:row[@"id"]]) continue;
        NSString *text = [NSString stringWithFormat:@"%@ %@", row[@"title"], row[@"detail"]];
        if (searching && [text rangeOfString:query options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location == NSNotFound) continue;
        [filtered addObject:row];
    }
    self.rows = filtered;
    self.tableView.rowHeight = [self.page isEqual:@"root"] && !searching ? 64 : GGFlag(@"compact", NO) ? 104 : 116;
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
    else label.text = [self.page isEqual:@"ghost"] ? @"Защита экрана действует локально.\nОна не скрывает сетевую активность, онлайн или просмотры.\nШторка записи реагирует на уведомления iOS." : @"Startok mode · TikTok 34.1.0\nНастройки профиля появляются после открытия профиля.\nСмахните функцию влево для избранного.";
    return label;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Настройки мода";
    for (NSDictionary *category in GGCategories()) if ([category[@"id"] isEqual:self.page]) self.title = category[@"title"];
    if (@available(iOS 13.0, *)) self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = [UIColor colorWithRed:0.20 green:0.28 blue:0.33 alpha:1];
    self.tableView.backgroundColor = self.view.backgroundColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    if (@available(iOS 15.0, *)) self.tableView.sectionHeaderTopPadding = 0;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.navigationController.navigationBar.prefersLargeTitles = NO;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    [self configureNavigation];
    if ([self.page isEqual:@"root"]) {
        UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
        close.frame = CGRectMake(0, 0, 34, 34);
        close.backgroundColor = [UIColor colorWithRed:0.06 green:0.12 blue:0.16 alpha:1];
        close.layer.cornerRadius = 17;
        close.accessibilityLabel = @"Закрыть настройки";
        [close setTitle:@"×" forState:UIControlStateNormal];
        close.titleLabel.font = [UIFont systemFontOfSize:28 weight:UIFontWeightLight];
        [close addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:close];
        UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 156)];
        self.search = [[UISearchBar alloc] initWithFrame:CGRectMake(12, 4, header.bounds.size.width - 24, 48)];
        self.search.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        self.search.delegate = self;
        self.search.searchBarStyle = UISearchBarStyleMinimal;
        self.search.placeholder = @"Поиск по настройкам";
        [header addSubview:self.search];
        UIView *icon = [[UIView alloc] initWithFrame:CGRectMake(16, 76, 48, 48)];
        icon.backgroundColor = [UIColor colorWithRed:0.57 green:0.82 blue:0.95 alpha:1];
        icon.layer.cornerRadius = 14;
        UIImageView *cloud = [[UIImageView alloc] initWithFrame:CGRectMake(10, 10, 28, 28)];
        if (@available(iOS 13.0, *)) cloud.image = [UIImage systemImageNamed:@"cloud.fill"];
        cloud.tintColor = [UIColor colorWithRed:0.20 green:0.59 blue:0.79 alpha:1];
        cloud.contentMode = UIViewContentModeScaleAspectFit;
        [icon addSubview:cloud]; [header addSubview:icon];
        UILabel *brand = [[UILabel alloc] initWithFrame:CGRectMake(78, 76, 230, 29)];
        brand.text = @"startok"; brand.font = [UIFont systemFontOfSize:25 weight:UIFontWeightBold]; brand.textColor = UIColor.whiteColor;
        [header addSubview:brand];
        UILabel *version = [[UILabel alloc] initWithFrame:CGRectMake(78, 106, 230, 18)];
        version.text = @"версия 10.0 · Sky Slate"; version.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium]; version.textColor = [UIColor colorWithWhite:0.65 alpha:1];
        [header addSubview:version];
        self.tableView.tableHeaderView = header;
    }
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(preferencesChanged:) name:GGThemeChangedNotification object:nil];
    [self reloadRows];
}

- (void)configureNavigation {
    UINavigationBar *bar = self.navigationController.navigationBar;
    bar.translucent = NO;
    bar.tintColor = UIColor.whiteColor;
    bar.barTintColor = self.view.backgroundColor;
    bar.titleTextAttributes = @{NSForegroundColorAttributeName: UIColor.whiteColor};
    if (@available(iOS 13.0, *)) {
        UINavigationBarAppearance *appearance = [UINavigationBarAppearance new];
        [appearance configureWithOpaqueBackground];
        appearance.backgroundColor = self.view.backgroundColor;
        appearance.shadowColor = UIColor.clearColor;
        appearance.titleTextAttributes = bar.titleTextAttributes;
        bar.standardAppearance = appearance; bar.scrollEdgeAppearance = appearance;
    }
}

- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self configureNavigation]; [self reloadRows]; }
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)preferencesChanged:(NSNotification *)note { [self reloadRows]; }
- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText { [self reloadRows]; }
- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar { [searchBar resignFirstResponder]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.rows.count; }
- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section { return 0.01; }
- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section { return 0.01; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *row = self.rows[indexPath.row];
    WTSettingsCell *cell = [[WTSettingsCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.backgroundColor = UIColor.clearColor;
    cell.firstRow = indexPath.row == 0; cell.lastRow = (NSUInteger)indexPath.row + 1 == self.rows.count;
    cell.textLabel.text = row[@"title"];
    cell.textLabel.numberOfLines = 2;
    cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    cell.textLabel.textColor = UIColor.whiteColor;
    cell.detailTextLabel.text = row[@"detail"];
    cell.detailTextLabel.numberOfLines = 3;
    cell.detailTextLabel.font = [UIFont systemFontOfSize:11.5];
    cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.60 alpha:1];
    if (@available(iOS 13.0, *)) cell.imageView.image = [UIImage systemImageNamed:row[@"symbol"]];
    cell.imageView.tintColor = GGAccent();
    NSString *kind = row[@"kind"];
    if ([kind isEqual:@"toggle"]) {
        UISwitch *control = [UISwitch new];
        control.accessibilityIdentifier = row[@"id"];
        control.accessibilityLabel = row[@"title"];
        BOOL fallback = [@[@"enabled", @"switcherShield", @"haptics", @"gesture", @"logging", @"commentTheme"] containsObject:row[@"id"]];
        control.on = GGFlag(row[@"id"], fallback);
        control.onTintColor = GGAccent();
        [control addTarget:self action:@selector(toggled:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = control;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Startok mode" message:message preferredStyle:UIAlertControllerStyleAlert];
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
    NSDictionary *document = @{@"format": @"startok-theme", @"version": @1, @"values": values};
    NSData *data = [NSJSONSerialization dataWithJSONObject:document options:NSJSONWritingPrettyPrinted error:nil];
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"Startok-theme-%@.json", NSUUID.UUID.UUIDString]]];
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
    if (![parsed isKindOfClass:NSDictionary.class] || ![@[@"startok-theme",@"walltok-theme"] containsObject:parsed[@"format"]] || ![parsed[@"version"] isEqual:@1] || ![parsed[@"values"] isKindOfClass:NSDictionary.class]) { [self message:@"Нужен файл темы Startok версии 1."]; return; }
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
    else if ([key isEqual:@"idleCurtain"]) { titles = @[@"Выключено", @"30 секунд", @"1 минута", @"5 минут"]; values = @[@0,@30,@60,@300]; }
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
    NSString *text = [NSString stringWithFormat:@"Startok v10.0\nTikTok 34.1.0 (341018)\niOS: %@\nNative preference models: %@\nGlass: %@\nRead-receipt blocking: unavailable\nDeleted-message archive: unavailable\nNo message contents or account identifiers included.\n",
        UIDevice.currentDevice.systemVersion, keys, GGEnabled() ? @"on" : @"off"];
    text = [text stringByAppendingString:[GGWalltok.shared interfaceDiagnostics]];
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[text] applicationActivities:nil];
    share.popoverPresentationController.sourceView = anchor ?: self.view;
    share.popoverPresentationController.sourceRect = (anchor ?: self.view).bounds;
    [self presentViewController:share animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *row = self.rows[indexPath.row];
    NSString *kind = row[@"kind"], *identifier = row[@"id"];
    UIView *anchor = [tableView cellForRowAtIndexPath:indexPath];
    if ([kind isEqual:@"category"]) {
        if (GGFlag(@"haptics", YES)) [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
        [self.navigationController pushViewController:[[GGSettings alloc] initWithPage:identifier] animated:YES];
    } else if ([kind isEqual:@"choice"]) [self choose:row anchor:anchor];
    
    else if ([kind isEqual:@"native"] || [identifier isEqual:@"nativeSettings"]) {
        [GGNativeBridge.shared load];
        UIViewController *native = GGNativeBridge.shared.controller;
        if (native && !native.parentViewController && !native.presentingViewController) [self.navigationController pushViewController:native animated:YES];
        else if (!native) [self message:@"Исходное меню DarkTik не обнаружено."];
    } else if ([identifier isEqual:@"guide"]) [self.navigationController pushViewController:[[GGGuide alloc] initWithCatalog:[[self allFeatures] arrayByAddingObjectsFromArray:GGCategories()]] animated:YES];
    else if ([identifier isEqual:@"exportTheme"]) [self exportTheme:anchor];
    else if ([identifier isEqual:@"importTheme"]) { UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.json"] inMode:UIDocumentPickerModeImport]; picker.delegate = self; [self presentViewController:picker animated:YES completion:nil]; }
    else if ([identifier isEqual:@"notificationArchive"]) [self.navigationController pushViewController:[STArchiveView new] animated:YES];
    else if ([identifier isEqual:@"collectNotifications"]) { if(GGFlag(@"archiveNotifications",NO)) {[STNotificationArchive.shared refreshDelivered];[self.navigationController pushViewController:[STArchiveView new] animated:YES];} else [self message:@"Сначала включите сохранение входящих уведомлений."]; }
    else if ([identifier isEqual:@"streakUsers"]) [self.navigationController pushViewController:[STStreaks new] animated:YES];
    else if ([identifier isEqual:@"welcome"]) STPresentWelcome(self,YES);
    else if ([identifier isEqual:@"openLink"]) [self openLink];
    else if ([identifier isEqual:@"lockNow"]) { if (![GGPrivacy.shared lockNow]) [self message:@"Сначала настройте код-пароль в настройках iOS."]; }
    else if ([identifier isEqual:@"clearClipboard"]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Очистить буфер обмена?" message:@"Текущее содержимое будет удалено." preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Очистить" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) { UIPasteboard.generalPasteboard.items = @[]; }]];
        [self presentViewController:alert animated:YES completion:nil];
    }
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
    NSDictionary *row = self.rows[indexPath.row];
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

#import "STNotificationArchive.h"
#import "GGConfig.h"
#import <UserNotifications/UserNotifications.h>
#import <objc/runtime.h>
#include <math.h>
#include <string.h>

static NSString *const STArchiveChanged=@"startok.archive.changed";
static char STArchiveDelegateKey;
@interface STNotificationArchive ()
@property(nonatomic,strong) dispatch_queue_t queue;
@property(nonatomic,strong) NSMutableArray<NSDictionary *> *entries;
@property(nonatomic,strong) NSURL *file;
@property(nonatomic,copy) NSString *storageError;
@property(nonatomic,strong) NSTimer *timer;
@property(nonatomic) BOOL started, readBlocked, dirty;
- (void)loadFromDisk;
- (void)capture:(UNNotification *)notification;
- (void)read:(void (^)(NSArray<NSDictionary *> *,NSString *))callback;
- (void)removeEntry:(NSString *)identifier;
@end
static void STObserveDelegate(id delegate) {
    if(!delegate) return;
    Class cls=object_getClass(delegate); if(!cls || cls==NSObject.class || objc_getAssociatedObject(cls,&STArchiveDelegateKey)) return;
    SEL selector=@selector(userNotificationCenter:willPresentNotification:withCompletionHandler:);
    Method method=class_getInstanceMethod(cls,selector);
    NSMethodSignature *signature=[delegate methodSignatureForSelector:selector];
    if(!method || !signature || signature.numberOfArguments!=5 || signature.methodReturnType[0]!='v') return;
    for(NSUInteger i=2;i<5;++i) if([signature getArgumentTypeAtIndex:i][0]!='@') return;
    IMP original=method_getImplementation(method);
    IMP replacement=imp_implementationWithBlock(^(id owner,UNUserNotificationCenter *center,UNNotification *note,void (^completion)(UNNotificationPresentationOptions)) {
        [STNotificationArchive.shared capture:note];
        ((void (*)(id,SEL,UNUserNotificationCenter *,UNNotification *,void (^)(UNNotificationPresentationOptions)))original)(owner,selector,center,note,completion);
    });
    if(!class_addMethod(cls,selector,replacement,method_getTypeEncoding(method))) class_replaceMethod(cls,selector,replacement,method_getTypeEncoding(method));
    objc_setAssociatedObject(cls,&STArchiveDelegateKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
@interface UNUserNotificationCenter (STArchive)
- (void)st_archiveSetDelegate:(id<UNUserNotificationCenterDelegate>)delegate;
@end
@implementation UNUserNotificationCenter (STArchive)
- (void)st_archiveSetDelegate:(id<UNUserNotificationCenterDelegate>)delegate { [self st_archiveSetDelegate:delegate]; STObserveDelegate(delegate); }
@end
@implementation STNotificationArchive
+ (instancetype)shared {
    static STNotificationArchive *value; static dispatch_once_t once;
    dispatch_once(&once,^{
        value=[STNotificationArchive new];value.queue=dispatch_queue_create("startok.notification.archive",DISPATCH_QUEUE_SERIAL);value.entries=[NSMutableArray array];
        NSURL *directory=[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
        value.file=[[directory URLByAppendingPathComponent:@"Startok" isDirectory:YES] URLByAppendingPathComponent:@"notifications.json"];
        dispatch_async(value.queue,^{[value loadFromDisk];});
    });return value;
}
- (void)loadFromDisk {
            NSDictionary *attributes=[NSFileManager.defaultManager attributesOfItemAtPath:self.file.path error:nil];
            if(!attributes) {if([NSFileManager.defaultManager fileExistsAtPath:self.file.path]) {self.readBlocked=YES;self.storageError=@"Архив сейчас недоступен. Разблокируйте устройство и повторите.";} return;}
            if([attributes fileSize]>2*1024*1024) {self.readBlocked=YES;self.storageError=@"Файл архива больше допустимых 2 МБ.";return;}
            NSData *data=[NSData dataWithContentsOfURL:self.file];
            id parsed=data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil]:nil;
            if(![parsed isKindOfClass:NSArray.class] || [parsed count]>200) {self.readBlocked=YES;self.storageError=@"Архив недоступен или повреждён. Исходный файл не изменён.";return;}
            NSMutableArray *loaded=[NSMutableArray array];
            for(id item in parsed) {
                if(![item isKindOfClass:NSDictionary.class] || ![item[@"id"] isKindOfClass:NSString.class] || [item[@"id"] length]>512 || ![item[@"title"] isKindOfClass:NSString.class] || [item[@"title"] length]>512 || ![item[@"body"] isKindOfClass:NSString.class] || [item[@"body"] length]>8192 || ![item[@"date"] isKindOfClass:NSNumber.class] || !isfinite([item[@"date"] doubleValue])) {self.readBlocked=YES;self.storageError=@"Некорректная запись архива. Исходный файл не изменён.";return;}
                [loaded addObject:item];
            }

            self.entries=loaded;self.storageError=nil;self.readBlocked=NO;
}
- (void)start {
    if(self.started) return;self.started=YES;
    Method original=class_getInstanceMethod(UNUserNotificationCenter.class,@selector(setDelegate:));
    Method replacement=class_getInstanceMethod(UNUserNotificationCenter.class,@selector(st_archiveSetDelegate:));
    if(original && replacement && strcmp(method_getTypeEncoding(original),method_getTypeEncoding(replacement))==0) method_exchangeImplementations(original,replacement);
    STObserveDelegate(UNUserNotificationCenter.currentNotificationCenter.delegate);
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:UIApplicationDidBecomeActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:GGThemeChangedNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:UIApplicationProtectedDataDidBecomeAvailable object:nil];
    self.timer=[NSTimer scheduledTimerWithTimeInterval:20 target:self selector:@selector(changed:) userInfo:nil repeats:YES];
    [self refreshDelivered];
}
- (void)changed:(id)sender {
    if([sender isKindOfClass:NSNotification.class] && [((NSNotification *)sender).name isEqual:UIApplicationProtectedDataDidBecomeAvailable]) dispatch_async(self.queue,^{if(self.readBlocked)[self loadFromDisk];if(self.dirty && !self.readBlocked)[self save];[self publish];});
    [self refreshDelivered];
}
- (void)refreshDelivered {
    if(!GGFlag(@"archiveNotifications",NO)) return;
    [UNUserNotificationCenter.currentNotificationCenter getDeliveredNotificationsWithCompletionHandler:^(NSArray<UNNotification *> *notes) {for(UNNotification *note in notes) [self capture:note];}];
}
- (void)publish { dispatch_async(dispatch_get_main_queue(),^{[NSNotificationCenter.defaultCenter postNotificationName:STArchiveChanged object:nil];}); }
- (void)save {
    if(self.readBlocked) return;
    self.dirty=YES;
    NSError *error=nil;NSURL *directory=self.file.URLByDeletingLastPathComponent;
    if(![NSFileManager.defaultManager createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:@{NSFileProtectionKey:NSFileProtectionComplete} error:&error]) {self.storageError=@"Не удалось создать защищённый каталог архива.";[self publish];return;}
    NSData *data=[NSJSONSerialization dataWithJSONObject:self.entries options:0 error:&error];
    while(data.length>2*1024*1024 && self.entries.count>1) {[self.entries removeLastObject];data=[NSJSONSerialization dataWithJSONObject:self.entries options:0 error:&error];}
    if(!data || ![data writeToURL:self.file options:NSDataWritingAtomic|NSDataWritingFileProtectionComplete error:&error]) self.storageError=@"Не удалось сохранить архив. Данные в памяти ещё не сохранены на диск.";
    else {self.dirty=NO;self.storageError=nil;[self.file setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];}
    [self publish];
}
- (void)capture:(UNNotification *)notification {
    if(!GGFlag(@"archiveNotifications",NO) || ![notification isKindOfClass:UNNotification.class]) return;
    NSString *title=notification.request.content.title ?: @"",*body=notification.request.content.body ?: @"",*request=notification.request.identifier ?: @"";
    if((!title.length && !body.length) || title.length>512 || body.length>8192 || request.length>400) return;
    NSTimeInterval date=notification.date.timeIntervalSince1970;if(!isfinite(date)) return;
    NSDictionary *entry=@{@"id":[NSString stringWithFormat:@"%@-%.3f",request,date],@"title":title,@"body":body,@"date":@(date)};
    dispatch_async(self.queue,^{
        // Never replace an unreadable on-disk archive with a partial reconstruction.
        if(self.readBlocked) return;
        for(NSDictionary *saved in self.entries) if([saved[@"id"] isEqual:entry[@"id"]]) {if(self.dirty)[self save];return;}
        [self.entries addObject:entry];
        [self.entries sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){return [b[@"date"] compare:a[@"date"]];}];
        while(self.entries.count>200)[self.entries removeLastObject];[self save];
    });
}
- (void)read:(void (^)(NSArray<NSDictionary *> *,NSString *))callback {dispatch_async(self.queue,^{NSArray *entries=[self.entries copy];NSString *error=self.storageError;dispatch_async(dispatch_get_main_queue(),^{callback(entries,error);});});}
- (void)removeEntry:(NSString *)identifier {dispatch_async(self.queue,^{if(identifier){NSIndexSet *indexes=[self.entries indexesOfObjectsPassingTest:^BOOL(NSDictionary *entry,NSUInteger index,BOOL *stop){return [entry[@"id"] isEqual:identifier];}];[self.entries removeObjectsAtIndexes:indexes];}else{[self.entries removeAllObjects];self.readBlocked=NO;}[self save];});}
@end

@interface STArchiveView () <UISearchBarDelegate>
@property(nonatomic,strong) NSArray<NSDictionary *> *allEntries,*rows;
@property(nonatomic,strong) UISearchBar *search;
@property(nonatomic,copy) NSString *error;
@end
@implementation STArchiveView
- (void)viewDidLoad {
    [super viewDidLoad];self.title=@"Архив уведомлений";
    if(@available(iOS 13.0,*))self.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    self.tableView.backgroundColor=[UIColor colorWithRed:0.07 green:0.13 blue:0.19 alpha:1];self.tableView.rowHeight=116;
    self.search=[[UISearchBar alloc] initWithFrame:CGRectMake(0,0,self.tableView.bounds.size.width,52)];self.search.delegate=self;self.search.placeholder=@"Поиск по сохранённому тексту";self.search.searchBarStyle=UISearchBarStyleMinimal;self.tableView.tableHeaderView=self.search;
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"Очистить" style:UIBarButtonItemStylePlain target:self action:@selector(clear)];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(archiveChanged:) name:STArchiveChanged object:nil];[self reload];
}
- (void)dealloc {[NSNotificationCenter.defaultCenter removeObserver:self];}
- (void)archiveChanged:(NSNotification *)notification {[self reload];}
- (void)reload {__weak STArchiveView *weakSelf=self;[STNotificationArchive.shared read:^(NSArray *entries,NSString *error){STArchiveView *owner=weakSelf;if(!owner)return;owner.allEntries=entries;owner.error=error;[owner filter];}];}
- (void)filter {NSString *query=self.search.text;NSMutableArray *rows=[NSMutableArray array];for(NSDictionary *entry in self.allEntries){NSString *text=[NSString stringWithFormat:@"%@ %@",entry[@"title"],entry[@"body"]];if(!query.length || [text rangeOfString:query options:NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch].location!=NSNotFound)[rows addObject:entry];}self.rows=rows;[self.tableView reloadData];}
- (void)searchBar:(UISearchBar *)bar textDidChange:(NSString *)text {[self filter];}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {return self.rows.count;}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {return self.error ?: @"Сохраняются только полученные текстовые уведомления при включённом архиве, до 200 записей / 2 МБ. Самые старые копии удаляются при переполнении. Это копии уведомлений, а не полная переписка. Старые удалённые сообщения не восстанавливаются. Уведомления должны быть разрешены для TikTok. Данные не отправляются из модуля.";}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *entry=self.rows[indexPath.row];UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];cell.backgroundColor=[UIColor colorWithRed:0.035 green:0.085 blue:0.13 alpha:1];
    cell.textLabel.text=[entry[@"title"] length] ? entry[@"title"]:@"Уведомление";cell.textLabel.textColor=UIColor.whiteColor;cell.textLabel.numberOfLines=1;
    cell.detailTextLabel.text=entry[@"body"];cell.detailTextLabel.textColor=[UIColor colorWithWhite:0.74 alpha:1];cell.detailTextLabel.numberOfLines=4;cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];NSDictionary *entry=self.rows[indexPath.row];
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:entry[@"title"] message:entry[@"body"] preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Скопировать текст" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){UIPasteboard.generalPasteboard.string=entry[@"body"];}]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Готово" style:UIAlertActionStyleCancel handler:nil]];[self presentViewController:alert animated:YES completion:nil];
}
- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {if(style==UITableViewCellEditingStyleDelete)[STNotificationArchive.shared removeEntry:self.rows[indexPath.row][@"id"]];}
- (void)clear {UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"Удалить локальный архив?" message:@"Сообщения в TikTok не изменятся." preferredStyle:UIAlertControllerStyleAlert];[alert addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];[alert addAction:[UIAlertAction actionWithTitle:@"Очистить" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action){[STNotificationArchive.shared removeEntry:nil];}]];[self presentViewController:alert animated:YES completion:nil];}
@end

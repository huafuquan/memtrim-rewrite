#import <UIKit/UIKit.h>
#import <spawn.h>
#import <sys/wait.h>
#import <unistd.h>
#import <errno.h>
#import <signal.h>
#import <notify.h>
#import <string.h>
// Preferences provides PSViewController at runtime. The SDK intentionally has no private headers.
@interface PSViewController : UIViewController
@end
@interface MTRewritePreferences : PSViewController <UITableViewDataSource, UITableViewDelegate>
@property(nonatomic,strong) UITableView *tableView;
@property(nonatomic) BOOL mtBusy;
@property(nonatomic) pid_t mtChild;
@property(nonatomic,copy) NSString *mtStatus;
@end
@implementation MTRewritePreferences
- (void)viewDidLoad {
    [super viewDidLoad]; self.title=@"MemTrim"; self.mtStatus=@"实验性优化：先保存工作。压力可能触发 Jetsam；完成不代表内存净增加。";
    self.tableView=[[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.translatesAutoresizingMaskIntoConstraints=NO; self.tableView.delegate=self; self.tableView.dataSource=self;
    self.tableView.rowHeight=UITableViewAutomaticDimension; self.tableView.estimatedRowHeight=52;
    [self.view addSubview:self.tableView];
    [NSLayoutConstraint activateConstraints:@[[self.tableView.topAnchor constraintEqualToAnchor:self.view.topAnchor],[self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],[self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],[self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor]]];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { (void)tableView; return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { (void)tableView; return section==0?3:1; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { (void)tableView; return section==0?@"手动优化":@"执行结果"; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section { (void)tableView; return section==0?@"SB 优化先等待 SpringBoard 缓存处理确认，再执行有界压力轮次。锁屏自动优化暂未提供。":@"0.1.3 · 独立重写 · 真机兼容性未验证"; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    (void)tableView; UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.textLabel.numberOfLines=0;
    if(indexPath.section==0) { cell.textLabel.text=@[@"内存优化",@"深度优化",@"SB 优化"][indexPath.row]; cell.textLabel.textColor=self.mtBusy?UIColor.secondaryLabelColor:self.view.tintColor; cell.userInteractionEnabled=!self.mtBusy; }
    else { cell.textLabel.text=self.mtStatus; cell.selectionStyle=UITableViewCellSelectionStyleNone; }
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES]; if(indexPath.section!=0 || self.mtBusy)return;
    NSString *mode=@[@"normal",@"deep",@"sb"][indexPath.row];
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"确认执行？" message:@"请先保存工作。压力可能导致其他应用被系统终止；不会保证净回收收益。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak MTRewritePreferences *weakSelf=self;
    [alert addAction:[UIAlertAction actionWithTitle:@"执行" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action){ [weakSelf mtRun:mode]; }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)mtCancel { notify_post("com.memtrim.rewrite.cancel");if(self.mtChild>1)kill(self.mtChild,SIGTERM);self.mtStatus=@"已请求取消，等待释放持有页……";[self.tableView reloadData]; }
- (void)mtRun:(NSString *)mode {
    if(self.mtBusy)return; self.mtBusy=YES;
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"取消" style:UIBarButtonItemStylePlain target:self action:@selector(mtCancel)]; self.mtStatus=@"正在执行，请勿重复操作……"; [self.tableView reloadData];
    // Resolve relative to the loaded bundle, not /var/jb or a guessed .jbroot directory.
    NSString *bundle=[NSBundle bundleForClass:self.class].bundlePath;
    NSString *root=[[[bundle stringByDeletingLastPathComponent] stringByDeletingLastPathComponent] stringByDeletingLastPathComponent];
    NSString *helper=[root stringByAppendingPathComponent:@"usr/libexec/memtrim-rewrite-helper"];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        NSString *result=nil; int descriptors[2];
        if(pipe(descriptors)!=0) result=@"失败：无法创建结果管道。";
        else {
            posix_spawn_file_actions_t actions; posix_spawn_file_actions_init(&actions);
            posix_spawn_file_actions_adddup2(&actions,descriptors[1],STDOUT_FILENO);
            posix_spawn_file_actions_adddup2(&actions,descriptors[1],STDERR_FILENO);
            posix_spawn_file_actions_addclose(&actions,descriptors[0]);
            posix_spawn_file_actions_addclose(&actions,descriptors[1]);
            char *args[]={(char *)helper.fileSystemRepresentation,(char *)mode.UTF8String,NULL};
            char *env[]={"PATH=/usr/bin:/bin","LANG=C",NULL}; pid_t pid=0;
            int error=posix_spawn(&pid,args[0],&actions,NULL,args,env);
            posix_spawn_file_actions_destroy(&actions); close(descriptors[1]);
            if(error) { close(descriptors[0]); result=[NSString stringWithFormat:@"启动失败：%s (%d)。请检查 RootHide 转换、trust、helper 权限与沙盒限制。",strerror(error),error]; }
            else {
                self.mtChild=pid;
                NSMutableData *data=[NSMutableData data]; char bytes[1024]; ssize_t count;
                while((count=read(descriptors[0],bytes,sizeof(bytes)))!=0) { if(count<0){if(errno==EINTR)continue;break;} if(data.length<16384)[data appendBytes:bytes length:(NSUInteger)count]; }
                close(descriptors[0]); int status=0; pid_t reaped; do {reaped=waitpid(pid,&status,0);}while(reaped<0 && errno==EINTR);
                NSString *output=[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]?:@"无有效输出";
                if(reaped<0)result=@"失败：无法取得子进程退出状态。";
                else if(WIFEXITED(status)) {
                    NSDictionary *report=[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
                    if([report isKindOfClass:NSDictionary.class] && report[@"touched_bytes"]) {
                        double mib=[report[@"peak_held_bytes"] doubleValue]/1048576.0;
                        NSString *outcome=report[@"outcome"]?:@"unknown";
                        NSMutableString *details=[NSMutableString string];
                        for(NSDictionary *round in report[@"rounds"]){[details appendFormat:@"第 %@ 轮：%@ 块，停止 %@；下一轮 %@\n",round[@"round"],round[@"blocks"],round[@"stop"],round[@"next_round_gate"]?:@"不适用/无恢复"] ;}
                        result=[NSString stringWithFormat:@"%@ · 峰值持有 %.1f MiB\n计划 %@ 轮 / 进入 %@ / 实际分配 %@ / 完整 %@\n%@停止：%@ · 页写入：%@\n退出码 %d 不证明净释放。未进入不等于第二轮中断。\n%@",outcome,mib,report[@"planned_rounds"],report[@"attempted_rounds"],report[@"worked_rounds"],report[@"completed_rounds"],details,report[@"stop"],report[@"page_write_count"],WEXITSTATUS(status),output];
                    } else result=[NSString stringWithFormat:@"未取得有效压力报告（退出 %d）\n%@",WEXITSTATUS(status),output];
                }
                else result=[NSString stringWithFormat:@"未完成/失败：%@ %d\n%@\n2=不可用，3=低内存跳过，4=SB超时，75=忙/锁不可用，77=权限不正确。",WIFEXITED(status)?@"退出码":@"信号",WIFEXITED(status)?WEXITSTATUS(status):WTERMSIG(status),output];
            }
        }
        dispatch_async(dispatch_get_main_queue(),^{ self.mtChild=0;self.navigationItem.rightBarButtonItem=nil;self.mtStatus=result; self.mtBusy=NO; [self.tableView reloadData]; });
    });
}
@end

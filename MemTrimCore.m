// Independent implementation. No original code or binary is linked.
#import <Foundation/Foundation.h>
#import <mach/mach.h>
#import <malloc/malloc.h>
#import <notify.h>
#import <sys/file.h>
#import <sys/stat.h>
#import <fcntl.h>
#import <unistd.h>
#import <errno.h>
#import <string.h>
#import <time.h>
#import <grp.h>
#import <signal.h>
#import "PressureRuntime.inc"
int main(int argc,char **argv) { @autoreleasepool {
    if(argc!=2 || (strcmp(argv[1],"normal") && strcmp(argv[1],"deep") && strcmp(argv[1],"sb"))) {fprintf(stderr,"usage: memtrim-rewrite normal|deep|sb\n");return 64;}
#ifdef MT_RESTRICTED_HELPER
    // No exec, shell, paths, options, environment or caller-supplied code is consumed.
    // Kernel setuid on the root-owned 4755 helper is the only elevation boundary.
    if(getuid()!=0 && getuid()!=501) {fprintf(stderr,"caller must be root or mobile\n");return 77;}
    if(geteuid()!=0 || setgroups(0,NULL)!=0 || setgid(0)!=0 || setuid(0)!=0) {fprintf(stderr,"root helper elevation unavailable\n");return 77;}
    alarm(65); // Hard lifetime backstop; soft deadline releases allocations first.
#endif
    // Same user and root share one lock. /var/run is deliberately not writable by arbitrary apps.
    if(geteuid()!=0) {fprintf(stderr,"run as root on an authorized jailbroken device\n");return 77;}
    int fd=open("/var/run/memtrim-rewrite.lock",O_CREAT|O_RDWR|O_NOFOLLOW,0600);
    struct stat lockStat={0};
    if(fd<0 || fstat(fd,&lockStat)!=0 || !S_ISREG(lockStat.st_mode) || lockStat.st_uid!=0 || lockStat.st_nlink!=1 || (lockStat.st_mode&0077) || flock(fd,LOCK_EX|LOCK_NB)) {fprintf(stderr,"busy or lock unavailable\n");if(fd>=0)close(fd);return 75;}
    signal(SIGTERM,MTSignal);signal(SIGINT,MTSignal);signal(SIGALRM,MTSignal);
    alarm(65);
    int cancelToken=-1;
    notify_register_dispatch("com.memtrim.rewrite.cancel",&cancelToken,dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^(int t){(void)t;MTCancelled=SIGTERM;});
    int result=0;
    if(!strcmp(argv[1],"sb")) {
        if(MTSBRequest(NO))result=MTPressure(NO,@"sb",YES);
        else {result=4;MTJSON(@{@"mode":@"sb",@"outcome":@"no-work",@"stop":@"sb-ack-failed",@"sb_acknowledged":@NO,@"net_release_proven":@NO});}
    } else result=MTPressure(!strcmp(argv[1],"deep"),@(argv[1]),NO);
    close(fd);return result;
} }

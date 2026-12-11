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
static uint64_t MTFree(void) {
    mach_port_t host = mach_host_self(); vm_statistics64_data_t s = {0};
    mach_msg_type_number_t n = HOST_VM_INFO64_COUNT; vm_size_t page = 0;
    kern_return_t a=host_page_size(host,&page), b=host_statistics64(host,HOST_VM_INFO64,(host_info64_t)&s,&n);
    mach_port_deallocate(mach_task_self(),host);
    return a==KERN_SUCCESS && b==KERN_SUCCESS ? (uint64_t)s.free_count*page : 0;
}
static double MTNow(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC,&t); return t.tv_sec+t.tv_nsec/1e9; }
static int MTPressure(BOOL deep) {
    // Intentionally conservative: no memorystatus limit elevation and no victim selection.
    uint64_t before=MTFree(); if (!before) { fprintf(stderr,"host statistics unavailable\n");return 2; }
    const size_t block=deep?3*1024*1024:7*1024*1024;
    const uint64_t reserve=256ULL*1024*1024;
    uint64_t cap=MIN(before/4,(deep?384ULL:192ULL)*1024*1024);
    if (before<=reserve+block) { fprintf(stderr,"insufficient free pages; skipped\n");return 3; }
    cap=MIN(cap,before-reserve); void *chunks[128]={0}; size_t peak=0; int stop=0;
    dispatch_source_t pressure=dispatch_source_create(DISPATCH_SOURCE_TYPE_MEMORYPRESSURE,0,DISPATCH_MEMORYPRESSURE_WARN|DISPATCH_MEMORYPRESSURE_CRITICAL,dispatch_get_global_queue(QOS_CLASS_UTILITY,0));
    if(!pressure) { fprintf(stderr,"pressure monitor unavailable\n");return 2; }
    __block int pressured=0; dispatch_source_set_event_handler(pressure,^{__atomic_store_n(&pressured,1,__ATOMIC_RELEASE);});dispatch_resume(pressure);
    double deadline=MTNow()+6.0; unsigned rounds=deep?2:1;
    for(unsigned r=0;r<rounds && !stop;r++) {
        size_t count=0,total=0;
        while(count<128 && total+block<=cap) {
            uint64_t avail=MTFree();
            if(!avail || avail<reserve+block || __atomic_load_n(&pressured,__ATOMIC_ACQUIRE) || MTNow()>deadline) {stop=1;break;}
            void *p=malloc(block); if(!p) {stop=2;break;}
            // Volatile page writes cannot be optimized away; commit physical pages.
            volatile unsigned char *v=p; size_t page=(size_t)getpagesize();
            for(size_t i=0;i<block;i+=page) v[i]=0;
            chunks[count++]=p; total+=block; peak=MAX(peak,total);
        }
        for(size_t i=0;i<count;i++) {free(chunks[i]);chunks[i]=NULL;}
        malloc_zone_pressure_relief(NULL,0);
    }
    dispatch_source_cancel(pressure);
    uint64_t after=MTFree();
    printf("{\"mode\":\"%s\",\"free_before\":%llu,\"free_after\":%llu,\"peak_allocated\":%zu,\"stop\":%d,\"guaranteed_gain\":false}\n",deep?"deep":"normal",(unsigned long long)before,(unsigned long long)after,peak,stop);
    return peak?0:3;
}
int main(int argc,char **argv) { @autoreleasepool {
    if(argc!=2 || (strcmp(argv[1],"normal") && strcmp(argv[1],"deep") && strcmp(argv[1],"sb"))) {fprintf(stderr,"usage: memtrim-rewrite normal|deep|sb\n");return 64;}
#ifdef MT_RESTRICTED_HELPER
    // No exec, shell, paths, options, environment or caller-supplied code is consumed.
    // Kernel setuid on the root-owned 4755 helper is the only elevation boundary.
    if(getuid()!=0 && getuid()!=501) {fprintf(stderr,"caller must be root or mobile\n");return 77;}
    if(geteuid()!=0 || setgroups(0,NULL)!=0 || setgid(0)!=0 || setuid(0)!=0) {fprintf(stderr,"root helper elevation unavailable\n");return 77;}
    alarm(20); // Bounded lifetime, including a stalled SB acknowledgement.
#endif
    // Same user and root share one lock. /var/run is deliberately not writable by arbitrary apps.
    if(geteuid()!=0) {fprintf(stderr,"run as root on an authorized jailbroken device\n");return 77;}
    int fd=open("/var/run/memtrim-rewrite.lock",O_CREAT|O_RDWR|O_NOFOLLOW,0600);
    struct stat lockStat={0};
    if(fd<0 || fstat(fd,&lockStat)!=0 || !S_ISREG(lockStat.st_mode) || lockStat.st_uid!=0 || lockStat.st_nlink!=1 || (lockStat.st_mode&0077) || flock(fd,LOCK_EX|LOCK_NB)) {fprintf(stderr,"busy or lock unavailable\n");if(fd>=0)close(fd);return 75;}
    int result=0;
    if(!strcmp(argv[1],"sb")) {
        int token=-1; const char *ack="com.memtrim.rewrite.sb.ack";
        if(notify_register_check(ack,&token)!=NOTIFY_STATUS_OK) {close(fd);return 2;}
        uint64_t old=0,current=0; notify_get_state(token,&old);
        dispatch_semaphore_t sem=dispatch_semaphore_create(0); int done=-1;
        if(notify_register_dispatch(ack,&done,dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^(int t){uint64_t s=0;if(notify_get_state(t,&s)==NOTIFY_STATUS_OK && s!=old)dispatch_semaphore_signal(sem);})!=NOTIFY_STATUS_OK) {notify_cancel(token);close(fd);return 2;}
        // Recheck after listener registration prevents a lost completion race.
        if(notify_post("com.memtrim.rewrite.sb.request")!=NOTIFY_STATUS_OK) result=2;
        else if(dispatch_semaphore_wait(sem,dispatch_time(DISPATCH_TIME_NOW,10*NSEC_PER_SEC))) result=4;
        notify_get_state(token,&current); notify_cancel(done);notify_cancel(token);
        printf("{\"mode\":\"sb\",\"acknowledged\":%s,\"status\":%d}\n",result?"false":"true",result);
    } else result=MTPressure(!strcmp(argv[1],"deep"));
    close(fd);return result;
} }

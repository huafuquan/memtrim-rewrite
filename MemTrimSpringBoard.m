#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <malloc/malloc.h>
#import <notify.h>
#import <dlfcn.h>
#import <limits.h>
#import <time.h>
// Deliberately SpringBoard-only. No hooks, background app termination or respring.
__attribute__((constructor)) static void MTInstall(void) {
    @autoreleasepool {
        if(![[NSProcessInfo processInfo].processName isEqualToString:@"SpringBoard"]) return;
        static int request=-1,ack=-1;
        if(notify_register_check("com.memtrim.rewrite.sb.ack",&ack)!=NOTIFY_STATUS_OK) return;
        uint32_t status=notify_register_dispatch("com.memtrim.rewrite.sb.request",&request,dispatch_get_main_queue(),^(int token){
            (void)token;
            @autoreleasepool {
                @try {
                    [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationDidReceiveMemoryWarningNotification object:[UIApplication sharedApplication]];
                    [[NSURLCache sharedURLCache] removeAllCachedResponses];
                    int (*releaseSQLite)(int)=dlsym(RTLD_DEFAULT,"sqlite3_release_memory");
                    if(releaseSQLite) releaseSQLite(INT_MAX);
                    malloc_zone_pressure_relief(NULL,0);
                    struct timespec ts; clock_gettime(CLOCK_MONOTONIC,&ts);
                    uint64_t stamp=(uint64_t)ts.tv_sec*1000000000ULL+ts.tv_nsec;
                    if(notify_set_state(ack,stamp)==NOTIFY_STATUS_OK) notify_post("com.memtrim.rewrite.sb.ack");
                } @catch(NSException *e) {
                    NSLog(@"[MemTrimRewrite] SB cache relief exception: %@",e.name);
                    // No completion acknowledgement on failure.
                }
            }
        });
        if(status!=NOTIFY_STATUS_OK) {notify_cancel(ack);ack=-1;}
    }
}

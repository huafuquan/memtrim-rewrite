#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <malloc/malloc.h>
#import <notify.h>
#import <dlfcn.h>
#import <limits.h>
#import <time.h>
static void MTCachePhase(BOOL initial,int ack){
 @autoreleasepool {@try {
  if(initial)[[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationDidReceiveMemoryWarningNotification object:[UIApplication sharedApplication]];
  [[NSURLCache sharedURLCache] removeAllCachedResponses];
  int (*releaseSQLite)(int)=dlsym(RTLD_DEFAULT,"sqlite3_release_memory");if(releaseSQLite)releaseSQLite(INT_MAX);
  malloc_zone_pressure_relief(NULL,0);
  struct timespec ts;clock_gettime(CLOCK_MONOTONIC,&ts);uint64_t stamp=(uint64_t)ts.tv_sec*1000000000ULL+ts.tv_nsec;
  // State is set only after all handlers returned; not a guarantee of reclaimed bytes.
  notify_set_state(ack,stamp);
 }@catch(NSException *e){NSLog(@"[MemTrimRewrite] SB phase failed: %@",e.name);}}
}
__attribute__((constructor)) static void MTInstall(void){@autoreleasepool {
 if(![[NSProcessInfo processInfo].processName isEqualToString:@"SpringBoard"])return;
 static int initialRequest=-1,initialAck=-1,finalRequest=-1,finalAck=-1;
 if(notify_register_check("com.memtrim.rewrite.sb.ack",&initialAck)==NOTIFY_STATUS_OK)
  notify_register_dispatch("com.memtrim.rewrite.sb.request",&initialRequest,dispatch_get_main_queue(),^(int t){(void)t;MTCachePhase(YES,initialAck);});
 if(notify_register_check("com.memtrim.rewrite.sb.final.ack",&finalAck)==NOTIFY_STATUS_OK)
  notify_register_dispatch("com.memtrim.rewrite.sb.final.request",&finalRequest,dispatch_get_main_queue(),^(int t){(void)t;MTCachePhase(NO,finalAck);});
}}

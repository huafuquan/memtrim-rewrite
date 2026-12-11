#import <sys/sysctl.h>
#import <dlfcn.h>
#import <math.h>
#import "PressurePlan.h"
#import "RoundPolicy.h"
static volatile sig_atomic_t MTCancelled=0;
static void MTSignal(int s){MTCancelled=s;if(s==SIGALRM){signal(SIGALRM,SIG_DFL);alarm(5);}}
static double MTNow(void){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec+t.tv_nsec/1e9;}
typedef int (*MTMemoryStatus)(uint32_t,int32_t,uint32_t,void *,size_t);
static uint64_t MTPrepare(uint64_t target,int *error){
 MTMemoryStatus fn=(MTMemoryStatus)dlsym(RTLD_DEFAULT,"memorystatus_control");
 if(!fn){*error=ENOSYS;return 0;}int32_t v[4]={0};
 int q=fn(8,getpid(),0,v,sizeof(v));uint64_t old=0;
 if(!q&&v[0]>0&&v[2]>0)old=(uint64_t)MIN(v[0],v[2])*MT_MIB;
 if(old>=target)return old;
 int32_t mb=(int32_t)((target+MT_MIB-1)/MT_MIB);int32_t props[4]={mb,1,mb,1};
 if(fn(7,getpid(),0,props,sizeof(props))){*error=errno?errno:EIO;return old;}
 memset(v,0,sizeof(v));if(fn(8,getpid(),0,v,sizeof(v))||v[0]<1||v[2]<1){*error=errno?errno:EIO;return old;}
 uint64_t actual=(uint64_t)MIN(v[0],v[2])*MT_MIB;if(actual<target)*error=ERANGE;return actual;
}
static BOOL MTSample(MTSnapshot *s){
 vm_statistics64_data_t v={0};mach_msg_type_number_t n=HOST_VM_INFO64_COUNT;
 mach_port_t h=mach_host_self();vm_size_t page=0;
 kern_return_t a=host_page_size(h,&page),b=host_statistics64(h,HOST_VM_INFO64,(host_info64_t)&v,&n);
 mach_port_deallocate(mach_task_self(),h);if(a||b)return NO;
 task_vm_info_data_t t={0};n=TASK_VM_INFO_COUNT;
 if(task_info(mach_task_self(),TASK_VM_INFO,(task_info_t)&t,&n))return NO;
 s->free=(uint64_t)v.free_count*page;s->compressor=(uint64_t)v.compressor_page_count*page;
 s->footprint=t.phys_footprint;s->resident=t.resident_size;
 size_t (*available)(void)=(size_t(*)(void))dlsym(RTLD_DEFAULT,"os_proc_available_memory");
 s->available=available?available():0;return YES;
}
static NSDictionary *MTSnapshotJSON(MTSnapshot s,BOOL valid){return @{ @"valid":@(valid),@"physical":@(s.physical),@"free":@(s.free),@"compressor":@(s.compressor),@"footprint":@(s.footprint),@"resident":@(s.resident),@"process_available":@(s.available),@"worker_limit":@(s.limit)};}
static void MTJSON(NSDictionary *d){NSData *j=[NSJSONSerialization dataWithJSONObject:d options:0 error:NULL];if(j){fwrite(j.bytes,1,j.length,stdout);fputc('\n',stdout);fflush(stdout);}}
static const char *MTCheck(pid_t parent,double deadline,unsigned long bits){
 if(MTCancelled)return "cancelled";if(getppid()!=parent)return "parent-changed";
 if(MTNow()>=deadline)return "deadline";
 // WARN is recorded, not an immediate stop. CRITICAL remains a deliberate safety stop.
 if(bits&DISPATCH_MEMORYPRESSURE_CRITICAL)return "critical-pressure";return NULL;
}
#import "SBProtocol.inc"
static int MTPressure(BOOL deep,NSString *mode,BOOL sbAck){
 double start=MTNow(),deadline=start+45.0;pid_t parent=getppid();
 MTSnapshot s={0};size_t len=sizeof(s.physical);sysctlbyname("hw.memsize",&s.physical,&len,NULL,0);
 s.os=(unsigned)[NSProcessInfo processInfo].operatingSystemVersion.majorVersion;
 char model[64]={0};len=sizeof(model);sysctlbyname("hw.machine",model,&len,NULL,0);
 if(!strcmp(model,"iPhone14,7"))s.percent=50;
 if(!strcmp(model,"iPad13,4")||!strcmp(model,"iPad14,3"))s.percent=38;
 int limitError=0;s.limit=MTPrepare(MTLimitTarget(s.physical,s.os),&limitError);
 BOOL initialOK=MTSample(&s);MTSnapshot before=s;
 MTPlan plan=MTMakePlan(s,deep);
 // Evidence-backed post-plan bounded headroom top-up, always current PID.
 if(plan.blocks&&s.limit){uint64_t ceiling=(s.physical/100*85)&~(MT_MIB-1);uint64_t spare=MTSub(MTSub(MTHeadroom(s),plan.bytes),64*MT_MIB);
  if(spare<16*MT_MIB&&ceiling>s.limit)s.limit=MTPrepare(s.limit+MTMin(16*MT_MIB-spare,ceiling-s.limit),&limitError);
 }
 __block unsigned long pressureBits=0;dispatch_source_t pressure=dispatch_source_create(DISPATCH_SOURCE_TYPE_MEMORYPRESSURE,0,DISPATCH_MEMORYPRESSURE_NORMAL|DISPATCH_MEMORYPRESSURE_WARN|DISPATCH_MEMORYPRESSURE_CRITICAL,dispatch_get_global_queue(QOS_CLASS_UTILITY,0));
 if(pressure){dispatch_source_set_event_handler(pressure,^{__atomic_fetch_or(&pressureBits,dispatch_source_get_data(pressure),__ATOMIC_RELAXED);});dispatch_resume(pressure);}
 const char *stop=!initialOK?"snapshot-failed":(!pressure?"monitor-unavailable":(!plan.blocks?"zero-plan":NULL));
 uint64_t peak=0,touched=0,pages=0,peakFootprint=s.footprint,peakResident=s.resident;double waited=0;
 NSMutableArray *rounds=[NSMutableArray array];size_t page=(size_t)getpagesize();
 for(unsigned r=0;r<plan.rounds&&!stop;r++){
  void **chunks=calloc((size_t)plan.blocks,sizeof(void*));if(!chunks){stop="pointer-table-failed";break;}
  uint64_t count=0;double roundStart=MTNow(),waitBefore=waited;
  while(count<plan.blocks&&!stop){
   stop=MTCheck(parent,deadline,__atomic_load_n(&pressureBits,__ATOMIC_RELAXED));if(stop)break;
   if(!MTSample(&s)){stop="snapshot-failed";break;}
   peakFootprint=MAX(peakFootprint,s.footprint);peakResident=MAX(peakResident,s.resident);
   if(MTHeadroom(s)<plan.block+64*MT_MIB){stop="allocation-boundary";break;}
   if(s.free<8*MT_MIB){double window=MTNow()+1.25;
    while(s.free<plan.block+8*MT_MIB&&!stop){
     stop=MTCheck(parent,deadline,__atomic_load_n(&pressureBits,__ATOMIC_RELAXED));if(stop)break;
     if(MTHeadroom(s)<plan.block+64*MT_MIB){stop="low-free-wait-boundary";break;}
     double allowance=MTWaitAllowance(waited,MTNow(),window,deadline);
     if(allowance<=0){stop="low-free-wait-budget";break;}
     double a=MTNow();usleep((useconds_t)MAX(1.0,MIN(10000.0,allowance*1e6)));waited+=MTNow()-a;
     if(!MTSample(&s))stop="snapshot-failed";
    }
   }
   if(stop)break;
   void *p=malloc((size_t)plan.block);if(!p){stop="allocation-failed";break;}
   chunks[count++]=p;volatile unsigned char *v=p;
   for(size_t i=0;i<plan.block;i+=page){v[i]=(unsigned char)(1+((i/page+count+r)%251));pages++;}
   touched+=plan.block;peak=MAX(peak,count*plan.block);
   if(!MTSample(&s)){stop="snapshot-failed";break;}
   peakFootprint=MAX(peakFootprint,s.footprint);peakResident=MAX(peakResident,s.resident);
   double until=MTNow()+plan.pause;while(MTNow()<until&&!stop){stop=MTCheck(parent,deadline,__atomic_load_n(&pressureBits,__ATOMIC_RELAXED));if(!stop)usleep(1000);}
  }
  if(!stop){if(!MTSample(&s))stop="snapshot-failed";else if(MTHeadroom(s)<64*MT_MIB)stop="round-peak";}
  MTSnapshot roundPeak=s;
  MTReleaseRound(chunks,count);malloc_zone_pressure_relief(NULL,0);
  const char *roundStop=stop;
  NSMutableDictionary *entry=[@{@"round":@(r+1),@"held_bytes":@(count*plan.block),@"blocks":@(count),@"duration":@(MTNow()-roundStart),@"stop":roundStop?@(roundStop):@"round-complete",@"low_free_wait_seconds":@(waited-waitBefore),@"released_blocks":@(count),@"before_release":MTSnapshotJSON(roundPeak,YES)} mutableCopy];
  [rounds addObject:entry];
  if(r+1<plan.rounds && MTRetryableRound(roundStop,count)){
   double recoveryStart=MTNow(),end=MIN(deadline,recoveryStart+MT_RECOVERY_WINDOW);
   const char *gate=NULL;BOOL recovered=NO,valid=NO;
   for(;;){
    gate=MTCheck(parent,deadline,__atomic_load_n(&pressureBits,__ATOMIC_RELAXED));
    valid=gate?NO:MTSample(&s);
    int decision=MTRecoveryDecision(gate,valid,s.free,MTHeadroom(s),plan.block,MTNow(),end);
    if(decision>0){recovered=YES;break;}
    if(decision<0){if(!gate)gate=!valid?"snapshot-failed":(MTHeadroom(s)<plan.block+64*MT_MIB?"recovery-headroom-timeout":"recovery-low-free-timeout");break;}
    usleep(10000);
   }
   entry[@"recovery_seconds"]=@(MTNow()-recoveryStart);
   entry[@"after_release"]=MTSnapshotJSON(s,valid);
   entry[@"next_round_gate"]=recovered?@"admitted":@(gate);
   stop=recovered?NULL:gate;
  }
 }
 if(pressure){dispatch_source_cancel(pressure);}
 BOOL sbFinal=![mode isEqualToString:@"sb"]||MTSBRequest(YES);
 if(!sbFinal&&!stop)stop="sb-final-ack-failed";
 BOOL afterOK=MTSample(&s);
 unsigned worked=0,completed=0;for(NSDictionary *round in rounds){if([round[@"blocks"] unsignedLongLongValue])worked++;if([round[@"stop"] isEqual:@"round-complete"])completed++;}
 NSString *reason=stop?@(stop):(completed<plan.rounds?@"rounds-finished-with-truncation":@"plan-complete");
 NSString *outcome=!touched?@"no-work":((stop||completed<plan.rounds)?@"partial":@"executed");
 MTJSON(@{@"version":@"0.1.3",@"attempted_rounds":@(rounds.count),@"worked_rounds":@(worked),@"completed_rounds":@(completed),@"not_entered_rounds":@(plan.rounds-rounds.count),@"low_free_budget_scope":@"run",@"low_free_budget_seconds":@(MT_LOW_FREE_BUDGET),@"recovery_window_seconds":@(MT_RECOVERY_WINDOW),@"mode":mode,@"outcome":outcome,@"stop":reason,@"sb_acknowledged":@(sbAck),@"sb_final_acknowledged":@(sbFinal&&sbAck),@"before":MTSnapshotJSON(before,initialOK),@"after":MTSnapshotJSON(s,afterOK),@"worker_limit_errno":@(limitError),@"worker_limit_readback":@(s.limit),@"block_bytes":@(plan.block),@"desired_blocks":@(plan.desired),@"blocks_per_round":@(plan.blocks),@"planned_rounds":@(plan.rounds),@"rounds":rounds,@"peak_held_bytes":@(peak),@"page_write_count":@(pages),@"touched_bytes":@(touched),@"peak_footprint":@(peakFootprint),@"peak_resident":@(peakResident),@"low_free_wait_seconds":@(waited),@"pressure_events":@(__atomic_load_n(&pressureBits,__ATOMIC_RELAXED)),@"duration":@(MTNow()-start),@"net_release_proven":@NO,@"physical_commit_proven":@NO});
 return !touched?3:((stop||completed<plan.rounds)?5:0);
}

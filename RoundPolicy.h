#ifndef MT_ROUND_POLICY_H
#define MT_ROUND_POLICY_H
#include <stdint.h>
#include <string.h>
#include <stdlib.h>
/* Same release mechanism in host tests and iOS, including zero/partial tables. */
static inline void MTReleaseRound(void **chunks,uint64_t count) {
 for(uint64_t i=0;i<count;i++)free(chunks[i]);
 free(chunks);
}
/* Run-wide low-free accounting is never reset at round boundaries. */
#define MT_LOW_FREE_BUDGET 2.5
#define MT_RECOVERY_WINDOW 1.25
static inline int MTRetryableRound(const char *stop, uint64_t blocks) {
 return blocks && (!stop || !strcmp(stop,"low-free-wait-budget"));
}
/* -1 fail closed, 0 sample again, 1 admit next round. Hard stops always win. */
static inline int MTRecoveryDecision(const char *hard, int valid, uint64_t freeBytes,
 uint64_t headroom, uint64_t block, double now, double end) {
 if(hard || !valid)return -1;
 if(headroom>=block+64ULL*1048576 && freeBytes>=block+8ULL*1048576)return 1;
 return now>=end?-1:0;
}
static inline double MTWaitAllowance(double used,double now,double window,double deadline) {
 double v=MT_LOW_FREE_BUDGET-used;
 if(window-now<v)v=window-now;
 if(deadline-now<v)v=deadline-now;
 return v>0?v:0;
}
#endif

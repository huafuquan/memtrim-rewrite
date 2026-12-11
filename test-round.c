#include "RoundPolicy.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#define M (1048576ULL)
static void scenario(const char *first,const char *hard,int valid,uint64_t f,uint64_t h,int expect){
 unsigned attempted=0,worked=0,freed=0;double used=2.5;
 for(unsigned r=0;r<2;r++){
  void **table=calloc(1,sizeof(void *));assert(table);
  table[0]=malloc(16);assert(table[0]);attempted++;worked++;MTReleaseRound(table,1);freed++;
  if(r==1)break;
  if(!MTRetryableRound(first,1))break;
  if(MTRecoveryDecision(hard,valid,f,h,3*M,1.25,1.25)!=1)break;
  assert(used==2.5); /* admission does not grant a fresh budget */
 }
 assert((int)attempted==expect);assert(worked==attempted);assert(freed==attempted);
}
int main(void){
 MTReleaseRound(NULL,0);
 for(unsigned count=0;count<=64;count++){
  void **table=calloc(64,sizeof(void *));assert(table);
  for(unsigned i=0;i<count;i++){table[i]=malloc(32);assert(table[i]);}
  MTReleaseRound(table,count);
 }
 scenario("low-free-wait-budget",NULL,1,11*M,128*M,2);
 scenario(NULL,NULL,1,11*M,128*M,2);
 const char *fatal[]={"cancelled","parent-changed","critical-pressure","deadline","snapshot-failed","allocation-failed","pointer-table-failed","allocation-boundary","low-free-wait-boundary","round-peak"};
 for(unsigned i=0;i<sizeof(fatal)/sizeof(*fatal);i++){
  scenario(fatal[i],NULL,1,11*M,128*M,1);
  scenario("low-free-wait-budget",fatal[i],1,11*M,128*M,1);
 }
 scenario("low-free-wait-budget",NULL,0,11*M,128*M,1);
 scenario("low-free-wait-budget",NULL,1,7*M,128*M,1);
 scenario("low-free-wait-budget",NULL,1,11*M,66*M,1);
 assert(!MTRetryableRound("low-free-wait-budget",0));
 assert(MTRecoveryDecision(NULL,1,7*M,128*M,3*M,0,1.25)==0);
 assert(MTRecoveryDecision(NULL,1,11*M,67*M,3*M,0,1.25)==1);
 assert(MTWaitAllowance(2.5,0,1.25,45)==0);
 assert(MTWaitAllowance(0,0,1.25,45)==1.25);
 assert(MTWaitAllowance(2.0,0,1.25,45)==0.5);
 assert(MTWaitAllowance(0,44.9,46,45)<0.101);
 puts("round policy PASS: run budget, release-before-admission, low-free recovery, hard stops, fail-closed samples, timeout, honest counts");
}

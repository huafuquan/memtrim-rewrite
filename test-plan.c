#include "PressurePlan.h"
#include <assert.h>
#include <stdio.h>
int main(void){
 MTSnapshot s={.physical=6ULL*1024*MT_MIB,.free=4*MT_MIB,.footprint=32*MT_MIB,.resident=32*MT_MIB,.available=3ULL*1024*MT_MIB,.limit=4ULL*1024*MT_MIB,.os=16};
 MTPlan a=MTMakePlan(s,0),b=MTMakePlan(s,1);assert(a.block==7*MT_MIB&&a.rounds==1);assert(b.block==3*MT_MIB&&b.rounds==2);assert(a.blocks>0);assert(a.bytes<=MTHeadroom(s)-64*MT_MIB);
 s.free=0;assert(MTMakePlan(s,0).blocks==a.blocks);
 s.limit=s.footprint+64*MT_MIB;assert(MTMakePlan(s,0).blocks==0);
 s.limit=0;s.available=0;assert(MTMakePlan(s,0).blocks==0);
 s.limit=4ULL*1024*MT_MIB;s.available=3ULL*1024*MT_MIB;s.os=17;MTPlan c=MTMakePlan(s,0);assert(c.blocks<=a.blocks);
 assert(MTLimitTarget(s.physical,17)<MTLimitTarget(s.physical,16));
 for(unsigned os=15;os<=18;os++)for(unsigned m=1;m<=16;m++)for(unsigned h=0;h<160;h++){
  s.os=os;s.physical=(uint64_t)m*1024*MT_MIB;s.limit=0;s.available=(uint64_t)h*32*MT_MIB;
  for(int deep=0;deep<2;deep++){MTPlan p=MTMakePlan(s,deep);assert(p.bytes==p.blocks*p.block);assert(p.bytes<=s.physical*65/100);if(p.blocks)assert(p.bytes+64*MT_MIB<=MTHeadroom(s));}
 }
 puts("PASS: 20480 bounded planner cases plus low-free, zero-headroom and version regressions");
}

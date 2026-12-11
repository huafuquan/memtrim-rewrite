#ifndef MT_PLAN_H
#define MT_PLAN_H
#include <stdint.h>
#define MT_MIB (1024ULL*1024ULL)
static inline uint64_t MTMin(uint64_t a,uint64_t b){return a<b?a:b;}
static inline uint64_t MTSub(uint64_t a,uint64_t b){return a>b?a-b:0;}
typedef struct {uint64_t physical,free,compressor,footprint,available,resident,limit;unsigned os,percent;} MTSnapshot;
typedef struct {uint64_t block,desired,blocks,bytes;unsigned rounds;double pause;} MTPlan;
static inline uint64_t MTHeadroom(MTSnapshot s){uint64_t r=MTSub(s.limit,s.footprint);return !s.limit?s.available:(!s.available?r:MTMin(r,s.available));}
static inline uint64_t MTLimitTarget(uint64_t physical,unsigned os){uint64_t u=physical/100;return MTMin(u*(os>16?60:78)+192*MT_MIB,u*85);}
static inline MTPlan MTMakePlan(MTSnapshot s,int deep){
 MTPlan p={.block=(deep?3:7)*MT_MIB,.rounds=deep?2:1};
 if(!s.physical||s.footprint>=s.physical)return p;
 uint64_t u=s.physical/100,base=s.resident?s.resident:s.footprint;
 uint64_t c=s.percent>=1&&s.percent<=100?MTMin(s.available,u*s.percent):s.available;
 uint64_t target;
 if(c>=2*(s.physical/5)&&c<=u*65&&c>base&&c-base>=p.block)target=c-base;
 else {target=MTSub(u*((s.physical>>29)?60:40),base);}
 p.desired=target/p.block;uint64_t adjusted=s.os>16?p.desired:p.desired*13/10;
 adjusted=MTMin(adjusted,0x4fff);
 uint64_t h=MTHeadroom(s);if(h<=64*MT_MIB)return p;
 p.blocks=MTMin(adjusted,(h-64*MT_MIB)/p.block);
 // Independent safety bound: at most 65% physical held, never an unbounded retry.
 p.blocks=MTMin(p.blocks,(s.physical*65/100)/p.block);
 p.bytes=p.blocks*p.block;p.pause=p.desired?4.0/(double)p.desired:0;
 if(p.pause<0.005)p.pause=0.005;
 return p;
}
#endif

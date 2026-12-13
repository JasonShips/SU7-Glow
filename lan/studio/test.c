#define GLOW_STUDIO
#ifndef GLOW_FLEX
#define GLOW_TRACE
#endif
#define GLOW_POWER
#define main legacy
#include "../bench/test_runtime.c"
#undef main
#ifdef GLOW_FLEX
#include "../power/mock.h"
static void drive_sample(void){}
#else
#include "../trace/mock.h"
#endif
static void oem_cancel(void){
#ifdef GLOW_FILTER_POWER_OFF
    /* Exercise unfiltered master disable in the inherited cancellation cases.
       The variant suite covers 3.10 with both Boolean values. */
    control_lookup(2,1);
#else
    control_lookup(3,10);
#endif
}
static U enabled=1;
U app_enabled(void){return enabled;}

static GlowLimit limiter;
static B q[MAP_MAX*100+9]={71,76,4,0,11,22,33,44}, reply[148];
static Program *progs=(Program*)(q+8);
static int packet(int op,int len){
    q[3]=op;
    return glow_local_packet(&limiter,host,remote,mask,q,len,reply);
}
static void expect(int op,int result){
    now+=350;
    assert(packet(op,op==1?108:op==2?408:8)==17);
    assert(reply[2]==132 && reply[3]==result && !memcmp(q+4,reply+4,4));
}
static void apply(void){
    assert(queued && receive(0,4,queued) && state.playing==7);
    queued=0;
}
static int color(U c){
    int hit=select_color(c);
    if(queued)apply();
    return hit;
}
static void fill(void){
    for(int i=0;i<4;i++){
        progs[i]=(Program){.count=4,.rgb={2,3,4+i}};
        for(int j=0;j<4;j++)progs[i].steps[j]=(Clip){i*4+j,2,4,32,200,255,0,16,10,{{230,80,24},{245,190,60}}};
    }
}
static void wake_cases(void){
    enum { L=0x020304, LE=0x020305, R=0x020306, RE=0x020307 };
    fill();expect(2,1);
    power=0;
    int start=transitions;
    assert(!color(0x123456) && !power);
    assert(color(LE) && color(RE) && !power);
    enabled=0;assert(color(L) && !power);enabled=1;
    overridden=1;assert(!color(L));overridden=0;
    breathing=1;assert(!color(R));breathing=0;
    assert(transitions==start && !state.pending);
    assert(color(L) && power && state.pending==WAKING && !state.playing);
    /* Simulate asynchronous OEM power. No queue item before confirmation. */
    power=0;now+=100;expire_map(studio);
    assert(!queued && color(L) && color(R) && color(LE));
    assert(studio->active==3 && transitions==start+1);
    assert(receive(0,4,4) && state.pending==WAKING);
    power=1;expire_map(studio);apply();
    assert(studio->active==3 && studio->base==WAS_OFF);
    assert(color(RE) && studio->active==4);
    now+=4001;expire_map(studio);assert(!power && !state.playing);
    /* Missing end, early end, power-off during wake and after enqueue. */
    assert(color(L));expire_map(studio);apply();
    now+=8000;expire_map(studio);assert(!power && !state.playing);
    assert(color(L) && color(LE));expire_map(studio);assert(!power && !queued);
    assert(color(L));expire_map(studio);
    U token=queued;
    assert(token && select_color(L) && select_color(R) && select_color(LE));
    assert(state.pending==token && studio->active==3 && power);
    assert(select_color(RE) && !power && !receive(0,4,token));
    queued=0;
    assert(color(R));receive(0,6,4);power=0;
    expire_map(studio);assert(!queued && !power && !state.pending);
    assert(color(R));expire_map(studio);assert(queued);
    oem_cancel();assert(!receive(0,4,queued));queued=0;
    receive(0,6,4);power=0;expire_map(studio);assert(!state.playing && !power);
    /* Late confirmation, timer wrap and queue exhaustion. */
    now=~500u;assert(color(R));power=0;now+=1000;expire_map(studio);
    assert(!queued && !power && !state.pending);
    assert(color(L));full=1;expire_map(studio);full=0;
    assert(!power && !queued && !state.pending);
    assert(color(R));overridden=1;expire_map(studio);overridden=0;
    assert(!state.pending && !queued);power=0;
    expect(3,1);assert(!color(L) && !power);
    puts("Wake: start/end, OEM priority, guard, delayed confirmation, timeout, queue failure OK");
}
#ifdef GLOW_PERSIST
int studio_suite(void){
#else
int main(void){
#endif
    legacy();drive_sample();reset_sim();remote=host+1;
    fill();expect(0,0);assert(!reply[8]);
    for(int k=0;k<410;k++)if(k!=408)assert(!packet(2,k));
    remote+=256;assert(!packet(1,108));remote-=256;
    power=0;expect(1,2);power=1;overridden=1;expect(1,2);overridden=0;
    breathing=1;expect(1,2);breathing=0;full=1;expect(1,3);full=0;
    for(int i=0;i<16;i++){
        progs[0].steps[0].mode=i;
        expect(1,1);apply();
        for(int t=0;t<5000;t+=17)frame_at(now+17);
    }
    fill();expect(2,1);assert(reply[8]);B check[4];memcpy(check,reply+13,4);
    progs[1].rgb[2]=4;expect(2,4);fill();
    progs[3].steps[0].count=0;expect(2,4);fill();
    progs[1].steps[1].duration=0;expect(2,4);fill();
    progs[2].rgb[0]=progs[2].rgb[1]=progs[2].rgb[2]=255;expect(2,4);fill();
    assert(!memcmp(check,reply+13,4));
    assert(color(0x020304)&&studio->active==1);
    B *f=frame_at(now+189);
    for(U i=32;i<N;i++)assert(!f[i*3]&&!f[i*3+1]&&!f[i*3+2]);
    U start=state.epoch;
    assert(color(0x020304)&&state.epoch==start);
    assert(color(0x020306)&&studio->active==3);
    assert(color(0x020305)&&studio->active==3);
    assert(color(0x020307)&&studio->active==4);
    now+=4001;expire_map(studio);assert(!studio->active && state.playing==7);
    assert(color(0x020304));now+=8001;expire_map(studio);assert(!studio->active);
    assert(!color(GREEN));now+=900;assert(select_color(PINK));assert(receive(0,4,queued));queued=0;
    assert(state.playing==1);assert(color(0x020306));now+=8001;expire_map(studio);assert(state.playing==1);
    progs[1].count=20;expect(2,1);assert(color(0x020304));assert(color(0x020305));
    now+=4200;expire_map(studio);assert(studio->active==2);
    B last[189];memcpy(last,frame_at(now),189);assert(!memcmp(last,frame_at(now+9000),189));
    expect(3,1);assert(!reply[8]&&!state.playing);assert(!color(0x020304));expect(0,0);assert(reply[12]==4);
#ifdef GLOW_PERSIST
    now+=10000;
#endif
    progs[1].count=36;expect(2,1);assert(color(0x020304));assert(color(0x020305));
    now+=4100;expire_map(studio);assert(!power&&!state.playing);
    power=1;expect(1,1);apply();assert(color(0x020304));power=0;frame_at(now+1);assert(!state.playing);
    now+=9000;expire_map(studio);assert(!state.playing && !power);
#ifdef GLOW_PERSIST
    now+=10000;
#endif
    wake_cases();
    puts("Studio: 16 modes, bounds, queue, map replacement, stale end, hold/off, restore, log and OEM priority OK");
    return 0;
}

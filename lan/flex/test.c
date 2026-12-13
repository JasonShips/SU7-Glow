#define GLOW_FLEX
#include "../six/test.c"
#ifdef GLOW_REFRESH
static void flex_suite(void){
#else
int main(void){
#endif
    six_suite();studio=NULL;
    reboot(0);
    q[2]=3;assert(!packet(0,8));
    q[2]=5;assert(packet(0,8)==17 && reply[2]==133);
    fill();progs[4]=progs[0];memset(progs[4].rgb,255,3);
    for(int i=0;i<4;i++){
        progs[i].count=1+16*(4+i);
        Clip *s=&progs[i].steps[0];
        s->zone=(B[]){2,1,5,5}[i];s->mode=0;
    }
    six(1);reboot(1);
    for(int i=0;i<4;i++){
        start(WHITE);
        assert(color(0x020304+i)&&studio->active==i+1u);
        B *f=frame_at(now+10);
        assert(!!f[3]==(i!=0) && !!f[144]==(i!=1));
        now+=1000;expire_map(studio);
        if(i>=2){assert(studio->active==i+1u);now+=7000;expire_map(studio);}
        if(i%2)assert(!power);else {assert(studio->active==5);assert(color(RED)&&!power);}
        assert(color(0x020304+i)&&power);expire_map(studio);apply();
        assert(color(RED)&&!power);
    }
    progs[1].count=49;six(4);
    progs[1].count=145;six(4);
    progs[1].count=129;six(1);
    reboot(1);assert(color(0x020305));expire_map(studio);apply();
    now+=60000;expire_map(studio);assert(studio->active==2 && power);
    oem_cancel();power=0;expire_map(studio);
    assert(!power&&!state.playing);
    free(studio);
    puts("RC5: no trace, legacy, 4 independent colours, mirror, timing, resume, off, persistent and OEM cancellation OK");
}

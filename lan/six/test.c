#define GLOW_SIX
#include "../persist/test.c"
static void six(int rc){
    now+=11000;
    assert(packet(2,508)==17 && reply[3]==rc);
}
static void start(U c){
    assert(color(c));expire_map(studio);apply();
    assert(power && studio->active==STEADY && state.playing==7);
}
static void run(U t){
    now+=t;
    expire_map(studio);
    assert(power && state.playing==7 && studio->active==STEADY);
}
#ifdef GLOW_FLEX
static void six_suite(void){
#else
int main(void){
#endif
    assert(!four_suite());
    reboot(0);fill();expect(2,1);reboot(1);
    assert(studio->enabled==4 && !color(WHITE) && !power);
    progs[4]=progs[0];six(4);
    memset(progs[4].rgb,255,3);
    for(int k=0;k<=509;k++)if(k!=408 && k!=508)assert(!packet(2,k));
    failure=SET;six(4);failure=0;reboot(1);assert(studio->enabled==4);
    six(1);assert(length==500 && !memcmp(flash,progs,500));
    B digest[4];memcpy(digest,reply+13,4);
    int saved=saves;
    for(int i=0;i<100;i++){
        reboot(1);assert(studio->enabled==5);
        expect(0,0);assert(!memcmp(digest,reply+13,4));
        assert(color(RED)&&!power);
        assert(color(WHITE)&&state.pending==WAKING);
        assert(color(RED)&&!power&&!state.pending);
        start(WHITE);run(8200);run(1800000);
        expect(0,0);assert(reply[9]==6);
        U epoch=state.epoch;assert(color(WHITE)&&state.epoch==epoch);
        assert(color(0x020304)&&studio->active==1);
        assert(color(0x020305)&&studio->active==2);run(4001);
        assert(color(0x020306)&&studio->active==3);run(8010);
        assert(color(0x020304));assert(color(RED)&&!power&&!state.playing);
        assert(color(0x020305)&&!power);
        start(WHITE);oem_cancel();power=0;expire_map(studio);
        assert(!state.pending&&!state.playing&&!power);
        start(WHITE);overridden=1;frame_at(now+1);assert(!state.playing);
    }
    assert(saves==saved);
    reboot(1);
    progs[4].rgb[0]=250;progs[4].rgb[1]=progs[4].rgb[2]=0;
    six(1);reboot(1);start(RED);run(30000);assert(color(WHITE)&&!power);
    expect(2,1);reboot(1);assert(studio->enabled==4 && !color(RED)&&!power);
    six(1);reboot(1);expect(3,1);reboot(0);assert(!color(RED)&&!power);
    free(studio);
    puts("RC4: legacy, reboot x100, persistent playback, turns, return, stop, cancellation, colour swap and disable OK");
}

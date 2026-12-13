#define GLOW_FILTER_POWER_OFF
#include "../refresh/test.c"

static int write_power(B value){
    assert(control_lookup(3,10)==0x30a);
    return filtered_power(&value);
}
static void app_power(B op,B want){
    now+=350;
    B input[8]={71,76,2,op,0,0,32,45},result[8];
    assert(glow_local_packet(&limiter,host,remote,mask,input,8,result)==8);
    assert(result[2]==130 && result[3]==(op?1:0) && result[4]==want);
    assert(result[6]==32 && result[7]==45 && power==want);
}
static void unchanged(void){
    State old=state;
    Studio prior=*studio;
    U token=queued,last=dispatched;
    int count=transitions;
    for(int i=0;i<100;i++){
        assert(write_power(0)==(power?-1:2));
        assert(write_power(2)==-1);
        assert(filtered_power(NULL)==-1);
    }
    assert(!memcmp(&old,&state,sizeof old) && !memcmp(&prior,studio,sizeof prior));
    assert(count==transitions && queued==token && dispatched==last);
}
int main(void){
    refresh_suite();studio=NULL;
    setup();
    unchanged();
    assert(select_color(WHITE) && queued);
    unchanged();apply();unchanged();
    assert(color(YELLOW));unchanged();
    U start_ms=state.epoch;
    now=start_ms+7999;expire_map(studio);
    assert(mapped_rgb(0,0)==YELLOW);
    now++;expire_map(studio);assert(mapped_rgb(0,0)==WHITE);
    app_power(0,1);app_power(1,0);app_power(0,0);
    assert(!state.playing && !state.pending);
    unchanged();
    assert(write_power(1)==1 && power);
    assert(write_power(1)==2 && power);
    assert(color(WHITE));unchanged();
    assert(color(RED) && !power && !state.playing);
    unchanged();now+=200;park(1);assert(!power);
    assert(color(WHITE) && state.pending==WAKING);
    unchanged();expire_map(studio);apply();unchanged();
    assert(color(RED) && !power);
    app_power(2,1);app_power(0,1);
    assert(select_color(YELLOW));U token=queued;
    unchanged();app_power(1,0);assert(!receive(0,4,token));queued=0;
    app_power(2,1);assert(color(WHITE));park(0);
    assert(!state.playing && !state.pending);
    assert(color(WHITE));assert(receive(0,6,4));assert(!state.playing);
    assert(color(WHITE));assert(receive(0,6,0));assert(!state.playing);
    free(studio);
    puts("RC7: repeated 3.10 false, invalid, queued, waking, steady, turn, restore, POWER read/on, UDP off, red off, 3.15 exit, original off scenes OK");
}

#define GLOW_REFRESH
#include "../flex/test.c"
#include "mock.h"

enum { YELLOW=0xe6c332 };
static void park(B request){
    B on=2;
    assert(control_lookup(3,15)==0x30f);
    assert(park_value(&request,&on));
    if(on)assert(park_refresh(1));
}
static void setup(void){
    length=0;reboot(0);fill();
    progs[4]=progs[0];memset(progs[4].rgb,255,3);
    progs[0]=(Program){.count=1,.rgb={230,195,50},.steps={
        {3,4,2,69,92,230,0,0,50,{{255,53,75},{255,120,14},{255,213,118},{255,245,220}}}}};
    six(1);reboot(1);
    power=1;
    assert(!color(GREEN) && mapped_rgb(0,0)==GREEN);
    now+=1000; // Within the old two-colour shortcut window.
}
#ifdef GLOW_FILTER_POWER_OFF
static void refresh_suite(void){
#else
int main(void){
#endif
    flex_suite();studio=NULL;q[2]=4;
    setup();
    assert(select_color(WHITE) && mapped_rgb(0,0)==WHITE);
    park(1);apply();
    park(1);
    assert(!restarts && state.playing==7 && mapped_rgb(0,0)==WHITE && last_color==GREEN);
    dispatched=0;
    assert(color(YELLOW) && !dispatched && studio->active==1);
    U t=state.epoch;
    B first[189];memcpy(first,frame_at(t+100),189);
    now=t+180;park(1);
    B *next=frame_at(t+640);
    assert(memcmp(first,next,96)!=0);
    for(U i=96;i<189;i++)assert(!next[i]);
    assert(!restarts && !dispatched && state.epoch==t && mapped_rgb(0,0)==YELLOW);
    now=t+7999;expire_map(studio);assert(mapped_rgb(0,0)==YELLOW);
    now++;expire_map(studio);assert(mapped_rgb(0,0)==WHITE);
    assert(color(RED) && !power && !state.playing);
    assert(receive(0,6,4));now+=310;park(1);
    assert(!power && !restarts);
    park(1);assert(power && restarts==1);
    assert(color(RED));now+=1200;park(1);
    assert(power && restarts==2);
    now=~100u;assert(color(RED));now+=300;park(1);assert(!power && restarts==2);
    start(WHITE);park(1);assert(power && mapped_rgb(0,0)==WHITE);
    assert(color(RED) && !power);now+=50;start(WHITE);park(1);
    assert(power && mapped_rgb(0,0)==WHITE && !studio->off_mark);
    assert(color(RED) && !power);now+=5000;expire_map(studio);
    assert(!studio->off_mark);start(WHITE);
    B bad=9;assert(!park_value(NULL,&bad) && bad==9 && state.playing==7);
    park(0);assert(!state.playing && !state.pending && mapped_rgb(0,0)==GREEN);
    assert(color(YELLOW));oem_cancel();assert(!state.playing);
    assert(select_color(YELLOW));U token=queued;park(0);
    assert(!receive(0,4,token));queued=0;
    assert(color(YELLOW));assert(receive(0,6,0));assert(!state.playing);
    assert(color(WHITE));overridden=1;park(1);assert(!state.playing && restarts==3);
    overridden=0;
    assert(color(WHITE));breathing=1;park(1);assert(!state.playing && restarts==4);
    breathing=0;
    assert(color(WHITE));assert(!color(GREEN));park(1);assert(restarts==5 && mapped_rgb(0,0)==GREEN);
    puts("Mapped white, yellow, dynamic left pixels, 8s restore, red off + delayed park, wrap and OEM cancellation OK");
    for(int k=4;k<=5;k++){
        setup();
        progs[0].count=1+16*k;six(1);reboot(1);
        start(WHITE);assert(color(YELLOW));assert(studio->deadline==5000);
        now+=4999;expire_map(studio);assert(power && mapped_rgb(0,0)==YELLOW);
        ++now;expire_map(studio);
        if(k==4)assert(power && mapped_rgb(0,0)==WHITE);else assert(!power);
    }
    free(studio);
    puts("Independent one-shot uses its own duration with empty preview slot OK");
}

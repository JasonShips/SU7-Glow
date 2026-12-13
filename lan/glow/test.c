#define GLOW_HOST
#include "engine.c"
#include <assert.h>
#include <stdio.h>
#include <string.h>
int main(void){
    B q[9]={71,76,1,1,1,55,12,25},out[8]={0};
    U sta=0xc0a80103, peer=0xc0a80105, mask=0xffffff00;
    GlowLimit lim={0};
    #define send() glow_receive(&lim,sta,peer,mask,q,8,out)
    reset_sim();
    assert(!glow_local(sta,peer+256,mask) && !glow_local(sta,sta,mask));
    assert(!glow_local(sta,sta|255,mask) && !glow_local(sta,sta&mask,mask));
    assert(!glow_local(sta,peer,0) && !glow_local(sta,peer,0xff00ff00));
    assert(glow_local(sta,peer,mask));
    for(U n=0;n<=9;n++)if(n!=8)assert(!glow_receive(&lim,sta,peer,mask,q,n,out));
    for(U i=0;i<6;i++){B old=q[i];q[i]=255;assert(!send());q[i]=old;}
    assert(!queued && !state.pending);
    power=0;assert(send() && out[3]==2);power=1;
    overridden=1;assert(send() && out[3]==2);overridden=0;
    breathing=1;assert(send() && out[3]==2);breathing=0;
    full=1;assert(send() && out[3]==3 && !state.pending);full=0;
    for(U id=1;id<=6;id++){
        q[4]=id;now+=400;
        assert(send()==8 && out[3]==1 && out[4]==id && out[5]==55 && out[7]==25);
        assert(send() && out[3]==3);
        receive(0,4,queued);
        assert(state.playing==id && state.lan_level==55 && !last_reason);
        B *f=frame_at(now+20);
        for(U i=0;i<189;i++)assert(f[i]<=140);
        assert(send() && out[3]==3);
    }
    q[3]=q[4]=q[5]=0;
    assert(send() && !out[3] && out[4]==6 && out[5]==55);
    q[3]=1;now+=400;
    assert(send() && out[3]==1 && !state.playing && !state.lan_level);
    receive(0,0,0);
    assert(!dispatched);
    q[4]=2;q[5]=100;now+=400;
    assert(send() && out[3]==1);
    control_lookup(3,14);assert(!receive(0,4,queued) && !state.playing);
    now+=400;assert(send() && out[3]==1);
    receive(0,4,queued);assert(state.playing==2);
    assert(!press(GREEN,now+400,0) && press(PINK,now+600,0)==1);
    assert(!state.lan_level && state.playing==1);
    q[4]=q[5]=0;now+=400;
    assert(send() && out[3]==4 && state.playing==1);
    puts("local filters, malformed input, priority, queue, six scenes, dim, exit and OEM handoff OK");
}

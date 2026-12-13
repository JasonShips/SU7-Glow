/* Called after header, size and subnet checks. OEM POWER 3.10 callbacks use
   a fixed argument of 20. Changes are asynchronous. Confirm by fresh query. */
extern void lamp_on(U);
extern void lamp_off(U);
#ifdef GLOW_TRACE
#include "../trace/trace.h"
#endif
static int glow_power(GlowLimit *lim,const B *q,B *out){
    U op=q[3], code=0;
    if(op>2 || q[4] || q[5])return 0;
    if(op){
        U now=clock_ms();
        if(linked())code=2;
        else if(lim->seen && now-lim->time<250)code=3;
        else {
            lim->seen=1;lim->time=now;
            if(op==1 || !power_on()){
#ifdef GLOW_TRACE
                record_event(4,0,op==2);
#endif
                stop();
                if(op==2)lamp_on(20);
                else lamp_off(20);
                code=1;
            }
        }
    }
    out[0]=71;out[1]=76;out[2]=130;out[3]=code;
    out[4]=!!power_on();out[5]=0;
    out[6]=q[6];out[7]=q[7];
    return 8;
}

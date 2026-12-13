/* cars1 bench candidate. Keep the original power, scheduling and RGB correction.
   State is reset-initialized DRAM. No async writes to the LED driver. */
#include <stdint.h>
typedef uint32_t U;
typedef uint8_t B;
typedef struct { volatile U prefix, armed_at, pending, playing, epoch, seq;
#ifdef GLOW_LAN
    volatile U lan_level, pending_level;
#endif
} State;
extern State state;
extern U power_on(void), clock_ms(void), breath(void), linked(void), enqueue(U,U,U);
extern U dispatch(U,U,U), correct(B*,U,B*), stock_color(U,U,U), lookup(U,U);
extern void *get_slot(U,U);
enum { WHITE=0xffffff, GREEN=0x29fca1, RED=0xfa0000, PINK=0xe62f94, N=63 };
static void stop(void){
#ifdef GLOW_LAN
    state.pending_level=0;
    state.lan_level=0;
#endif
    state.prefix=0;
    state.pending=0;
    state.playing=0;
}
static U permit(void){return !linked() && !breath();}
static U choose(U first,U second){
    if(first==GREEN){
        if(second==PINK)return 1;
        if(second==RED)return 3;
        if(second==WHITE)return 6;
    }
    if(first==PINK){
        if(second==WHITE)return 2;
        if(second==RED)return 4;
        if(second==GREEN)return 5;
    }
    return 0;
}
static U mix(U,U,U);
#ifdef GLOW_STUDIO
#include "../../lan/studio/engine.h"
#ifdef GLOW_REFRESH
#include "../../lan/refresh/park.h"
#ifdef GLOW_FILTER_POWER_OFF
#include "../../lan/power_filter/setter.h"
#endif
#endif
#define MAX_FX 7
#else
#define MAX_FX 6
#endif
/* Called only after OEM validation and sRGB logging. */
U select_color(U rgb){
#ifdef GLOW_STUDIO
    if(match_color(rgb))return 1;
#endif
    U now=clock_ms(),first=state.prefix,elapsed=now-state.armed_at;
    stop();
    if(permit()){
        U id=(elapsed>=350 && elapsed<=3000)?choose(first,rgb):0;
        if(id && power_on()){
            U token=0x80u|(((++state.seq)&15)<<3)|id;
            state.pending=token;
            if(enqueue(0,4,token))return 1;
            state.pending=0;
        }else if(rgb==GREEN || rgb==PINK){
            state.armed_at=now;
            state.prefix=rgb;
        }
    }
    stock_color(rgb>>16,(rgb>>8)&255,rgb&255);
    return 0;
}
/* Keep OEM requests untouched. Only custom requests use a tagged queue item.
   Drop stale items, and never pass a private reason to the stock consumer. */
#ifdef GLOW_TRACE
static void record_event(U,U,U);
#endif
U receive(U group,U slot,U reason){
#ifdef GLOW_TRACE
    if(!group && slot==6)record_event(3,6,reason);
#endif
    if(!group && slot==4 && (reason&0x80) && (reason&7)>0 && (reason&7)<=MAX_FX){
        if(reason!=state.pending)return 0;
        state.pending=0;
        if(!permit() || !power_on()){stop();return 0;}
#ifdef GLOW_LAN
        state.lan_level=state.pending_level;
        state.pending_level=0;
#endif
        state.epoch=clock_ms();
#ifdef GLOW_REFRESH
        /* Same live ring carrier, new clip. Don't blank and restart it. */
        if(state.playing==7 && (reason&7)==7)return 1;
#endif
        state.playing=reason&7;
        return dispatch(0,4,0);
    }
    state.playing=0;
#ifdef GLOW_STUDIO
    /* Power-on resumes the saved OEM scene with reason 4. A power-off
       scene always wins, even with that same reason. */
    if(state.pending==WAKING && reason==4 && slot!=6)return dispatch(group,slot,reason);
#endif
    if(group || slot)stop();
    return dispatch(group,slot,reason);
}
/* These writes invalidate any previous selection. Brightness remains independent. */
U control_lookup(U si,U pi){
    if((si==2 && (pi==1 || pi==2 || pi==6)) ||
       (si==3 && (pi==4 || pi==12 || pi==14
#ifndef GLOW_FILTER_POWER_OFF
        || pi==10
#endif
#ifndef GLOW_REFRESH
        || pi==15
#endif
        )))stop();
    return lookup(si,pi);
}
#ifdef GLOW_STUDIO
#define ramp wave
#else
static U ramp(U x){x&=255;return 2*(x<128?x:255-x);}
#endif
static U tail(U x){x&=255;return x>=96?0:(96-x)*(96-x)*255/9216;}
#ifdef GLOW_STUDIO
EXT
#endif
static U mix(U a,U b,U v){
    U c=0;
    for(U j=0;j<24;j+=8){
        U x=(a>>j)&255,y=(b>>j)&255;
        c|=((x*(255-v)+y*v+127)/255)<<j;
    }
    return c;
}
static U pixel(U id,U i,U t){
    U x=i*256/N;
    if(id==1){
        U y=((i+63-(t/95)%63)%63)*5;
        U k=y/63;
        U a=0xff0000,b=0xffff00;
        if(k==1){a=b;b=0x00ff00;}
        if(k==2){a=0x00ff00;b=0x00bfff;}
        if(k==3){a=0x00bfff;b=0xff00ff;}
        if(k==4){a=0xff00ff;b=0xff0000;}
        return mix(a,b,(y%63)*255/63);
    }
    if(id==2){
        U a=ramp(3*x+t/17),b=ramp(2*x-t/21);
        return mix(mix(0x011343,0x0067dd,a),0x39fff5,a*b/255);
    }
    if(id==3){
        U p=t/14-x;
        U f=tail(p)+tail(p+128);
        return mix(mix(0x200106,0xff2900,f),0xffbc24,f*f/255);
    }
    if(id==4){
        U p=t/16-x;
        return mix(mix(0x0d061c,0xff9500,tail(p)),0xfff5ad,tail(p)*tail(p)/255);
    }
    if(id==5){
        U a=ramp(2*x+t/26),b=ramp(x-t/33);
        return mix(mix(0x560954,0xff3686,a),0xffb6a7,b*b/255);
    }
    U a=ramp(i*73+t/(9+i*11%23));
    return mix(mix(0x061536,0x286498,ramp(x*2+t/25)),0xe8ffff,tail(254-a));
}
/* The ring task has already completed its rotation. Replace its scratch pixels
   only. The caller retains ownership of the frame, timers and brightness. */
U render(B *frame,void *slot,B *out){
    U id=state.playing;
    if(id && (!permit() || !power_on())){stop();id=0;}
    if(id>=1 && id<=MAX_FX && slot==get_slot(0,4)){
        U t=clock_ms()-state.epoch;
#ifdef GLOW_LAN
        U scale=state.lan_level;
#endif
#ifdef GLOW_STUDIO
        if(id==7)paint(frame,t);else
#endif
        for(U i=0;i<N;i++){
            U c=pixel(id,i,t);
            frame[i*3]=c>>16;
            frame[i*3+1]=c>>8;
            frame[i*3+2]=c;
#ifdef GLOW_LAN
            if(scale)for(U j=0;j<3;++j)
                frame[i*3+j]=(frame[i*3+j]*scale+50u)/100u;
#endif
        }
    }
    return correct(frame,N,out);
}
U unavailable(void){return 0;}

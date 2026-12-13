/* Fixed records. Packet staging never aliases the renderer. The queue task is
   the only allocator. Interrupt-free try-locks, no blocking on the pixel path. */
#ifdef GLOW_HOST
#ifndef __wasm__
#include <stdlib.h>
#endif
#define EXT
#define allocate_zero calloc
#else
#define EXT __attribute__((section(".studio"),noinline))
extern void *allocate_zero(U,U);
#endif
#define GLOW_PIXEL EXT
#include "../../design/bench/pixel.c"
typedef struct { B count, rgb[3]; Clip steps[4]; } Program;
_Static_assert(sizeof(Program)==100,"program ABI");
#ifdef GLOW_SIX
enum { MAP_MAX=5, STEADY=5, RESUME_STEADY=9 };
#else
enum { MAP_MAX=4 };
#endif
typedef struct {
    U lock,enabled,active,base,level,deadline,last;
#ifdef GLOW_SIX
    U saved_at, disabled_saved, key_words[2];
#endif
#ifdef GLOW_REFRESH
    volatile U off_mark;
#endif
    Program list[MAP_MAX+1];
    B wire[MAP_MAX*100+9];
#if defined(GLOW_PERSIST) && !defined(GLOW_SIX)
    U saved_at, disabled_saved, key_words[2];
#endif
} Studio;
#ifdef GLOW_HOST
static Studio *volatile studio;
#else
extern Studio *volatile studio;
#endif
#if defined(GLOW_SIX) && !defined(GLOW_HOST)
static __attribute__((noinline,section(".side")))
#else
static inline
#endif
int grab(Studio *p){
    U z=0;
    return p && __atomic_compare_exchange_n(&p->lock,&z,1,0,__ATOMIC_ACQUIRE,__ATOMIC_RELAXED);
}
static EXT void drop(Studio *p){__atomic_store_n(&p->lock,0,__ATOMIC_RELEASE);}
static EXT U rgb24(const Program *r){return (r->rgb[0]<<16)|(r->rgb[1]<<8)|r->rgb[2];}
static EXT U find_color(const Program *r,U n,U rgb){
    while(n){if(rgb24(r+n-1)==rgb)return n;--n;}
    return 0;
}
#if defined(GLOW_REFRESH)
#define SPAN_CODE EXT
#elif defined(GLOW_SIX) && !defined(GLOW_HOST)
#define SPAN_CODE __attribute__((noinline))
#elif defined(GLOW_PERSIST) && !defined(GLOW_HOST)
#define SPAN_CODE __attribute__((section(".nv"),noinline))
#else
#define SPAN_CODE EXT
#endif
static SPAN_CODE U span(const Program *r){
    U ms=0;
    for(U k=0;k<(r->count&15);k++)ms+=r->steps[k].duration*100;
    return ms;
}
static EXT U colourAt(const Clip *s,U i,U ms,U region){
    U z=region?region:s->zone&15,x=i*256/63;
#ifdef GLOW_FLEX
    if(z==5)x=wave(x);
    else
#endif
    if(z){
        if(z>2)x=(x+192)&255;
        if((x>>7)!=((z-1)&1))return 0;
        x=wave(x);
    }
    return sample_clip(s,x,ms,ms*255/(100*s->duration));
}
static EXT void paint(B *f,U elapsed){
    Studio *p=studio;
    if(!grab(p))return;
    U a=p->active,z=(a+1)/2;
#ifdef GLOW_SIX
    if(a==STEADY)z=0;
#endif
    Program *r=p->list+a;
#ifdef GLOW_FLEX
    if(r->count>=64){z=0;a=0;}
#endif
    U n=r->count&15;
    if(n){
        U d=span(r),t=(a && !(a&1) && elapsed>=d)?d-1:elapsed%d;
        U j=0;
        while(t>=r->steps[j].duration*100u)t-=r->steps[j++].duration*100;
        const Clip *s=r->steps+j;
        U time=s->duration*100,len=time*35/100,mode=s->zone>>4;
        if(len>500)len=500;
        for(U i=0;i<N;i++){
            U c=colourAt(s,i,t,z);
            if(mode && time-t<len)c=mix(c,mode==2?0:colourAt(r->steps+(j+1)%n,i,0,z),255-(time-t)*255/len);
            *f++=c>>16;*f++=c>>8;*f++=c;
        }
    }
    drop(p);
}
static EXT int launch(Studio *p,U a){
    if(!power_on() || !permit())return 2;
    if(state.pending)return 3;
    U token=0x87u|(((++state.seq)&15)<<3);
    state.pending=token;
    state.pending_level=100;
    if(!enqueue(0,4,token)){state.pending=0;state.pending_level=0;return 3;}
    state.prefix=0;
    p->active=a;
#ifdef GLOW_FLEX
    /* High nibble 4/5 = once, 6/7 = 8 seconds, 8 = until changed.
       Odd policies turn off, even policies restore the prior scene. */
    U policy=p->list[a].count>>4;
#ifdef GLOW_REFRESH
    if(policy>=4){p->deadline=policy>=6?8000:span(p->list+a);return 1;}
#else
    if(policy>=4)a=policy>=6;
#endif
#endif
    p->deadline=(a&1)?8000:span(p->list+a);
    return 1;
}
extern void lamp_on(U),lamp_off(U);
extern U app_enabled(void);
/* Only the mapped start colours can request power. A wake is not an
   effect token (all tokens have bit 7 set). stop() cancels both. */
enum { WAKING=1, WAS_OFF=8 };
#ifdef GLOW_REFRESH
enum { OFF_WINDOW_MS=1200 };
#endif
static EXT int match_color(U rgb){
    Studio *p=studio;
    if(!grab(p))return 0;
    int ok=0;
    p->last=rgb;
#ifdef GLOW_REFRESH
    p->off_mark=0;
#endif
#ifdef GLOW_SIX
    if(p->enabled==STEADY && (rgb==WHITE || rgb==RED) &&
       rgb!=rgb24(p->list+STEADY)){
#ifdef GLOW_REFRESH
        p->off_mark=clock_ms()+1;
#endif
        stop();lamp_off(20);ok=1;goto done;
    }
#endif
    if(p->enabled && permit()){
#ifdef GLOW_SIX
        U a=find_color(p->list+1,p->enabled,rgb);
#else
        U a=find_color(p->list+1,4,rgb);
#endif
        if(a){
            U pending=state.pending;
            U waking=(pending==WAKING || (pending&7)==7) && p->base==WAS_OFF;
            U current=(state.playing==7 || waking)?p->active:0;
            ok=1;
            U start=a&1;
#ifdef GLOW_FLEX
            if(p->list[a].count>=64)start=1;
            if(!start && p->list[current].count>=64)goto done;
#endif
            if(start?a==current:a!=current+1)goto done;
            if(waking && current){
                if(start)p->active=a;
                else {stop();lamp_off(20);}
            }else if(power_on()){
#ifdef GLOW_SIX
                if(current==STEADY)p->base=RESUME_STEADY;
                else
#endif
                if(!current){p->base=state.playing;p->level=state.lan_level;}
                ok=launch(p,a)==1;
            }else if(start && app_enabled()){
                stop();
                p->base=WAS_OFF;
                p->active=a;
                state.armed_at=clock_ms();
                state.pending=WAKING;
                lamp_on(20);
            }
        }
    }
done:
    drop(p);
    return ok;
}
static EXT void expire_map(Studio *p){
    if(!grab(p))return;
    U a=p->active;
#ifdef GLOW_REFRESH
    if(p->off_mark && clock_ms()+1-p->off_mark>=OFF_WINDOW_MS)p->off_mark=0;
#endif
    if(state.pending==WAKING){
        /* Idle queue only. Never retry a power request. */
        if(!permit() || !app_enabled())stop();
        else if(clock_ms()-state.armed_at>=1000){stop();lamp_off(20);}
        else if(power_on()){
            state.pending=0;
            if(launch(p,a)!=1){stop();lamp_off(20);}
        }
    }else if(a
#ifdef GLOW_SIX
             && a!=STEADY
#endif
             && state.playing==7 && !state.pending && clock_ms()-state.epoch>=p->deadline){
        U how=p->list[a].count>>4;
#ifdef GLOW_FLEX
        if(how==8) {drop(p);return;}
        if(how>=4)how=(how&1)*2;
        else
#endif
        if(a&1)how=0;
        if(!power_on() || !permit())stop();
        else if(how==2 || (!how && p->base==WAS_OFF)){stop();lamp_off(20);}
        else if(!how){
#ifdef GLOW_SIX
            if(p->base==RESUME_STEADY){state.epoch=clock_ms();p->active=STEADY;}
            else
#endif
            if(p->base){state.epoch=clock_ms();p->active=0;state.lan_level=p->level;state.playing=p->base;}
            else if(enqueue(0,0,0))stop();
        }
    }
    drop(p);
}

#if defined(GLOW_FLEX) && !defined(GLOW_HOST)
static __attribute__((noinline,section(".side")))
#else
static EXT
#endif
int valid(const Program *r,U n){
    for(U j=0;j<n;j++){
        U count=r[j].count&15,c=rgb24(r+j);
#ifdef GLOW_FLEX
        U action=r[j].count>>4;
        if(!count || count>4 || action==3 || action>8 || (action>=4 && (j==4 || n==1)))return 0;
#else
        if(!count || count>4 || r[j].count>36)return 0;
#endif
#ifdef GLOW_SIX
        if(j==4){
            if(c!=WHITE && c!=RED)return 0;
        }else if(n>=4){
#else
        if(n==4){
#endif
            if(c-1u>=WHITE-1u || c==GREEN || c==PINK || c==RED)return 0;
            if(find_color(r,j,c))return 0;
        }
        for(U k=0;k<count;k++){
            const Clip *s=r[j].steps+k;
            if(s->mode>15 || !s->count || s->count>5 || !s->density || s->density>8 ||
               !s->speed || s->speed>100 || !s->width || !s->level || s->direction>3 ||
#ifdef GLOW_FLEX
               (s->zone&15)>5 || s->zone>37 ||
#else
               (s->zone&15)>4 || s->zone>36 ||
#endif
               s->duration<5 || s->duration>150)return 0;
        }
    }
    return 1;
}
#ifdef GLOW_PERSIST
#include "../persist/maps.h"
#endif
static EXT int studio_packet(GlowLimit *lim,const B *q,U size,B *out){
    Studio *p=studio;
    U op=q[3],n=op==1?1:op==2?4:0,t=clock_ms(),code=0;
    const Program *r=(const Program*)(q+8);
#ifdef GLOW_SIX
    if(op==2 && size==508)n=5;
#endif
    if(op>3 || size!=8+n*100 || !grab(p))return 0;
    if(op){
        if(!valid(r,n))code=4;
        else if((lim->seen && t-lim->time<250) || state.pending)code=3;
        else {
            if(op==1)code=launch(p,0);
            else if(p->active && state.playing==7){
                if(op==3 && enqueue(0,0,0)){stop();code=1;}else code=3;
            }else code=1;
#ifdef GLOW_PERSIST
            if(code==1 && op!=1)code=save_maps(p,r,n,t);
#endif
            if(code==1){
                B *dest=(B*)(p->list+(op==2));
                for(U i=0;i<n*100;i++)dest[i]=q[8+i];
#ifdef GLOW_SIX
                if(op!=1)p->enabled=n;
#else
                if(op!=1)p->enabled=op==2;
#endif
                lim->seen=1;lim->time=t;
            }
        }
    }
    for(U i=0;i<8;i++)out[i]=q[i];
#ifdef GLOW_FLEX
    out[2]=128+q[2];
#else
    out[2]=132;
#endif
    out[3]=code;
#ifdef GLOW_SIX
    out[8]=!!p->enabled;
#else
    out[8]=p->enabled;
#endif
    out[9]=state.playing==7?1+p->active:0;
    out[10]=p->last>>16;out[11]=p->last>>8;out[12]=p->last;
    U hash=2166136261u;
    const B *maps=(const B*)(p->list+1);
#ifdef GLOW_SIX
    U bytes=p->enabled==5?500:400;
#else
    U bytes=400;
#endif
    for(U j=0;j<bytes;j++)hash=(hash^maps[j])*16777619u;
    for(U j=0;j<4;j++)out[13+j]=hash>>(8*j);
    drop(p);
    return 17;
}

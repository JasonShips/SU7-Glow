#ifndef EXT
#define EXT
#endif
/* Include once after the six-effect engine. Caller must serialize this with
   OEM events and supply the actual bound station address and netmask in host order.
   Never run the callbacks from an interrupt. Only explicit Studio sync/disable may persist on RC3. */
#if defined(GLOW_SIX) && !defined(GLOW_HOST)
static __attribute__((noinline))
#else
static EXT
#endif
int glow_host_ip(U ip,U mask){
    U hosts=~mask;
    if(!mask || (hosts & (hosts+1u)) || hosts<3)return 0;
    if(!(ip&hosts) || (ip&hosts)==hosts)return 0;
    return (ip>>24)==10 || (ip>>20)==0xac1 || (ip>>16)==0xc0a8;
}
static int glow_local(U ip,U peer,U mask){
    return ip!=peer && !((ip^peer)&mask) && glow_host_ip(ip,mask) && glow_host_ip(peer,mask);
}
typedef struct {U time,seen;} GlowLimit;
#ifdef GLOW_POWER
#include "../power/commands.h"
#endif
#ifdef GLOW_STUDIO
#include "../studio/protocol.h"
#endif
static int glow_packet(GlowLimit *lim,const B *q,U size,B *out){
#ifdef GLOW_POWER
#ifdef GLOW_STUDIO
    if(size>=8 && q[0]==71 && q[1]==76 &&
#ifdef GLOW_FLEX
       (q[2]==4 || q[2]==5)
#else
       q[2]==4
#endif
    )return studio_packet(lim,q,size,out);
#endif
    if(size!=8 || q[0]!=71 || q[1]!=76)return 0;
#ifdef GLOW_TRACE
    if(q[2]==3)return snapshot(q,(TraceReply*)out);
#endif
    if(q[2]==2)return glow_power(lim,q,out);
    if(q[2]!=1 || q[3]>1)return 0;
#else
    if(size!=8 || q[0]!=71 || q[1]!=76 || q[2]!=1 || q[3]>1)return 0;
#endif
    U id=q[4],level=q[5],code=0;
    if(id>6 || level>100 || (!!id != !!level) || (!q[3] && id))return 0;
    if(q[3]){
        U t=clock_ms();
        if(!power_on() || !permit())code=2;
        else if(state.pending || (lim->seen && (U)(t-lim->time)<250))code=3;
        else if(id){
            U token=0x80u|(((++state.seq)&15)<<3)|id;
            state.pending=token;
            state.pending_level=level;
            if(enqueue(0,4,token)){
                state.prefix=0;
                code=1;
            }else{
                state.pending=0;
                state.pending_level=0;
                code=3;
            }
        }else if(state.playing && state.lan_level){
            if(enqueue(0,0,0)){stop();code=1;}else code=3;
        }else code=4;
        if(code==1){lim->seen=1;lim->time=t;}
    }
    out[0]=71;out[1]=76;out[2]=129;out[3]=code;
    out[4]=code==1?id:(state.lan_level?state.playing:0);
    out[5]=code==1?level:(state.playing?state.lan_level:0);
#ifdef GLOW_STUDIO
    if(out[4]==7)out[4]=out[5]=0;
#endif
    out[6]=q[6];out[7]=q[7];
    return 8;
}
static int glow_local_packet(GlowLimit *lim,U sta,U peer,U mask,const B *q,U n,B *out){
    return glow_local(sta,peer,mask)?glow_packet(lim,q,n,out):0;
}

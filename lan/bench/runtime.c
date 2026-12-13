/* Offline integration candidate for the spare only. All imports are provisional.
   Host socket integration tests use loopback only. */
#define GLOW_EMBEDDED
#include "../glow/engine.c"
typedef struct {B length, family; uint16_t port; U ip,zero[2];} Endpoint;
typedef struct {U addr,mask,gw;} IpInfo;
typedef struct {GlowLimit limit; U bound,last_open; int fd;} Network;
_Static_assert(sizeof(Endpoint)==16 && sizeof(State)<=32 && sizeof(Network)<=32,"ABI");
extern Network net;
extern int station_info(U,IpInfo*);
extern int new_socket(int,int,int);
extern int bind_socket(int,const Endpoint*,U);
extern int read_udp(int,void*,U,int,Endpoint*,U*);
extern int write_udp(int,const void*,U,int,const Endpoint*,U);
extern int close_socket(int);
extern U swap_ip(U);
extern int take_event(void*,void*,U,U);

#ifndef GLOW_HOST
#define INDIRECT(name,address) __extension__ ({ __typeof__(&name) fn=(__typeof__(&name))(address); __asm__("" : "+r"(fn)); fn; })
#include "imports.h"
#endif
/* The original queue is always checked first. One datagram at most per idle
   timeout. Pass the OEM event buffer and return value through unchanged. */
int glow_wait(void *q,void *msg,U unused,U peek){
    (void)unused;
    int got=take_event(q,msg,10,peek);
    if(got)return got;
#ifdef GLOW_STUDIO
#ifdef GLOW_PERSIST
    if(!studio)studio=restore_maps();
#else
    if(!studio)studio=allocate_zero(1,sizeof(Studio));
#endif
    expire_map(studio);
#endif
    IpInfo ip;
    if(station_info(0,&ip))ip.addr=ip.mask=0;
    Endpoint peer={16,2,__builtin_bswap16(48632),ip.addr,{0}};
    U host=swap_ip(ip.addr),mask=swap_ip(ip.mask);
    if(!glow_host_ip(host,mask))ip.addr=0;
    if(net.bound!=ip.addr){
        if(net.bound){close_socket(net.fd);net.bound=0;}
        if(!ip.addr)return 0;
        U now=clock_ms();
        if(now-net.last_open<3000u)return 0;
        net.last_open=now;
        int fd=new_socket(2,2,0);
        if(fd<0)return 0;
        if(bind_socket(fd,&peer,sizeof peer)){close_socket(fd);return 0;}
        net.fd=fd;
        net.bound=ip.addr;
    }
    if(!net.bound)return 0;
    U len=sizeof peer;
#if defined(GLOW_TRACE) || defined(GLOW_FLEX)
    _Static_assert(sizeof(Network)==20,"trace base");
#ifdef GLOW_FLEX
    B buffer[17];
#else
    TraceReply buffer;
#endif
#ifdef GLOW_STUDIO
    B small[9],*req=studio?studio->wire:small;
    B *reply=(B*)&buffer;
    int n=read_udp(net.fd,req,studio?sizeof(studio->wire):9,8,&peer,&len);
    if(n>=8 && len==16 && peer.family==2 && peer.port){
        int bytes=glow_local_packet(&net.limit,host,swap_ip(peer.ip),mask,req,n,reply);
        if(bytes)write_udp(net.fd,reply,bytes,8,&peer,16);
    }
    return 0;
#else
    B req[9],*reply=(B*)&buffer;
    int bytes;
#endif
#else
    B req[9],reply[8];
#endif
    #ifndef GLOW_STUDIO
    int n=read_udp(net.fd,req,sizeof req,8,&peer,&len);
    if(n==8 && len==16 && peer.family==2 && peer.port &&
#ifdef GLOW_TRACE
       (bytes=glow_local_packet(&net.limit,host,swap_ip(peer.ip),mask,req,8,reply)))
        write_udp(net.fd,reply,bytes,8,&peer,16);
#else
       glow_local_packet(&net.limit,host,swap_ip(peer.ip),mask,req,8,reply))
        write_udp(net.fd,reply,8,8,&peer,16);
#endif
    #endif
    return 0;
}

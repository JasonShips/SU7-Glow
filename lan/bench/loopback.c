/* Map a simulated private subnet to loopback only. Never bind a LAN address. */
#include <arpa/inet.h>
#include <assert.h>
#include <stdio.h>
#include <time.h>
#include <unistd.h>
#define GLOW_HOST
#include "runtime.c"

Network net;
enum { STA=0x0a010102, PHONE=0x0a010103 };
U swap_ip(U ip){return ntohl(ip);}
int station_info(U iface,IpInfo *out){
    assert(!iface);
    *out=(IpInfo){htonl(STA),htonl(0xffffff00),0};
    return 0;
}
int take_event(void *q,void *msg,U ticks,U peek){
    (void)q;(void)msg;
    assert(ticks==10 && peek==0);
    struct timespec t={0,100000000};
    nanosleep(&t,NULL);
    clock_gettime(CLOCK_MONOTONIC,&t);
    now=3000u+(U)t.tv_sec*1000+t.tv_nsec/1000000;
    return 0;
}
int new_socket(int af,int type,int proto){
    assert(af==2 && type==2 && proto==0);
    int fd=socket(AF_INET,SOCK_DGRAM,0);
    assert(fd>=0);
    return fd;
}
int bind_socket(int fd,const Endpoint *ep,U n){
    assert(n==16 && ep->ip==htonl(STA) && ep->family==2 && ep->port==htons(48632));
    struct sockaddr_in local={.sin_family=AF_INET,.sin_port=ep->port,
                              .sin_addr.s_addr=htonl(INADDR_LOOPBACK)};
    int ret=bind(fd,(struct sockaddr*)&local,sizeof local);
    assert(ret==0);
    puts("Embedded runtime simulation on 127.0.0.1");fflush(stdout);
    return ret;
}
int close_socket(int fd){return close(fd);}
int read_udp(int fd,void *buf,U size,int flags,Endpoint *ep,U *len){
    assert(flags==8 && *len==16);
    struct sockaddr_in peer={0};
    socklen_t n=sizeof peer;
    int k=recvfrom(fd,buf,size,MSG_DONTWAIT,(struct sockaddr*)&peer,&n);
    if(k<0 || peer.sin_family!=AF_INET || peer.sin_addr.s_addr!=htonl(INADDR_LOOPBACK))return -1;
    *ep=(Endpoint){16,2,peer.sin_port,htonl(PHONE),{0}};
    return k;
}
int write_udp(int fd,const void *buf,U size,int flags,const Endpoint *ep,U len){
    assert(flags==8 && len==16 && ep->ip==htonl(PHONE));
    struct sockaddr_in peer={.sin_family=AF_INET,.sin_port=ep->port,
                             .sin_addr.s_addr=htonl(INADDR_LOOPBACK)};
    return sendto(fd,buf,size,MSG_DONTWAIT,(struct sockaddr*)&peer,sizeof peer);
}
int main(void){
    reset_sim();
#ifdef START_FIXTURE
    START_FIXTURE;
#endif
    /* Run until the user or the integration test stops this process. */
    for(;;){
        glow_wait(NULL,NULL,~0u,0);
        if(queued){
            assert(receive(0,4,queued) && state.playing);
            frame_at(now);
            queued=0;
        }
    }
}

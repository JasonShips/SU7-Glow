/* Exercise the exact embedded poll path with deterministic platform callbacks. */
#include <assert.h>
#include <stdio.h>
#include <string.h>
#define GLOW_HOST
#include "runtime.c"

Network net;
static U host=0x0a010102, mask=0xffffff00, remote=0x0a010103;
static int station_fail, socket_fail, bind_fail, ready, opens, closes, reads, writes, checks;
static int queue, message, count=8;
static U addr_len=16;
static B query[9]={71,76,1,0,0,0,99,13,0}, answer[8];
U swap_ip(U ip){return __builtin_bswap32(ip);}
int station_info(U iface,IpInfo *out){
    assert(!iface);checks++;
    if(station_fail)return -1;
    *out=(IpInfo){swap_ip(host),swap_ip(mask),0};
    return 0;
}
int take_event(void *q,void *msg,U ticks,U peek){
    assert(q==&queue && msg==&message && ticks==10 && !peek);
    if(ready)message=0x3456;
    return ready;
}
int new_socket(int af,int type,int proto){
    assert(af==2 && type==2 && !proto);
    opens++;
    return socket_fail?-1:7;
}
int bind_socket(int fd,const Endpoint *ep,U n){
    assert(fd==7 && n==16 && ep->length==16 && ep->family==2 &&
           ep->port==__builtin_bswap16(48632) && ep->ip==swap_ip(host));
    return bind_fail;
}
int close_socket(int fd){assert(fd==7);closes++;return 0;}
int read_udp(int fd,void *buf,U size,int flags,Endpoint *ep,U *len){
#ifdef GLOW_STUDIO
    assert(size==sizeof(studio->wire));
#else
    assert(size==9);
#endif
    assert(fd==7 && flags==8 && *len==16);
    reads++;
    *ep=(Endpoint){16,2,321,swap_ip(remote),{0}};
    *len=addr_len;
    if(count>0)memcpy(buf,query,count);
    return count;
}
int write_udp(int fd,const void *buf,U size,int flags,const Endpoint *ep,U len){
    assert(fd==7 && size==8 && flags==8 && ep->port==321 && ep->ip==swap_ip(remote) && len==16);
    writes++;
    memcpy(answer,buf,8);
    assert(answer[0]==71 && answer[1]==76 && answer[2]==128+query[2] && !memcmp(answer+6,query+6,2));
    return 8;
}
static void tick(U ms){
    now=ms;message=0;
    assert(glow_wait(&queue,&message,~0u,0)==ready);
    assert(message==(ready?0x3456:0));
}
int main(void){
    reset_sim();
    ready=1;tick(3100);assert(!checks && !reads && !opens);
    ready=0;socket_fail=1;tick(3200);assert(opens==1 && !reads);
    socket_fail=0;bind_fail=1;tick(6000);assert(opens==1);
    tick(6300);assert(opens==2 && closes==1 && !net.bound);
    bind_fail=0;tick(9400);assert(writes==1 && !answer[3] && net.bound);
    ready=1;tick(9500);assert(reads==1 && writes==1);ready=0;
    for(count=-1;count<=9;count++)if(count!=8)tick(now+100);
    count=8;addr_len=8;tick(now+100);addr_len=16;
    remote+=256;tick(now+100);remote-=256;
    assert(writes==1);
    query[3]=1;query[5]=62;
    for(U i=1;i<=6;i++){
        query[4]=i;tick(now+400);assert(answer[3]==1 && writes==(int)i+1);
        assert(receive(0,4,queued) && state.playing==i && state.lan_level==62);
        frame_at(now+10);
    }
    assert(!press(WHITE,now+100,0) && last_color==WHITE && !state.lan_level);
    overridden=1;tick(now+400);assert(answer[3]==2);overridden=0;
    power=0;tick(now+400);assert(answer[3]==2);power=1;
    breathing=1;tick(now+400);assert(answer[3]==2);breathing=0;
    tick(now+400);assert(answer[3]==1);
    control_lookup(2,1);assert(!receive(0,4,queued));
    station_fail=1;tick(now+100);assert(!net.bound && closes==2);
    station_fail=0;host=0x08080808;tick(now+3500);assert(!net.bound && opens==3);
    host=0xc0a80104;remote=host+1;mask=0xff00ff00;tick(now+100);assert(!net.bound);
    mask=0xffffff00;tick(now+100);assert(net.bound==swap_ip(host));
    host++;tick(now+10);assert(!net.bound && closes==3);
    tick(now+3100);assert(net.bound==swap_ip(host) && opens==5);
    puts("embedded poll mocks: queue, ABI, invalid packets, six effects, priority, DHCP, retry OK");
    return 0;
}

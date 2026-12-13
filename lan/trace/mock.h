#include "../power/mock.h"
#include <string.h>
TraceStore trace;
static U park, called;
U parked(void){return park;}
U stock_notify(void *p){assert(p);return 77;}
U stock_post(U a,U b){assert(a==23 && !b);return 88;}
static U setter(void *p){assert(p);called++;return 19;}
static void prop(B s,B i,U *arg){
    B packet[160]={0};
    packet[132]=s;packet[136]=i;
    memcpy(packet+144,&arg,sizeof arg);
    assert(trace_write(packet,setter)==19);
}
static void drive_sample(void){
    U no[]={1,0},yes[]={1,1};
    B reportbuf[12]={3,15};
    now=1000;prop(3,15,yes);park=1;
    now=2000;prop(3,15,no);park=0;
    assert(trace_notify(reportbuf)==77);
    now=2010;receive(0,6,0);power=0;
    reportbuf[1]=10;assert(trace_notify(reportbuf)==77);
}

#define GLOW_LAN
#ifdef GLOW_HOST
#include "../../fx/multi/sim.c"
#else
#include "../../fx/multi/multi.c"
#endif
#include "handler.h"
#ifndef GLOW_EMBEDDED
int glow_receive(GlowLimit *lim,U sta,U peer,U mask,const B *q,U n,B *out){
    return glow_local_packet(lim,sta,peer,mask,q,n,out);
}
#endif

#include <string.h>
#define GLOW_SIX
#define GLOW_PERSIST
#define GLOW_FLEX
#define GLOW_STUDIO
#define GLOW_POWER
#include "../bench/loopback.c"
#include "../power/mock.h"
U app_enabled(void){return 1;}
/* Local test double only. NVS restart and fault tests are in test.c. */
int nv_open(const char *name,int rw,U *h){
    assert(!strcmp(name,"glow_v1"));*h=1;return rw?0:-1;
}
int nv_get(U h,const char *key,void *v,U *n){
    (void)h;(void)key;(void)v;(void)n;return -1;
}
int nv_set(U h,const char *key,const void *v,U n){
    assert(h==1 && !strcmp(key,"glow_v1") && v && (n==400||n==500||n==1));return 0;
}
int nv_commit(U h){assert(h==1);return 0;}
void nv_close(U h){assert(h==1);}

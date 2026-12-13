#define GLOW_POWER
#define main original_tests
#include "../bench/test_runtime.c"
#undef main
#include "mock.h"
int main(void){
    original_tests();
    reset_sim(); net=(Network){0}; remote=host+1; writes=0;
    query[2]=2;query[3]=query[4]=query[5]=0;
    tick(3600);assert(writes==1 && answer[2]==130 && !answer[3] && answer[4] && !answer[5]);
    query[3]=1;query[4]=1;tick(3700);assert(writes==1 && power);
    query[4]=0;query[5]=1;tick(3800);assert(writes==1 && power);
    query[5]=0;query[3]=3;tick(3900);assert(writes==1 && power);
    query[3]=1;overridden=1;tick(4000);assert(answer[3]==2 && !transitions);overridden=0;
    state.playing=2;state.lan_level=70;state.pending=123;breathing=1;
    tick(4200);assert(answer[3]==1 && !power && !state.pending && !state.playing && !state.lan_level);
    query[3]=2;tick(4300);assert(answer[3]==3 && !power);
    tick(4500);assert(answer[3]==1 && power && transitions==2);
    tick(4900);assert(!answer[3] && power && transitions==2);
    query[3]=0;tick(5000);assert(!answer[3] && answer[4]==1 && transitions==2);
    puts("power read, malformed, off, on, linked, rate, pending cancellation OK");
    return 0;
}

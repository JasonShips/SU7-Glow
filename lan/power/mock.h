#include <assert.h>
static int transitions;
void lamp_on(U delay){assert(delay==20);power=1;transitions++;}
void lamp_off(U delay){assert(delay==20);power=0;transitions++;}

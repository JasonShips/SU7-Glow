// Same renderer as the controller. Called synchronously by the main UI thread.
#define GLOW_FLEX
#include "../../lan/studio/preview.c"
void renderGlow(const B *bytes,U ms,B *out){
    __builtin_memcpy(input(),bytes,sizeof(Program));
    __builtin_memcpy(out,preview(ms),N*3);
}

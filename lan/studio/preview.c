#define GLOW_HOST
#define GLOW_LAN
#define GLOW_STUDIO
#include "../../fx/multi/sim.c"
static Studio model;
U app_enabled(void){return 0;}
void lamp_on(U unused){}
void lamp_off(U unused){power=0;}
Program *input(void){studio=&model;return model.list;}
B *preview(U ms){paint(pixels,ms);return pixels;}

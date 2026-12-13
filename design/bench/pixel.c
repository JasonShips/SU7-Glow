/* Offline size experiment. Input is an already validated clip.
 * Packed RGB888 palette. No flash, radio, application or peripheral access. */
#include <stdint.h>
typedef uint32_t U;
#ifndef GLOW_PIXEL
#define GLOW_PIXEL
#endif
typedef struct {
    uint8_t mode, count, density, speed, width, level, direction, zone, duration;
    uint8_t palette[5][3];
} Clip;
_Static_assert(sizeof(Clip)==24,"clip ABI");
static GLOW_PIXEL U wave(U x){x&=255;return 2*(x<128?x:255-x);}
static GLOW_PIXEL U pulse(U x,U width){U n=wave(x);return n>=width?0:255-n*255/width;}
/* x is already in the chosen segment, spanning 0..255. Progress also spans 0..255.
 * speed 1..100, width and level 1..255, density 1..8, count 1..5. */
GLOW_PIXEL U sample_clip(const Clip *s,U x,U ms,U progress){
    if(s->direction==1)x=255-x;
    if(s->direction>=2){x=wave(x);if(s->direction==2)x=255-x;}
    U t=(ms*s->speed)>>8, k=x*s->density, w=s->width, p=(t-k)&255;
    U a=255,q=wave(p);
    switch(s->mode){
    case 0:q=p;break;
    case 1:q=(q+wave(k+x+t/2))/2;a=q;break;
    case 2:q=p>=w?0:255-p*255/w;a=q*q/255;break;
    case 3:q=a=pulse(p,w);break;
    case 4:q=a=pulse((k&255)-wave(t),w);break;
    case 5:a=p<w?255:0;q=p;break;
    case 6:a=wave(t);q=wave(x+t/2);break;
    case 7:q=wave(x*73+t/(1+(x*11)%9));a=q*q/255;a=a*a/255;break;
    case 8:q=(wave(k+t/2+wave(x+t/4)/2)+q)/2;a=63+q*3/4;break;
    case 9:q=(wave(x*23+t*3)+wave(p)+wave(k*2+t))/3;a=q;break;
    case 10:q=a=pulse(t-wave(x)*s->density,w);break;
    case 11:q=(k&255);a=q<=progress?255:0;break;
    case 12:q=wave(k);a=q<255-progress?255:0;break;
    case 13:a=wave(t+k);if(q>a)a=q;break;
    case 14:a=pulse(t,86)+pulse(t-59,60)/2;break;
    default:a=q*q/255;break;
    }
    U steps=s->count-(s->mode!=0),v=q*steps,i=v>>8,j=(i+1)%s->count;
    U result=0;
    for(U c=0;c<3;c++){
        U z=s->palette[i][c]*(256-(v&255))+s->palette[j][c]*(v&255);
        result=(result<<8)|((z>>8)*a*s->level/65025);
    }
    return result;
}

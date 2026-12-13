#include "pixel.c"
#include <stdio.h>
#include <assert.h>
int main(void){
    Clip s={0,1,3,47,159,237,0,0,50,{{12,158,237},{213,74,142},{90,251,255},{255,233,124},{95,10,66}}};
    U count=0,h[16]={0};
    for(int i=0;i<16;i++){
        s.mode=i;
        for(s.count=1;s.count<=5;s.count++)
        for(s.direction=0;s.direction<4;s.direction++)
        for(int step=0;step<=30;step++)
        for(int x=0;x<63;x++){
            U c=sample_clip(&s,x*255/62,step*157,step*255/30);
            assert(c<=0xffffff);
            for(int n=0;n<3;n++)assert(((c>>(n*8))&255)<=s.level);
            h[i]=h[i]*31+c;count++;
        }
        assert(h[i]);
        for(int j=0;j<i;j++)assert(h[i]!=h[j]);
    }
    printf("%u pixel samples, 16 distinct test hashes, %zu bytes/clip\n",count,sizeof s);
}

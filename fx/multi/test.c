#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "sim.c"
static const U keys[]={GREEN,PINK,RED,WHITE,0,0x00ffff,0xff00ff,0x29fca2,0xe62f95};
static const U ref[2][4]={{0,1,3,6},{5,0,4,2}};
int main(void){
    U delays[]={0,349,350,1000,3000,3001,60000};
    for(U i=0;i<9;i++)for(U j=0;j<9;j++)for(U mode=0;mode<2;mode++)for(U k=0;k<7;k++){
        reset_sim();U first=0xffffff10;
        assert(!press(keys[i],first,mode));
        assert(last_color==keys[i]);
        U d=delays[k];
        U expected=(i<2 && j<4 && !mode && d>=350 && d<=3000)?ref[i][j]:0;
        assert(press(keys[j],first+d,mode)==expected);
        if(expected)assert(dispatched==4 && !last_reason);
        else assert(last_color==keys[j]);
    }
    reset_sim();press(GREEN,100,0);now=700;
    assert(select_color(PINK));
    U stale=queued;
    assert(!press(RED,900,0));assert(!receive(0,4,stale));assert(!state.playing);
    for(U i=0;i<3;i++){
        reset_sim();press(GREEN,0,0);now=900;
        if(!i)full=1;
        if(i==1)power=0;
        if(i==2)overridden=1;
        assert(!select_color(PINK));assert(last_color==PINK && !state.playing);
    }
    reset_sim();press(GREEN,0,0);now=900;assert(select_color(PINK));
    overridden=1;assert(!receive(0,4,queued));assert(!state.playing);
    for(U group=0;group<2;group++)for(U slot=0;slot<7;slot++)for(U r=0;r<5;r++){
        reset_sim();press(GREEN,0,0);assert(press(PINK,500,0)==1);
        assert(receive(group,slot,r));assert(last_reason==r && dispatched==group*256+slot && !state.playing);
    }
    U controls[]={0x201,0x202,0x206,0x304,0x30a,0x30c,0x30e,0x30f};
    for(U i=0;i<8;i++){
        reset_sim();press(GREEN,100,0);assert(press(PINK,1600,0)==1);
        assert(control_lookup(2,3)==0x203 && state.playing==1);
        assert(control_lookup(controls[i]>>8,controls[i]&255)==controls[i] && !state.playing);
    }
    for(U i=0;i<3;i++){
        reset_sim();press(GREEN,100,0);assert(press(PINK,1100,0)==1);
        if(i==0)overridden=1;
        if(i==1)breathing=1;
        if(i==2)power=0;
        frame_at(1200); assert(!state.playing);
        overridden=breathing=0; power=1;
        frame_at(1300); assert(!state.playing);
    }
    U hashes[6]={0};
    for(U i=0;i<2;i++)for(U j=0;j<4;j++){
        U id=ref[i][j];if(!id)continue;
        reset_sim();press(keys[i],100,0);assert(press(keys[j],1100,0)==id);
        B initial[N*3];memcpy(initial,frame_at(1100),sizeof initial);
        U h=2166136261u,diff=0;
        for(U t=0;t<1800;t++){
            scratch[0]=pixels[0]=0x55;scratch[N*3+1]=pixels[N*3+1]=0xaa;
            B *frame=frame_at(1100+33*t);
            assert(scratch[0]==0x55 && pixels[0]==0x55 && scratch[N*3+1]==0xaa && pixels[N*3+1]==0xaa);
            diff+=memcmp(initial,frame,N*3)!=0;
            for(U k=0;k<N*3;k++)h=(h^frame[k])*16777619u;
        }
        assert(corrected==1801 && diff>1600);
        hashes[id-1]=h;
        memset(scratch,0x7a,sizeof scratch);
        render(scratch+1,&slot5,pixels+1);
        assert(!memcmp(scratch+1,pixels+1,N*3));
        assert(!press(WHITE,70000,0) && last_color==WHITE);
        printf("effect %u %08x\n",id,h);
    }
    for(U i=0;i<6;i++)for(U j=0;j<i;j++)assert(hashes[i] && hashes[i]!=hashes[j]);
    puts("1134 selections, 10800 frames, dispatch, handoff, canaries passed");
}

#define GLOW_PERSIST
#include "../studio/test.c"

/* Emulate a single committed blob, with a separate pending value. */
enum { OPEN=1, GET, SET, COMMIT };
static int failure,rw,handles,saves,commits,reads_nv;
static B flash[MAP_BYTES],pending_blob[MAP_BYTES],baseline[MAP_BYTES];
static U length,pending_length;
int nv_open(const char *key,int mode,U *h){
    assert(!strcmp(key,"glow_v1") && !handles && (mode==0||mode==1));
    if(failure==OPEN||(!mode&&!length))return -1;
    rw=mode;*h=42;handles++;return 0;
}
int nv_get(U h,const char *key,void *buf,U *len){
    assert(h==42 && !rw && handles==1 && !strcmp(key,"glow_v1") && *len==MAP_BYTES);
    reads_nv++;
    if(failure==GET||length>*len)return -1;
    memcpy(buf,flash,length);*len=length;return 0;
}
int nv_set(U h,const char *key,const void *buf,U len){
    assert(h==42 && rw && handles==1 && !strcmp(key,"glow_v1"));
    assert(len==400||len==MAP_BYTES||(len==1&&!*(const B*)buf));
    saves++;
    if(failure==SET)return -1;
    memcpy(pending_blob,buf,len);pending_length=len;return 0;
}
int nv_commit(U h){
    assert(h==42 && handles==1 && rw && pending_length);
    if(failure==COMMIT)return -1;
    commits++;memcpy(flash,pending_blob,pending_length);length=pending_length;return 0;
}
void nv_close(U h){
    assert(h==42 && handles==1);handles--;pending_length=0;
}
static void reboot(int active){
    assert(!handles);
    free(studio);studio=NULL;reset_sim();power=0;
    limiter=(GlowLimit){0};net=(Network){0};
    int prev=transitions,w=saves;
    station_fail=1;ready=0;tick(100);station_fail=0;
    assert(studio && !!studio->enabled==active);
    assert(!power&&!state.playing&&!state.pending&&!queued&&!studio->active);
    assert(prev==transitions && saves==w && !handles);
}
#ifdef GLOW_SIX
static int four_suite(void){
#else
int main(void){
#endif
    assert(!studio_suite());
    length=0;reboot(0);fill();
    int n=saves;
    expect(0,0);assert(!reply[8] && saves==n);
    expect(2,1);assert(reply[8] && saves==n+1 && length==400);
    memcpy(baseline,flash,400);
    B digest[4];memcpy(digest,reply+13,4);
    expect(2,3);assert(saves==n+1);
    for(int i=0;i<100;i++){
        reboot(1);assert(!memcmp(studio->list+1,baseline,400));
        assert(color(0x020304));expire_map(studio);apply();
        frame_at(now+199);assert(color(0x020305));now+=4100;expire_map(studio);
        assert(!power && !state.playing);
        expect(0,0);assert(reply[8]&&!memcmp(digest,reply+13,4));
    }
    assert(saves==n+1);
    power=1;expect(1,1);apply();assert(saves==n+1);
    reboot(1);
    progs[0].steps[0].level=128;
    int c=commits;
    for(int e=OPEN;e<=COMMIT;e++){
        if(e==GET)continue;
        failure=e;now+=11000;expect(2,4);assert(reply[8]);
        expect(3,4);assert(reply[8] && !handles);
        failure=0;assert(!memcmp(studio->list+1,baseline,400));
        reboot(1);assert(!memcmp(studio->list+1,baseline,400));
    }
    assert(c==commits);
    expect(2,1);reboot(1);assert(!memcmp(progs,studio->list+1,400));
    failure=GET;reboot(0);assert(!color(0x020304)&&!power);
    failure=OPEN;reboot(0);failure=0;reboot(1);
    for(U i=1;i<=401;i++)if(i!=400){length=i;reboot(0);}
    length=400;flash[0]=0;reboot(0);
    memcpy(flash,baseline,400);reboot(1);
    expect(3,1);assert(!reply[8]&&length==1&&!flash[0]);
    n=saves;expect(3,1);assert(saves==n);
    /* Even a failed enable may already be on flash. A subsequent explicit
       disable must be written, never hidden by an old cached tombstone. */
    failure=COMMIT;now+=11000;expect(2,4);failure=0;
    memcpy(flash,baseline,400);length=400;
    expect(3,1);assert(length==1);n=saves;
    reboot(0);assert(!color(0x020304)&&!power);
    int before_reads=reads_nv;for(int i=0;i<100;i++)expect(0,0);
    assert(saves==n && reads_nv==before_reads);
    free(studio);studio=NULL;
    puts("RC3: 100 offline restarts, no playback writes, disabled restart, invalid lengths, NVS faults OK");
    return 0;
}

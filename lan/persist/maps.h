/* Only in the spare persistence build. The default NVS manages CRC, page
   rotation and commit. Never initialize, reformat or erase a partition. */
#ifdef GLOW_HOST
#define NV
#else
#define NV __attribute__((noinline,section(".nv")))
#endif
extern int nv_open(const char*,int,U*);
extern int nv_get(U,const char*,void*,U*);
extern int nv_set(U,const char*,const void*,U);
extern int nv_commit(U);
extern void nv_close(U);
enum { MAP_BYTES=MAP_MAX*sizeof(Program) };
/* A one-byte zero tombstone records an explicit disable. */
static NV Studio *restore_maps(void){
    Studio *p=allocate_zero(1,sizeof(Studio));
    U h,len=MAP_BYTES;
    if(!p)return p;
    /* "glow_v1" in data RAM, never pass instruction-only flash to strlen. */
    p->key_words[0]=0x776f6c67;
    p->key_words[1]=0x0031765f;
    const char *key=(const char*)p->key_words;
    if(!nv_open(key,0,&h)){
        Program *r=p->list+1;
        int rc=nv_get(h,key,r,&len);
        nv_close(h);
#ifdef GLOW_SIX
        U n=len==500?5:4;
        if(!rc && len==100*n && valid(r,n))p->enabled=n;
#else
        if(!rc && len==MAP_BYTES && valid(r,4))p->enabled=1;
#endif
    }
    return p;
}
static NV int save_maps(Studio *p,const Program *r,U n,U now){
    U h;
    const char *key=(const char*)p->key_words;
    if(!n && p->disabled_saved)return 1;
    if(n && p->saved_at && now-p->saved_at<10000)return 3;
    if(n)p->saved_at=now;
    if(nv_open(key,1,&h))return 4;
    p->disabled_saved=0; /* A failed write may already have reached NVS. */
    #ifdef GLOW_SIX
    int rc=n?nv_set(h,key,r,n*100):nv_set(h,key,&n,1);
#else
    int rc=n?nv_set(h,key,r,MAP_BYTES):nv_set(h,key,&n,1);
#endif
    if(!rc)rc=nv_commit(h);
    nv_close(h);
    if(rc)return 4;
    p->disabled_saved=!n;
    return 1;
}

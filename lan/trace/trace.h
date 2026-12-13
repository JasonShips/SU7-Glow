/* RAM only. Atomic try-lock, never stall a light callback for diagnostics.
   Only fixed scalar events are retained. No identifiers, network data or strings. */
enum { TRACE_N=16 };
typedef struct { U ms; B kind, key, value, before; } TraceEvent;
typedef struct { U lock, lost, count; TraceEvent rows[TRACE_N]; } TraceStore;
typedef struct { B header[8]; U now, count, lost; TraceEvent rows[TRACE_N]; } TraceReply;
_Static_assert(sizeof(TraceStore)==140 && sizeof(TraceReply)==148,"trace layout");
extern TraceStore trace;
extern U parked(void), stock_notify(void*), stock_post(U,U);
#ifdef GLOW_HOST
#define SIDE
#else
#define SIDE __attribute__((section(".side"),noinline))
#endif
static int claim(void){
    U zero=0;
    return __atomic_compare_exchange_n(&trace.lock,&zero,1,0,__ATOMIC_ACQUIRE,__ATOMIC_RELAXED);
}
static void release_trace(void){__atomic_store_n(&trace.lock,0,__ATOMIC_RELEASE);}
static SIDE void record_event(U kind,U key,U value){
    if(!claim()){
        __atomic_store_n(&trace.lost,1,__ATOMIC_RELAXED);
        return;
    }
    TraceEvent *e=trace.rows+(trace.count++ & (TRACE_N-1));
    e->ms=clock_ms();
    e->kind=kind; e->key=key; e->value=value;
    e->before=(!!power_on()) | ((!!parked())<<1);
    release_trace();
}
/* The stock write gate has checked the descriptor flags and non-null callback.
   Only read fields used by the corresponding OEM bool and small-int setters. */
typedef U (*Setter)(void*);
static SIDE void inbound(B *p,const U *arg){
    U s=p[132],i=p[136];
    if(!arg || i>15 || !((s==2 && ((0x22u>>i)&1)) ||
                         (s==3 && ((0xd414u>>i)&1))))return;
    U value=255;
    if(arg[0]==1)value=((const B*)arg)[4];
    else if(arg[0]==3 && !arg[1] && arg[2]<=1)value=arg[2];
    record_event(1,s*16+i,value>1?255:value);
}
SIDE U trace_write(B *p,Setter fn){
#ifdef GLOW_HOST
    const U *arg;
    __builtin_memcpy(&arg,p+144,sizeof arg);
#else
    const U *arg=*(const U **)(p+144);
#endif
    inbound(p,arg);
    return fn(p);
}
SIDE U trace_notify(B *p){
    record_event(2,p[0]*16+p[1],p[8]);
    return stock_notify(p);
}
SIDE U trace_expiry(U a,U b){
    record_event(5,1,0);
    return stock_post(a,b);
}
SIDE void trace_offline(U a){record_event(5,2,0);lamp_off(a);}
SIDE void trace_thermal(U a){record_event(5,3,0);lamp_off(a);}
static SIDE int snapshot(const B *q,TraceReply *r){
    if(q[3] || !claim())return 0;
    for(U i=0;i<8;i++)r->header[i]=q[i];
    r->header[2]=131;
    r->now=clock_ms();
    r->count=trace.count;
    r->lost=__atomic_load_n(&trace.lost,__ATOMIC_RELAXED);
    for(U i=0;i<TRACE_N;i++)r->rows[i]=trace.rows[i];
    release_trace();
    return sizeof *r;
}

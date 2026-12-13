/* The original validated 3.15 setter uses a stack-local byte. Its repeated
   true path already refreshed the timer before calling park_refresh. */
extern U parked(void),read_bool(void*,B*),stock_park(U),saved_color(U,U);
#ifdef GLOW_HOST
#define SIDE
#else
#define SIDE __attribute__((section(".side"),noinline))
#endif
static EXT U mapped_slot(void){
    Studio *p=studio;
    U pending=state.pending;
    return p && (state.playing==7 || pending==WAKING || (pending&7)==7)?p->active:0;
}
U mapped_rgb(U group,U slot){
    U a=mapped_slot();
    return a?rgb24(studio->list+a):saved_color(group,slot);
}
U park_refresh(U on){
    if(on && mapped_slot() && power_on() && app_enabled() && permit())return 1;
    stop();
    return stock_park(on);
}
SIDE U park_value(void *req,B *on){
    U ok=read_bool(req,on);
    if(ok){
        Studio *p=studio;
        /* Consume one trailing park-on only after a mapped off. Never
           suppress a real off, touch the input buffer, or retry power. */
        if(p){
            U mark=p->off_mark;
            p->off_mark=0;
            if(*on && mark && clock_ms()+1-mark<OFF_WINDOW_MS && !parked())*on=0;
        }
        if(!*on)stop();
    }
    return ok;
}
